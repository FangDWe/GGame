class_name MapView
extends Control

signal node_selected(node_id: int)
signal boss_challenge_requested()
signal deck_editor_requested()

const NODE_BTN_SIZE := Vector2(138.0, 78.0)

var mesh_map: MeshMap = null
var run_state: RunState = null

var _top_bar: PanelContainer = null
var _hp_label: Label = null
var _gold_label: Label = null
var _progress_label: Label = null
var _weaken_label: Label = null
var _relic_label: Label = null
var _deck_editor_button: Button = null
var _boss_button: Button = null

var _hint_panel: PanelContainer = null
var _hint_label: Label = null

var _nodes_layer: Control = null
var _node_buttons: Dictionary = {} # int -> Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	resized.connect(_on_resized)
	if mesh_map != null and run_state != null:
		refresh()


func setup(map_ref: MeshMap, state_ref: RunState) -> void:
	mesh_map = map_ref
	run_state = state_ref
	if is_inside_tree():
		_rebuild_node_buttons()
		refresh()


func _build_ui() -> void:
	# 地图节点按钮层（置于 _draw() 之上，状态栏之下）
	_nodes_layer = Control.new()
	_nodes_layer.name = "NodesLayer"
	_nodes_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_nodes_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_nodes_layer)

	# 顶部状态栏
	_top_bar = PanelContainer.new()
	_top_bar.name = "TopBar"
	_top_bar.anchor_left = 0.0
	_top_bar.anchor_top = 0.0
	_top_bar.anchor_right = 1.0
	_top_bar.anchor_bottom = 0.0
	_top_bar.offset_left = 0.0
	_top_bar.offset_top = 0.0
	_top_bar.offset_right = 0.0
	_top_bar.offset_bottom = 86.0
	var top_style := StyleBoxFlat.new()
	top_style.bg_color = Color(0.11, 0.13, 0.19, 0.98)
	top_style.border_color = Color(0.28, 0.34, 0.48)
	top_style.border_width_bottom = 2
	top_style.content_margin_left = 18
	top_style.content_margin_right = 18
	top_style.content_margin_top = 10
	top_style.content_margin_bottom = 10
	_top_bar.add_theme_stylebox_override("panel", top_style)
	add_child(_top_bar)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 18)
	_top_bar.add_child(top_hbox)

	var stats_vbox := VBoxContainer.new()
	stats_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_vbox.add_theme_constant_override("separation", 6)
	top_hbox.add_child(stats_vbox)

	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 18)
	stats_vbox.add_child(stats_row)

	_hp_label = _make_stat_label("❤ 60/60", Color(1.0, 0.48, 0.50), 16)
	_gold_label = _make_stat_label("💰 100", Color(1.0, 0.84, 0.30), 16)
	_progress_label = _make_stat_label("📍 进度 0/5 解锁Boss", Color(0.45, 0.96, 0.78), 16)
	_weaken_label = _make_stat_label("⚡ 已削弱 Boss: 0 次", Color(0.92, 0.58, 1.0), 16)

	stats_row.add_child(_hp_label)
	stats_row.add_child(_gold_label)
	stats_row.add_child(_progress_label)
	stats_row.add_child(_weaken_label)

	_relic_label = _make_stat_label("💎 遗物: 无", Color(0.84, 0.87, 0.94), 13)
	stats_vbox.add_child(_relic_label)

	_deck_editor_button = Button.new()
	_deck_editor_button.name = "DeckEditorButton"
	_deck_editor_button.custom_minimum_size = Vector2(226.0, 62.0)
	_deck_editor_button.add_theme_font_size_override("font_size", 14)
	_deck_editor_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_deck_editor_button.pressed.connect(func() -> void: deck_editor_requested.emit())
	_apply_button_style(
		_deck_editor_button,
		Color(0.16, 0.30, 0.48),
		Color(0.22, 0.40, 0.62),
		Color(0.12, 0.22, 0.36),
		Color(0.48, 0.82, 1.0),
		2,
		Color(0.95, 0.98, 1.0)
	)
	top_hbox.add_child(_deck_editor_button)

	_boss_button = Button.new()
	_boss_button.name = "BossChallengeButton"
	_boss_button.custom_minimum_size = Vector2(226.0, 62.0)
	_boss_button.add_theme_font_size_override("font_size", 15)
	_boss_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_boss_button.pressed.connect(func() -> void: boss_challenge_requested.emit())
	top_hbox.add_child(_boss_button)

	# 底部提示栏
	_hint_panel = PanelContainer.new()
	_hint_panel.name = "HintPanel"
	_hint_panel.anchor_left = 0.0
	_hint_panel.anchor_top = 1.0
	_hint_panel.anchor_right = 1.0
	_hint_panel.anchor_bottom = 1.0
	_hint_panel.offset_left = 20.0
	_hint_panel.offset_top = -62.0
	_hint_panel.offset_right = -20.0
	_hint_panel.offset_bottom = -10.0
	add_child(_hint_panel)

	_hint_label = Label.new()
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_font_size_override("font_size", 15)
	_hint_panel.add_child(_hint_label)


