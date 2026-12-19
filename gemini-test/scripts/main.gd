class_name GameMain
extends Control

const ZONE_LAYER1_LABEL: String = "第 1 层 · 仿真生态温室"

var run_state: RunState = null
var mesh_map: MeshMap = null
var combat_engine: CombatEngine = null
var active_save_slot: int = 0

var title_view: TitleView = null
var map_view: MapView = null
var combat_view: CombatView = null
var overlay_view: NodeOverlayView = null

var _current_battle_kind: String = ""
var _battle_finished_handled: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ensure_views()
	show_title_screen()


func _ensure_views() -> void:
	title_view = get_node_or_null("TitleView") as TitleView
	if title_view == null:
		title_view = TitleView.new()
		title_view.name = "TitleView"
		add_child(title_view)

	map_view = get_node_or_null("MapView") as MapView
	if map_view == null:
		map_view = MapView.new()
		map_view.name = "MapView"
		add_child(map_view)

	combat_view = get_node_or_null("CombatView") as CombatView
	if combat_view == null:
		combat_view = CombatView.new()
		combat_view.name = "CombatView"
		add_child(combat_view)

	overlay_view = get_node_or_null("NodeOverlayView") as NodeOverlayView
	if overlay_view == null:
		overlay_view = NodeOverlayView.new()
		overlay_view.name = "NodeOverlayView"
		add_child(overlay_view)

	if not title_view.new_run_requested.is_connected(_on_title_new_run_requested):
		title_view.new_run_requested.connect(_on_title_new_run_requested)
	if not title_view.load_run_requested.is_connected(_on_title_load_run_requested):
		title_view.load_run_requested.connect(_on_title_load_run_requested)
	if not title_view.exit_requested.is_connected(_on_title_exit_requested):
		title_view.exit_requested.connect(_on_title_exit_requested)

	if not map_view.node_selected.is_connected(_on_map_node_selected):
		map_view.node_selected.connect(_on_map_node_selected)
	if not map_view.boss_challenge_requested.is_connected(_on_boss_challenge_requested):
		map_view.boss_challenge_requested.connect(_on_boss_challenge_requested)
	if not map_view.deck_editor_requested.is_connected(_on_deck_editor_requested):
		map_view.deck_editor_requested.connect(_on_deck_editor_requested)
	if not map_view.return_to_title_requested.is_connected(_on_return_to_title_requested):
		map_view.return_to_title_requested.connect(_on_return_to_title_requested)

	if not overlay_view.overlay_closed.is_connected(_on_overlay_closed):
		overlay_view.overlay_closed.connect(_on_overlay_closed)
	if not overlay_view.restart_requested.is_connected(_on_restart_requested):
		overlay_view.restart_requested.connect(_on_restart_requested)


func show_title_screen() -> void:
	if combat_view != null and combat_view.has_method("skip_vfx"):
		combat_view.skip_vfx()
	map_view.visible = false
	combat_view.visible = false
	overlay_view.visible = false
	title_view.visible = true
	title_view.refresh_saves()


func _on_title_new_run_requested(slot_idx: int) -> void:
	start_new_run(slot_idx)


func _on_title_load_run_requested(slot_idx: int, save_data: Dictionary) -> void:
	load_saved_run(slot_idx, save_data)


func _on_title_exit_requested() -> void:
	if get_tree() != null:
		get_tree().quit()


func _on_restart_requested() -> void:
	start_new_run(active_save_slot)


func _on_return_to_title_requested() -> void:
	_auto_save()
	show_title_screen()


func start_new_run(slot_idx: int = -1) -> void:
	if slot_idx >= 0:
		active_save_slot = slot_idx
	else:
		active_save_slot = SaveManager.find_first_empty_slot()

	run_state = RunState.new()
	run_state.init_starter_collection(ContentDB.create_starter_deck())
	mesh_map = MeshMap.new(run_state.boss_unlock_threshold)
	_current_battle_kind = ""
	_battle_finished_handled = false

	title_view.visible = false
	combat_view.visible = false
	map_view.setup(mesh_map, run_state)
	map_view.visible = true
	map_view.refresh()

	# 开局先 4 选 1 核心插槽模块，再进入第 1 层 45° 伪 3D 气密舱网
	overlay_view.show_starting_relic_select(run_state)
	_auto_save()


func load_saved_run(slot_idx: int, save_data: Dictionary) -> void:
	active_save_slot = maxi(0, slot_idx)
	var data_to_load: Dictionary = save_data
	if data_to_load.is_empty():
		data_to_load = SaveManager.load_run_data(active_save_slot)
	if data_to_load.is_empty():
		start_new_run(active_save_slot)
		return

	run_state = SaveManager.restore_run_state(data_to_load)
	mesh_map = MeshMap.new(run_state.boss_unlock_threshold)
	SaveManager.restore_mesh_map(data_to_load, mesh_map)
	_current_battle_kind = ""
	_battle_finished_handled = false

	title_view.visible = false
	combat_view.visible = false
	overlay_view.visible = false
	map_view.setup(mesh_map, run_state)
	map_view.visible = true
	map_view.refresh()

	if not run_state.starting_relic_chosen:
		overlay_view.show_starting_relic_select(run_state)