func _make_stat_label(text: String, color: Color, font_size: int) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_font_size_override("font_size", font_size)
	return lbl


func _get_map_rect() -> Rect2:
	var w: float = maxf(size.x, 1280.0)
	var h: float = maxf(size.y, 720.0)
	return Rect2(36.0, 100.0, w - 72.0, h - 176.0)


func _get_node_center(node_id: int) -> Vector2:
	var rect: Rect2 = _get_map_rect()
	var data: Dictionary = mesh_map.get_node_data(node_id)
	var norm_pos: Vector2 = data.get("pos", Vector2(0.5, 0.5))
	return Vector2(
		rect.position.x + norm_pos.x * rect.size.x,
		rect.position.y + norm_pos.y * rect.size.y
	)


func _rebuild_node_buttons() -> void:
	for child: Node in _nodes_layer.get_children():
		child.queue_free()
	_node_buttons.clear()

	if mesh_map == null:
		return

	for nid: int in mesh_map.get_all_node_ids():
		var btn := Button.new()
		btn.name = "MapNode_%d" % nid
		btn.size = NODE_BTN_SIZE
		btn.custom_minimum_size = NODE_BTN_SIZE
		btn.add_theme_font_size_override("font_size", 13)
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var captured_id: int = nid
		btn.pressed.connect(func() -> void: node_selected.emit(captured_id))
		_nodes_layer.add_child(btn)
		_node_buttons[nid] = btn


func _on_resized() -> void:
	_layout_node_buttons()
	queue_redraw()


func _layout_node_buttons() -> void:
	if mesh_map == null:
		return
	for nid: int in _node_buttons.keys():
		var btn: Button = _node_buttons[nid]
		var center: Vector2 = _get_node_center(nid)
		btn.position = center - NODE_BTN_SIZE * 0.5
		btn.size = NODE_BTN_SIZE


func refresh() -> void:
	if mesh_map == null or run_state == null:
		return
	if _node_buttons.is_empty():
		_rebuild_node_buttons()

	_layout_node_buttons()

	# 刷新顶部状态栏
	_hp_label.text = "❤ 血量: %d/%d" % [run_state.player_hp, run_state.player_max_hp]
	_gold_label.text = "💰 金币: %d" % run_state.gold
	var visited_count: int = mesh_map.visited_node_ids.size()
	_progress_label.text = "📍 进度 %d/%d 解锁Boss" % [visited_count, mesh_map.boss_unlock_threshold]
	_weaken_label.text = "⚡ 已削弱 Boss: %d 次" % run_state.boss_weakened_count

	var active_count: int = run_state.get_active_deck().size()
	var collection_count: int = run_state.collection.size()
	var eff_limit: int = run_state.get_effective_deck_limit()
	var mode_tag: String = ("大%d" % eff_limit) if run_state.deck_size_mode == RunState.DECK_SIZE_LARGE else ("小%d" % eff_limit)
	_deck_editor_button.text = "【牌库与核心 (%s)】\n出战 %d/%d · 收藏 %d" % [
		mode_tag,
		active_count,
		eff_limit,
		collection_count,
	]

	var core_relic: Dictionary = ContentDB.get_core_relic_by_id(run_state.equipped_core_relic_id)
	var core_name: String = str(core_relic.get("name", "未装备")) if not core_relic.is_empty() else "未装备"
	var owned_cores_cnt: int = run_state.get_owned_core_relics().size()
	var energy_relic: Dictionary = run_state.get_equipped_energy_relic()
	var energy_str: String = str(energy_relic.get("name", "无")) if not energy_relic.is_empty() else "无"
	var other_names: Array[String] = []
	for r: Dictionary in run_state.relics:
		if not bool(r.get("is_core", false)) and not bool(r.get("is_energy_relic", false)):
			other_names.append(str(r.get("name", "遗物")))
	var other_str: String = "、".join(other_names) if not other_names.is_empty() else "无"
	_relic_label.text = "💎 装备核心: %s(共%d个) ｜ ⚡能量遗物: %s ｜ 常规遗物: %s" % [
		core_name,
		owned_cores_cnt,
		energy_str,
		other_str,
	]

	# 刷新 Boss 按钮
	var can_boss: bool = mesh_map.can_challenge_boss()
	var remaining: int = mesh_map.get_remaining_nodes_for_boss()
	_boss_button.disabled = not can_boss
	if can_boss:
		_boss_button.text = "【直接挑战 Boss】\n已削弱 %d 次 · 随时开战" % run_state.boss_weakened_count
		_apply_button_style(
			_boss_button,
			Color(0.76, 0.14, 0.20),
			Color(0.90, 0.20, 0.26),
			Color(0.58, 0.10, 0.14),
			Color(1.0, 0.82, 0.28),
			3,
			Color(1.0, 0.98, 0.94)
		)
	else:
		_boss_button.text = "【直接挑战 Boss】\n还差 %d 个节点解锁" % remaining
		_apply_button_style(
			_boss_button,
			Color(0.20, 0.22, 0.28),
			Color(0.20, 0.22, 0.28),
			Color(0.20, 0.22, 0.28),
			Color(0.35, 0.38, 0.46),
			2,
			Color(0.58, 0.62, 0.70)
		)

	# 刷新地图节点按钮状态
	var available_ids: Array[int] = mesh_map.get_available_node_ids()
	for nid: int in _node_buttons.keys():
		var btn: Button = _node_buttons[nid]
		var data: Dictionary = mesh_map.get_node_data(nid)
		var ntype: int = int(data["node_type"])
		var type_name: String = GameEnums.node_type_name(ntype)
		var subtitle: String = str(data.get("subtitle", ""))
		var is_start: bool = mesh_map.is_start_node(nid)
		var is_visited: bool = mesh_map.is_visited(nid)
		var is_current: bool = (nid == mesh_map.current_node_id)
		var is_available: bool = available_ids.has(nid)

		var tag: String = ""
		if is_current:
			tag = " [当前]"
		elif is_visited:
			tag = " [已封闭]"
		elif is_start and mesh_map.current_node_id == -1:
			tag = " [起点]"
		elif is_start:
			tag = " (起点)"

		var is_corrupted_warn: bool = mesh_map.will_node_trigger_corruption(nid)
		var warn_tag: String = " [⚠腐化]" if is_corrupted_warn else ""

		btn.text = "#%d%s\n%s%s\n%s" % [nid, tag, type_name, warn_tag, subtitle]
		btn.disabled = not is_available

		var base_color: Color = _node_type_base_color(ntype)
		if is_corrupted_warn:
			base_color = Color(0.46, 0.14, 0.28)
		if is_current:
			_apply_button_style(
				btn,
				Color(0.45, 0.34, 0.12),
				Color(0.45, 0.34, 0.12),
				Color(0.45, 0.34, 0.12),
				Color(1.0, 0.84, 0.25),
				4,
				Color(1.0, 0.96, 0.75)
			)
		elif is_visited:
			_apply_button_style(
				btn,
				Color(0.14, 0.15, 0.19),
				Color(0.14, 0.15, 0.19),
				Color(0.14, 0.15, 0.19),
				Color(0.28, 0.30, 0.36),
				1,
				Color(0.46, 0.49, 0.56)
			)
		elif is_available:
			var avail_border: Color = Color(1.0, 0.42, 0.62) if is_corrupted_warn else Color(0.26, 0.96, 0.74)
			_apply_button_style(
				btn,
				base_color.lightened(0.08),
				base_color.lightened(0.20),
				base_color.darkened(0.10),
				avail_border,
				3,
				Color(0.98, 0.99, 1.0)
			)
		else:
			_apply_button_style(
				btn,
				base_color.darkened(0.42),
				base_color.darkened(0.42),
				base_color.darkened(0.42),
				Color(0.76, 0.28, 0.46) if is_corrupted_warn else base_color.darkened(0.15),
				2 if is_corrupted_warn else 1,
				Color(0.95, 0.76, 0.82) if is_corrupted_warn else Color(0.70, 0.74, 0.82)
			)

	# 刷新底部提示横幅
	var hint_style := StyleBoxFlat.new()
	hint_style.corner_radius_top_left = 8
	hint_style.corner_radius_top_right = 8
	hint_style.corner_radius_bottom_left = 8
	hint_style.corner_radius_bottom_right = 8
	hint_style.border_width_left = 2
	hint_style.border_width_right = 2
	hint_style.border_width_top = 2
	hint_style.border_width_bottom = 2
	hint_style.content_margin_left = 16
	hint_style.content_margin_right = 16

	if mesh_map.current_node_id == -1:
		hint_style.bg_color = Color(0.12, 0.20, 0.24, 0.95)
		hint_style.border_color = Color(0.26, 0.86, 0.72)
		_hint_label.add_theme_color_override("font_color", Color(0.86, 0.98, 0.94))
		_hint_label.text = "【开局选点】点击左侧任意绿色高亮【起点】节点开始一笔画探索！走过的节点会永久封闭，走满 5 节点随时可直面 Boss。"
	elif can_boss and mesh_map.is_path_exhausted():
		hint_style.bg_color = Color(0.46, 0.14, 0.14, 0.98)
		hint_style.border_color = Color(1.0, 0.82, 0.25)
		_hint_label.add_theme_color_override("font_color", Color(1.0, 0.96, 0.82))
		_hint_label.text = "⚠ 一笔画路径已达尽头！已满足 Boss 门槛，请立刻点击右上角【直接挑战 Boss】开启最终决战！"
	elif can_boss:
		hint_style.bg_color = Color(0.18, 0.26, 0.16, 0.95)
		hint_style.border_color = Color(0.95, 0.78, 0.26)
		_hint_label.add_theme_color_override("font_color", Color(0.98, 0.95, 0.80))
		_hint_label.text = "✅ Boss 挑战已解锁！可直接点击右上角【直接挑战 Boss】，或继续沿青色高亮连线发育并击杀【削弱精英】！"
	else:
		hint_style.bg_color = Color(0.12, 0.15, 0.22, 0.95)
		hint_style.border_color = Color(0.35, 0.45, 0.65)
		_hint_label.add_theme_color_override("font_color", Color(0.86, 0.91, 0.98))
		_hint_label.text = "【一笔画推进】沿青色高亮边选择下一个未访问节点（已封闭节点不可回头）。再走 %d 个节点即可解锁【直接挑战 Boss】！" % remaining

	_hint_panel.add_theme_stylebox_override("panel", hint_style)
	queue_redraw()