func _auto_save() -> void:
	if run_state == null or mesh_map == null:
		return
	var map_dict: Dictionary = SaveManager.serialize_mesh_map(mesh_map)
	SaveManager.save_run(active_save_slot, run_state, map_dict, ZONE_LAYER1_LABEL)


func _on_deck_editor_requested() -> void:
	if run_state == null:
		return
	overlay_view.show_deck_editor(run_state)


func _on_map_node_selected(node_id: int) -> void:
	if mesh_map == null or run_state == null:
		return
	var visited_before: int = mesh_map.visited_node_ids.size()
	if not mesh_map.move_to(node_id):
		return

	# 同步地图探索进度到 RunState 并自动存档
	run_state.current_node_id = mesh_map.current_node_id
	run_state.visited_node_ids = mesh_map.visited_node_ids.duplicate()
	_auto_save()

	var node_data: Dictionary = mesh_map.get_node_data(node_id)
	var ntype: int = int(node_data.get("node_type", GameEnums.NodeType.COMBAT))

	match ntype:
		GameEnums.NodeType.COMBAT:
			var tier: int = mesh_map.get_node_encounter_tier(node_id)
			var encounter: Dictionary = ContentDB.create_normal_encounter(tier, visited_before)
			_start_combat(encounter, "NORMAL")
		GameEnums.NodeType.ELITE_WEAKEN:
			var variant: int = mesh_map.get_elite_variant(node_id)
			var encounter: Dictionary = ContentDB.create_elite_weaken_encounter(variant)
			_start_combat(encounter, "ELITE_WEAKEN")
		GameEnums.NodeType.REST:
			map_view.refresh()
			overlay_view.show_rest(run_state)
		GameEnums.NodeType.SHOP:
			map_view.refresh()
			overlay_view.show_shop(run_state)
		GameEnums.NodeType.TREASURE:
			map_view.refresh()
			overlay_view.show_treasure(run_state)
		_:
			map_view.refresh()


func _on_boss_challenge_requested() -> void:
	if mesh_map == null or run_state == null:
		return
	if not mesh_map.can_challenge_boss():
		return
	var encounter: Dictionary = ContentDB.create_boss_encounter(run_state.boss_weakened_count)
	_start_combat(encounter, "BOSS")


func _start_combat(encounter: Dictionary, battle_kind: String) -> void:
	if combat_engine != null and combat_engine.battle_ended.is_connected(_on_battle_ended):
		combat_engine.battle_ended.disconnect(_on_battle_ended)

	combat_engine = CombatEngine.new()
	_current_battle_kind = battle_kind
	_battle_finished_handled = false
	combat_engine.battle_ended.connect(_on_battle_ended)

	var weaken_summary: String = str(encounter.get("weaken_summary", ""))
	combat_view.bind_engine(combat_engine, weaken_summary)
	combat_engine.start_battle(run_state, encounter)

	title_view.visible = false
	map_view.visible = false
	overlay_view.visible = false
	combat_view.visible = true
	combat_view.refresh()


func _on_battle_ended(victory: bool) -> void:
	if _battle_finished_handled:
		return
	_battle_finished_handled = true

	if combat_view != null and combat_view.has_method("skip_vfx"):
		combat_view.skip_vfx()

	if not victory:
		run_state.player_hp = 0
		_auto_save()
		overlay_view.show_run_result(false, run_state, mesh_map.visited_node_ids.size())
		return

	if _current_battle_kind == "BOSS":
		run_state.boss_defeated = true
		_auto_save()
		overlay_view.show_run_result(true, run_state, mesh_map.visited_node_ids.size())
		return

	var owned_uniques: Array[String] = run_state.get_owned_unique_card_ids()
	if _current_battle_kind == "ELITE_WEAKEN":
		run_state.boss_weakened_count += 1
		var elite_gold: int = 45
		run_state.gold += elite_gold
		_auto_save()
		var rewards: Array[CardData] = ContentDB.get_random_reward_cards(3, "ELITE", owned_uniques)
		overlay_view.show_combat_reward(run_state, rewards, elite_gold, true)
	else:
		var normal_gold: int = 25
		run_state.gold += normal_gold
		_auto_save()
		var rewards: Array[CardData] = ContentDB.get_random_reward_cards(3, "NORMAL", owned_uniques)
		overlay_view.show_combat_reward(run_state, rewards, normal_gold, false)


func _on_overlay_closed() -> void:
	_auto_save()
	title_view.visible = false
	combat_view.visible = false
	overlay_view.visible = false
	map_view.visible = true
	map_view.refresh()