func _node_type_base_color(node_type: int) -> Color:
	match node_type:
		GameEnums.NodeType.COMBAT:
			return Color(0.32, 0.20, 0.24)
		GameEnums.NodeType.ELITE_WEAKEN:
			return Color(0.46, 0.15, 0.42)
		GameEnums.NodeType.REST:
			return Color(0.15, 0.36, 0.25)
		GameEnums.NodeType.SHOP:
			return Color(0.44, 0.32, 0.14)
		GameEnums.NodeType.TREASURE:
			return Color(0.16, 0.32, 0.48)
		_:
			return Color(0.24, 0.27, 0.34)


func _apply_button_style(
	btn: Button,
	normal_bg: Color,
	hover_bg: Color,
	pressed_bg: Color,
	border_col: Color,
	border_w: int,
	font_col: Color
) -> void:
	for state_name: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := StyleBoxFlat.new()
		if state_name == "hover":
			sb.bg_color = hover_bg
		elif state_name == "pressed":
			sb.bg_color = pressed_bg
		else:
			sb.bg_color = normal_bg
		sb.border_color = border_col
		sb.border_width_left = border_w
		sb.border_width_right = border_w
		sb.border_width_top = border_w
		sb.border_width_bottom = border_w
		sb.corner_radius_top_left = 10
		sb.corner_radius_top_right = 10
		sb.corner_radius_bottom_left = 10
		sb.corner_radius_bottom_right = 10
		btn.add_theme_stylebox_override(state_name, sb)
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", font_col)
	btn.add_theme_color_override("font_pressed_color", font_col)
	btn.add_theme_color_override("font_disabled_color", font_col)


func _draw() -> void:
	# 背景底色
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.08, 0.12))

	var map_rect: Rect2 = _get_map_rect()
	draw_rect(map_rect, Color(0.10, 0.12, 0.17, 0.95), true)
	draw_rect(map_rect, Color(0.22, 0.27, 0.38, 0.9), false, 2.0)

	if mesh_map == null:
		return

	var available_ids: Array[int] = mesh_map.get_available_node_ids()

	# 先绘制所有网状基础连线
	for edge: Vector2i in mesh_map.get_edges():
		var p1: Vector2 = _get_node_center(edge.x)
		var p2: Vector2 = _get_node_center(edge.y)
		var is_dead: bool = mesh_map.is_visited(edge.x) or mesh_map.is_visited(edge.y)
		var line_col: Color = Color(0.24, 0.27, 0.35, 0.45) if is_dead else Color(0.36, 0.42, 0.56, 0.72)
		var line_w: float = 2.0 if is_dead else 2.8
		draw_line(p1, p2, line_col, line_w, true)

	# 高亮当前节点的可行邻接边
	if mesh_map.current_node_id != -1:
		var curr_p: Vector2 = _get_node_center(mesh_map.current_node_id)
		for next_id: int in available_ids:
			var next_p: Vector2 = _get_node_center(next_id)
			draw_line(curr_p, next_p, Color(0.24, 0.94, 0.74, 0.95), 4.6, true)

	# 高亮一笔画已走轨迹
	if mesh_map.path_history.size() >= 2:
		for i: int in range(mesh_map.path_history.size() - 1):
			var a: int = mesh_map.path_history[i]
			var b: int = mesh_map.path_history[i + 1]
			var pa: Vector2 = _get_node_center(a)
			var pb: Vector2 = _get_node_center(b)
			draw_line(pa, pb, Color(1.0, 0.78, 0.22, 1.0), 5.6, true)
			# 绘制方向中点提示
			var mid: Vector2 = pa.lerp(pb, 0.5)
			var dir: Vector2 = (pb - pa).normalized()
			var perp: Vector2 = Vector2(-dir.y, dir.x)
			var tip: Vector2 = mid + dir * 9.0
			var left_pt: Vector2 = mid - dir * 5.0 + perp * 6.0
			var right_pt: Vector2 = mid - dir * 5.0 - perp * 6.0
			draw_colored_polygon(PackedVector2Array([tip, left_pt, right_pt]), Color(1.0, 0.92, 0.45))
