class_name MapView
extends Control

signal node_selected(node_id: int)
signal boss_challenge_requested()
signal deck_editor_requested()
signal return_to_title_requested()

const BASE_STANDEE_SIZE := Vector2(126.0, 96.0)

var mesh_map: MeshMap = null
var run_state: RunState = null

var _top_bar: PanelContainer = null
var _return_button: Button = null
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
var _node_icon_rects: Dictionary = {} # int -> TextureRect
var _node_title_labels: Dictionary = {} # int -> Label
var _node_tag_labels: Dictionary = {} # int -> Label
var _node_base_pos: Dictionary = {} # int -> Vector2
var _hovered_node_id: int = -1
var _hover_lifts: Dictionary = {} # int -> float


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	resized.connect(_on_resized)
	if mesh_map != null and run_state != null:
		refresh()


func _process(delta: float) -> void:
	if not visible or _node_buttons.is_empty():
		return
	var dirty: bool = false
	for nid: int in _node_buttons.keys():
		var target_lift: float = 9.0 if nid == _hovered_node_id else 0.0
		var cur_lift: float = float(_hover_lifts.get(nid, 0.0))
		if absf(target_lift - cur_lift) > 0.1:
			var next_lift: float = lerpf(cur_lift, target_lift, clampf(delta * 14.0, 0.0, 1.0))
			_hover_lifts[nid] = next_lift
			var btn: Button = _node_buttons[nid]
			if btn != null and is_instance_valid(btn) and _node_base_pos.has(nid):
				var base_p: Vector2 = _node_base_pos[nid]
				btn.position = Vector2(base_p.x, base_p.y - next_lift)
			dirty = true
	if dirty:
		queue_redraw()


func setup(map_ref: MeshMap, state_ref: RunState) -> void:
	mesh_map = map_ref
	run_state = state_ref
	_hovered_node_id = -1
	_hover_lifts.clear()
	if is_inside_tree():
		_rebuild_node_buttons()
		refresh()


func _build_ui() -> void:
	# 直立节点立牌层（置于 _draw() 45° 平面路径之上，顶部栏之下）
	_nodes_layer = Control.new()
	_nodes_layer.name = "NodesLayer"
	_nodes_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_nodes_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_nodes_layer)

	# 顶部极简细线状态栏（参照 ui_clean_ref.png 清爽留白气质）
	_top_bar = PanelContainer.new()
	_top_bar.name = "TopBar"
	_top_bar.anchor_left = 0.0
	_top_bar.anchor_top = 0.0
	_top_bar.anchor_right = 1.0
	_top_bar.anchor_bottom = 0.0
	_top_bar.offset_left = 0.0
	_top_bar.offset_top = 0.0
	_top_bar.offset_right = 0.0
	_top_bar.offset_bottom = 82.0
	var top_style := StyleBoxFlat.new()
	top_style.bg_color = Color(0.06, 0.07, 0.10, 0.92)
	top_style.border_color = Color(0.56, 0.66, 0.78, 0.28)
	top_style.border_width_bottom = 1
	top_style.content_margin_left = 16
	top_style.content_margin_right = 16
	top_style.content_margin_top = 8
	top_style.content_margin_bottom = 8
	_top_bar.add_theme_stylebox_override("panel", top_style)
	add_child(_top_bar)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 14)
	_top_bar.add_child(top_hbox)

	# 左上角极简返回主舰按钮
	_return_button = Button.new()
	_return_button.name = "ReturnToTitleButton"
	_return_button.text = "← 返回主舰"
	_return_button.custom_minimum_size = Vector2(108.0, 56.0)
	_return_button.add_theme_font_size_override("font_size", 13)
	_return_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_return_button.pressed.connect(func() -> void: return_to_title_requested.emit())
	_apply_clean_button_style(
		_return_button,
		Color(0.10, 0.12, 0.16, 0.85),
		Color(0.16, 0.20, 0.28, 0.95),
		Color(0.08, 0.10, 0.14, 0.95),
		Color(0.62, 0.72, 0.84, 0.42),
		1,
		Color(0.84, 0.90, 0.96)
	)
	top_hbox.add_child(_return_button)

	var stats_vbox := VBoxContainer.new()
	stats_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_vbox.add_theme_constant_override("separation", 5)
	top_hbox.add_child(stats_vbox)

	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 18)
	stats_vbox.add_child(stats_row)

	var layer_lbl := _make_stat_label("◆ LAYER 01 · 仿真生态温室", Color(0.92, 0.95, 0.98), 15)
	_hp_label = _make_stat_label("耐久 60/60", Color(0.96, 0.56, 0.58), 15)
	_gold_label = _make_stat_label("算力 100", Color(0.96, 0.84, 0.44), 15)
	_progress_label = _make_stat_label("权限 0/5", Color(0.46, 0.92, 0.84), 15)
	_weaken_label = _make_stat_label("破坏设施 0", Color(0.86, 0.66, 0.98), 15)

	stats_row.add_child(layer_lbl)
	stats_row.add_child(_hp_label)
	stats_row.add_child(_gold_label)
	stats_row.add_child(_progress_label)
	stats_row.add_child(_weaken_label)

	_relic_label = _make_stat_label("◆ 核心插槽: 未装备 ｜ 超频电源: 无 ｜ 常驻模块: 无", Color(0.68, 0.75, 0.84), 12)
	stats_vbox.add_child(_relic_label)

	_deck_editor_button = Button.new()
	_deck_editor_button.name = "DeckEditorButton"
	_deck_editor_button.custom_minimum_size = Vector2(216.0, 58.0)
	_deck_editor_button.add_theme_font_size_override("font_size", 13)
	_deck_editor_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_deck_editor_button.pressed.connect(func() -> void: deck_editor_requested.emit())
	_apply_clean_button_style(
		_deck_editor_button,
		Color(0.10, 0.15, 0.22, 0.90),
		Color(0.15, 0.23, 0.34, 0.96),
		Color(0.08, 0.12, 0.18, 0.96),
		Color(0.46, 0.78, 0.96, 0.65),
		1,
		Color(0.92, 0.97, 1.0)
	)
	top_hbox.add_child(_deck_editor_button)

	_boss_button = Button.new()
	_boss_button.name = "BossChallengeButton"
	_boss_button.custom_minimum_size = Vector2(224.0, 58.0)
	_boss_button.add_theme_font_size_override("font_size", 14)
	_boss_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_boss_button.pressed.connect(func() -> void: boss_challenge_requested.emit())
	top_hbox.add_child(_boss_button)

	# 底部极简提示细线栏
	_hint_panel = PanelContainer.new()
	_hint_panel.name = "HintPanel"
	_hint_panel.anchor_left = 0.0
	_hint_panel.anchor_top = 1.0
	_hint_panel.anchor_right = 1.0
	_hint_panel.anchor_bottom = 1.0
	_hint_panel.offset_left = 28.0
	_hint_panel.offset_top = -50.0
	_hint_panel.offset_right = -28.0
	_hint_panel.offset_bottom = -10.0
	add_child(_hint_panel)

	_hint_label = Label.new()
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_font_size_override("font_size", 13)
	_hint_panel.add_child(_hint_label)


func _make_stat_label(text: String, color: Color, font_size: int) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_font_size_override("font_size", font_size)
	return lbl


func _get_stage_rect() -> Rect2:
	var w: float = maxf(size.x, 1280.0)
	var h: float = maxf(size.y, 720.0)
	return Rect2(32.0, 92.0, w - 64.0, h - 148.0)


## 45° 伪 3D 侧视角透视投影：将归一化平面坐标 (u, v) 投影到倾斜平铺的透视平面上
func _project_pseudo3d(norm_pos: Vector2) -> Dictionary:
	var rect: Rect2 = _get_stage_rect()
	var u: float = clampf(norm_pos.x, 0.0, 1.0)
	var v: float = clampf(norm_pos.y, 0.0, 1.0)
	# 远小近大透视缩放（45° 俯仰侧视）
	var depth_scale: float = lerpf(0.75, 1.07, v)
	var cx: float = rect.position.x + rect.size.x * 0.5
	var half_w: float = rect.size.x * 0.46
	var px: float = cx + (u - 0.5) * 2.0 * half_w * depth_scale

	# 纵深压缩（y 方向透视平铺感），顶部留出给远景直立图标的空间
	var y_top: float = rect.position.y + rect.size.y * 0.28
	var y_bottom: float = rect.position.y + rect.size.y * 0.90
	var v_persp: float = pow(v, 1.12)
	var py: float = lerpf(y_top, y_bottom, v_persp)
	return {
		"pos": Vector2(px, py),
		"scale": depth_scale,
	}


func _get_node_floor_pos(node_id: int) -> Vector2:
	var data: Dictionary = mesh_map.get_node_data(node_id)
	var norm_pos: Vector2 = data.get("pos", Vector2(0.5, 0.5))
	var proj: Dictionary = _project_pseudo3d(norm_pos)
	return proj["pos"] as Vector2


func _get_node_depth_scale(node_id: int) -> float:
	var data: Dictionary = mesh_map.get_node_data(node_id)
	var norm_pos: Vector2 = data.get("pos", Vector2(0.5, 0.5))
	var proj: Dictionary = _project_pseudo3d(norm_pos)
	return float(proj["scale"])


func _rebuild_node_buttons() -> void:
	for child: Node in _nodes_layer.get_children():
		child.queue_free()
	_node_buttons.clear()
	_node_icon_rects.clear()
	_node_title_labels.clear()
	_node_tag_labels.clear()
	_node_base_pos.clear()
	_hover_lifts.clear()

	if mesh_map == null:
		return

	# 按深度 v 从远到近（画家算法）排列直立节点，近处立牌自然覆盖远处
	var sorted_ids: Array[int] = mesh_map.get_all_node_ids()
	sorted_ids.sort_custom(func(a: int, b: int) -> bool:
		var pa: Vector2 = mesh_map.get_node_data(a).get("pos", Vector2.ZERO)
		var pb: Vector2 = mesh_map.get_node_data(b).get("pos", Vector2.ZERO)
		return pa.y < pb.y
	)

	for nid: int in sorted_ids:
		var data: Dictionary = mesh_map.get_node_data(nid)
		var ntype: int = int(data.get("node_type", GameEnums.NodeType.COMBAT))

		var btn := Button.new()
		btn.name = "MapNode_%d" % nid
		btn.flat = false
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var captured_id: int = nid
		btn.pressed.connect(func() -> void: node_selected.emit(captured_id))
		btn.mouse_entered.connect(func() -> void:
			_hovered_node_id = captured_id
			queue_redraw()
		)
		btn.mouse_exited.connect(func() -> void:
			if _hovered_node_id == captured_id:
				_hovered_node_id = -1
				queue_redraw()
		)

		var vbox := VBoxContainer.new()
		vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vbox.offset_left = 4.0
		vbox.offset_top = 3.0
		vbox.offset_right = -4.0
		vbox.offset_bottom = -3.0
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", 1)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(vbox)

		# 顶部状态小标（起点 / 削弱 / 备份重启 / 已焊死）
		var tag_lbl := Label.new()
		tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag_lbl.add_theme_font_size_override("font_size", 10)
		tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(tag_lbl)

		# 直立朝向玩家的真实节点图标
		var icon_rect := TextureRect.new()
		icon_rect.texture = AssetRegistry.get_map_node_icon(ntype)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.custom_minimum_size = Vector2(46.0, 44.0)
		icon_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(icon_rect)

		# 底部极简舱室名称
		var title_lbl := Label.new()
		title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_lbl.add_theme_font_size_override("font_size", 11)
		title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(title_lbl)

		_nodes_layer.add_child(btn)
		_node_buttons[nid] = btn
		_node_icon_rects[nid] = icon_rect
		_node_tag_labels[nid] = tag_lbl
		_node_title_labels[nid] = title_lbl
		_hover_lifts[nid] = 0.0


func _on_resized() -> void:
	_layout_node_buttons()
	queue_redraw()


func _layout_node_buttons() -> void:
	if mesh_map == null:
		return
	for nid: int in _node_buttons.keys():
		var btn: Button = _node_buttons[nid]
		var floor_p: Vector2 = _get_node_floor_pos(nid)
		var sc: float = _get_node_depth_scale(nid)
		var card_size: Vector2 = BASE_STANDEE_SIZE * clampf(sc, 0.80, 1.06)
		# 直立图标牌底部悬浮在 45° 平铺椭圆底座正上方（Billboard 直立感！）
		var base_top_left := Vector2(floor_p.x - card_size.x * 0.5, floor_p.y - card_size.y - 12.0 * sc)
		_node_base_pos[nid] = base_top_left
		var cur_lift: float = float(_hover_lifts.get(nid, 0.0))
		btn.size = card_size
		btn.custom_minimum_size = card_size
		btn.position = Vector2(base_top_left.x, base_top_left.y - cur_lift)

		var icon_rect: TextureRect = _node_icon_rects.get(nid, null)
		if icon_rect != null:
			var icon_sz: float = clampf(46.0 * sc, 36.0, 52.0)
			icon_rect.custom_minimum_size = Vector2(icon_sz, icon_sz * 0.94)


func refresh() -> void:
	if mesh_map == null or run_state == null:
		return
	if _node_buttons.is_empty():
		_rebuild_node_buttons()

	_layout_node_buttons()

	# 刷新顶部状态栏
	_hp_label.text = "耐久 %d/%d" % [run_state.player_hp, run_state.player_max_hp]
	_gold_label.text = "算力 %d" % run_state.gold
	var visited_count: int = mesh_map.visited_node_ids.size()
	_progress_label.text = "权限 %d/%d" % [visited_count, mesh_map.boss_unlock_threshold]
	_weaken_label.text = "破坏设施 %d" % run_state.boss_weakened_count

	var active_count: int = run_state.get_active_deck().size()
	var collection_count: int = run_state.collection.size()
	var eff_limit: int = run_state.get_effective_deck_limit()
	var mode_tag: String = ("兼容%d" % eff_limit) if run_state.deck_size_mode == RunState.DECK_SIZE_LARGE else ("精简%d" % eff_limit)
	_deck_editor_button.text = "◆ 指令缓存集 (%s)\n出战 %d/%d · 已破解 %d" % [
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
			other_names.append(str(r.get("name", "模块")))
	var other_str: String = "、".join(other_names) if not other_names.is_empty() else "无"
	_relic_label.text = "◆ 核心插槽: %s(%d枚) ｜ 超频电源: %s ｜ 常驻模块: %s" % [
		core_name,
		owned_cores_cnt,
		energy_str,
		other_str,
	]

	# 刷新直挑层主按钮
	var can_boss: bool = mesh_map.can_challenge_boss()
	var remaining: int = mesh_map.get_remaining_nodes_for_boss()
	_boss_button.disabled = not can_boss
	if can_boss:
		_boss_button.text = "◆ 直挑层主·芙洛拉\n已破坏 %d 设施 · 随时接入" % run_state.boss_weakened_count
		_apply_clean_button_style(
			_boss_button,
			Color(0.52, 0.10, 0.18, 0.94),
			Color(0.68, 0.14, 0.24, 0.98),
			Color(0.40, 0.08, 0.14, 0.98),
			Color(0.98, 0.78, 0.36, 0.95),
			2,
			Color(1.0, 0.97, 0.92)
		)
	else:
		_boss_button.text = "◇ 权限锁定 · 层主芙洛拉\n还差 %d 舱室解锁" % remaining
		_apply_clean_button_style(
			_boss_button,
			Color(0.10, 0.12, 0.16, 0.78),
			Color(0.10, 0.12, 0.16, 0.78),
			Color(0.10, 0.12, 0.16, 0.78),
			Color(0.36, 0.42, 0.52, 0.36),
			1,
			Color(0.52, 0.58, 0.68)
		)

	# 刷新 12 座直立节点立牌状态
	var available_ids: Array[int] = mesh_map.get_available_node_ids()
	for nid: int in _node_buttons.keys():
		var btn: Button = _node_buttons[nid]
		var tag_lbl: Label = _node_tag_labels[nid]
		var title_lbl: Label = _node_title_labels[nid]
		var icon_rect: TextureRect = _node_icon_rects[nid]

		var data: Dictionary = mesh_map.get_node_data(nid)
		var ntype: int = int(data["node_type"])
		var subtitle: String = str(data.get("subtitle", ""))
		var is_start: bool = mesh_map.is_start_node(nid)
		var is_visited: bool = mesh_map.is_visited(nid)
		var is_current: bool = (nid == mesh_map.current_node_id)
		var is_available: bool = available_ids.has(nid)
		var is_corrupted_warn: bool = mesh_map.will_node_trigger_corruption(nid)

		btn.disabled = not is_available
		btn.tooltip_text = "#%d %s · %s" % [nid, GameEnums.node_type_name(ntype), subtitle]

		var tag_txt: String = "#%d · %s" % [nid, GameEnums.node_type_name(ntype)]
		if is_current:
			tag_txt = "◆ 当前舱室 #%d" % nid
		elif is_visited:
			tag_txt = "✕ 已焊死 #%d" % nid
		elif is_corrupted_warn:
			tag_txt = "⚠ 备份重启 #%d" % nid
		elif is_start and mesh_map.current_node_id == -1:
			tag_txt = "◆ 接入起点 #%d" % nid
		elif ntype == GameEnums.NodeType.ELITE_WEAKEN:
			tag_txt = "◆ 破坏设施 #%d" % nid

		tag_lbl.text = tag_txt
		title_lbl.text = subtitle

		var accent_col: Color = _node_type_accent_color(ntype)
		if is_corrupted_warn:
			accent_col = Color(0.98, 0.38, 0.58)

		if is_current:
			_apply_clean_button_style(
				btn,
				Color(0.20, 0.16, 0.08, 0.90),
				Color(0.20, 0.16, 0.08, 0.90),
				Color(0.20, 0.16, 0.08, 0.90),
				Color(0.98, 0.82, 0.34, 0.96),
				2,
				Color.WHITE
			)
			tag_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.44))
			title_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.86))
			icon_rect.modulate = Color(1.05, 1.0, 0.90, 1.0)
		elif is_visited:
			_apply_clean_button_style(
				btn,
				Color(0.08, 0.09, 0.12, 0.65),
				Color(0.08, 0.09, 0.12, 0.65),
				Color(0.08, 0.09, 0.12, 0.65),
				Color(0.28, 0.32, 0.40, 0.32),
				1,
				Color(0.45, 0.48, 0.55)
			)
			tag_lbl.add_theme_color_override("font_color", Color(0.44, 0.48, 0.56))
			title_lbl.add_theme_color_override("font_color", Color(0.44, 0.48, 0.56))
			icon_rect.modulate = Color(0.40, 0.44, 0.50, 0.48)
		elif is_available:
			var border_c: Color = Color(1.0, 0.44, 0.64, 0.95) if is_corrupted_warn else Color(0.32, 0.94, 0.82, 0.92)
			_apply_clean_button_style(
				btn,
				Color(0.09, 0.13, 0.18, 0.86),
				Color(0.14, 0.20, 0.28, 0.96),
				Color(0.07, 0.10, 0.15, 0.96),
				border_c,
				2,
				Color.WHITE
			)
			tag_lbl.add_theme_color_override("font_color", border_c.lightened(0.12))
			title_lbl.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
			icon_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)
		else:
			_apply_clean_button_style(
				btn,
				Color(0.08, 0.10, 0.14, 0.72),
				Color(0.08, 0.10, 0.14, 0.72),
				Color(0.08, 0.10, 0.14, 0.72),
				accent_col.darkened(0.35),
				1,
				Color(0.72, 0.76, 0.84)
			)
			tag_lbl.add_theme_color_override("font_color", accent_col.lightened(0.08) if is_corrupted_warn else Color(0.60, 0.68, 0.78))
			title_lbl.add_theme_color_override("font_color", Color(0.76, 0.80, 0.88))
			icon_rect.modulate = Color(0.82, 0.86, 0.92, 0.82)

	# 刷新底部极简提示栏
	var hint_style := StyleBoxFlat.new()
	hint_style.corner_radius_top_left = 4
	hint_style.corner_radius_top_right = 4
	hint_style.corner_radius_bottom_left = 4
	hint_style.corner_radius_bottom_right = 4
	hint_style.border_width_left = 1
	hint_style.border_width_right = 1
	hint_style.border_width_top = 1
	hint_style.border_width_bottom = 1
	hint_style.content_margin_left = 16
	hint_style.content_margin_right = 16

	if mesh_map.current_node_id == -1:
		hint_style.bg_color = Color(0.08, 0.12, 0.16, 0.88)
		hint_style.border_color = Color(0.34, 0.88, 0.78, 0.55)
		_hint_label.add_theme_color_override("font_color", Color(0.84, 0.96, 0.94))
		_hint_label.text = "◆ 请从左侧 3 座高亮【接入起点】进入仿真生态温室气密舱网 —— 离舱后气密门永久焊死，走满 5 舱解锁直挑层主·芙洛拉。"
	elif can_boss and mesh_map.is_path_exhausted():
		hint_style.bg_color = Color(0.30, 0.10, 0.14, 0.94)
		hint_style.border_color = Color(0.98, 0.78, 0.34, 0.90)
		_hint_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.80))
		_hint_label.text = "⚠ 当前气密路径已抵尽头！管理员权限已解锁，请点击右上角【直挑层主·芙洛拉】发起终局接管！"
	elif can_boss:
		hint_style.bg_color = Color(0.10, 0.16, 0.14, 0.90)
		hint_style.border_color = Color(0.94, 0.78, 0.34, 0.65)
		_hint_label.add_theme_color_override("font_color", Color(0.96, 0.92, 0.78))
		_hint_label.text = "◆ 层主权限已解锁！可立刻点击右上角【直挑层主·芙洛拉】，或继续沿青色路径推进并破坏【区域控制设施】削弱层主。"
	else:
		hint_style.bg_color = Color(0.07, 0.09, 0.13, 0.88)
		hint_style.border_color = Color(0.44, 0.54, 0.68, 0.38)
		_hint_label.add_theme_color_override("font_color", Color(0.80, 0.86, 0.94))
		_hint_label.text = "◆ 气密隔离舱网（过舱永久焊死）：沿青色平铺连线选择下一座舱室。再推进 %d 个舱室即可解锁【直挑层主·芙洛拉】。" % remaining

	_hint_panel.add_theme_stylebox_override("panel", hint_style)
	queue_redraw()


func _node_type_accent_color(node_type: int) -> Color:
	match node_type:
		GameEnums.NodeType.COMBAT:
			return Color(0.86, 0.44, 0.48)
		GameEnums.NodeType.ELITE_WEAKEN:
			return Color(0.88, 0.46, 0.96)
		GameEnums.NodeType.REST:
			return Color(0.38, 0.86, 0.64)
		GameEnums.NodeType.SHOP:
			return Color(0.96, 0.78, 0.36)
		GameEnums.NodeType.TREASURE:
			return Color(0.42, 0.80, 0.98)
		_:
			return Color(0.62, 0.70, 0.82)


func _apply_clean_button_style(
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
		sb.corner_radius_top_left = 4
		sb.corner_radius_top_right = 4
		sb.corner_radius_bottom_left = 4
		sb.corner_radius_bottom_right = 4
		btn.add_theme_stylebox_override(state_name, sb)
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", font_col)
	btn.add_theme_color_override("font_pressed_color", font_col)
	btn.add_theme_color_override("font_disabled_color", font_col)


func _draw_ellipse_outline(center: Vector2, rx: float, ry: float, col: Color, width: float, segments: int = 32) -> void:
	var pts := PackedVector2Array()
	for i: int in range(segments + 1):
		var a: float = (float(i) / float(segments)) * TAU
		pts.append(Vector2(center.x + cos(a) * rx, center.y + sin(a) * ry))
	draw_polyline(pts, col, width, true)


func _draw_ellipse_filled(center: Vector2, rx: float, ry: float, col: Color, segments: int = 28) -> void:
	var pts := PackedVector2Array()
	for i: int in range(segments):
		var a: float = (float(i) / float(segments)) * TAU
		pts.append(Vector2(center.x + cos(a) * rx, center.y + sin(a) * ry))
	draw_colored_polygon(pts, col)


func _draw_diamond(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array([
		Vector2(center.x, center.y - ry),
		Vector2(center.x + rx, center.y),
		Vector2(center.x, center.y + ry),
		Vector2(center.x - rx, center.y),
	])
	draw_colored_polygon(pts, col)


func _draw() -> void:
	# 极简净色暗炭深空背景（严禁叠加杂乱网格底图！）
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.052, 0.060, 0.084))

	# 顶部极轻斜线装饰点缀（呼应 ui_clean_ref.png 的纤细几何留白感）
	var deco_col := Color(0.58, 0.68, 0.80, 0.14)
	draw_line(Vector2(42.0, 108.0), Vector2(186.0, 108.0), deco_col, 1.0, true)
	_draw_diamond(Vector2(42.0, 108.0), 4.0, 4.0, Color(0.62, 0.78, 0.92, 0.42))
	draw_line(Vector2(size.x - 186.0, 108.0), Vector2(size.x - 42.0, 108.0), deco_col, 1.0, true)
	_draw_diamond(Vector2(size.x - 42.0, 108.0), 4.0, 4.0, Color(0.62, 0.78, 0.92, 0.42))

	if mesh_map == null:
		return

	# 1. 绘制 45° 倾斜透视承载面（轻薄半透明斜梯形甲板轮廓，突出伪 3D 平铺角度）
	var c_tl: Vector2 = _project_pseudo3d(Vector2(0.02, 0.02))["pos"]
	var c_tr: Vector2 = _project_pseudo3d(Vector2(0.98, 0.02))["pos"]
	var c_br: Vector2 = _project_pseudo3d(Vector2(0.98, 0.98))["pos"]
	var c_bl: Vector2 = _project_pseudo3d(Vector2(0.02, 0.98))["pos"]
	draw_colored_polygon(
		PackedVector2Array([c_tl, c_tr, c_br, c_bl]),
		Color(0.085, 0.105, 0.148, 0.56)
	)
	# 底部轻微厚度阴影边缘增强 45° 悬浮平台立体感
	draw_colored_polygon(
		PackedVector2Array([c_bl, c_br, c_br + Vector2(0.0, 8.0), c_bl + Vector2(0.0, 8.0)]),
		Color(0.03, 0.04, 0.06, 0.72)
	)
	draw_polyline(
		PackedVector2Array([c_tl, c_tr, c_br, c_bl, c_tl]),
		Color(0.50, 0.64, 0.80, 0.28),
		1.2,
		true
	)
	for corner: Vector2 in [c_tl, c_tr, c_br, c_bl]:
		_draw_diamond(corner, 4.5, 2.4, Color(0.58, 0.78, 0.94, 0.52))

	var available_ids: Array[int] = mesh_map.get_available_node_ids()

	# 2. 绘制平铺在 45° 平面上的全部网状连线
	for edge: Vector2i in mesh_map.get_edges():
		var p1: Vector2 = _get_node_floor_pos(edge.x)
		var p2: Vector2 = _get_node_floor_pos(edge.y)
		var sc: float = (_get_node_depth_scale(edge.x) + _get_node_depth_scale(edge.y)) * 0.5
		var is_dead: bool = mesh_map.is_visited(edge.x) or mesh_map.is_visited(edge.y)
		var line_col: Color = Color(0.24, 0.28, 0.36, 0.30) if is_dead else Color(0.46, 0.56, 0.70, 0.50)
		var line_w: float = (1.6 if is_dead else 2.4) * sc
		draw_line(p1, p2, line_col, line_w, true)

	# 3. 高亮当前舱室的平铺可行邻接路径
	if mesh_map.current_node_id != -1:
		var curr_p: Vector2 = _get_node_floor_pos(mesh_map.current_node_id)
		var curr_sc: float = _get_node_depth_scale(mesh_map.current_node_id)
		for next_id: int in available_ids:
			var next_p: Vector2 = _get_node_floor_pos(next_id)
			var next_sc: float = _get_node_depth_scale(next_id)
			var avg_sc: float = (curr_sc + next_sc) * 0.5
			var is_corrupt: bool = mesh_map.will_node_trigger_corruption(next_id)
			var beam_col: Color = Color(0.98, 0.42, 0.62, 0.94) if is_corrupt else Color(0.28, 0.92, 0.82, 0.94)
			var glow_col: Color = Color(beam_col.r, beam_col.g, beam_col.b, 0.20)
			draw_line(curr_p, next_p, glow_col, 9.0 * avg_sc, true)
			draw_line(curr_p, next_p, beam_col, 3.6 * avg_sc, true)

	# 4. 高亮已走过的一笔画金色平铺轨迹（带平铺方向箭头）
	if mesh_map.path_history.size() >= 2:
		for i: int in range(mesh_map.path_history.size() - 1):
			var a: int = mesh_map.path_history[i]
			var b: int = mesh_map.path_history[i + 1]
			var pa: Vector2 = _get_node_floor_pos(a)
			var pb: Vector2 = _get_node_floor_pos(b)
			var avg_sc: float = (_get_node_depth_scale(a) + _get_node_depth_scale(b)) * 0.5
			draw_line(pa, pb, Color(1.0, 0.78, 0.24, 0.22), 10.0 * avg_sc, true)
			draw_line(pa, pb, Color(1.0, 0.80, 0.28, 0.98), 4.2 * avg_sc, true)
			var mid: Vector2 = pa.lerp(pb, 0.52)
			var dir: Vector2 = (pb - pa).normalized()
			var perp: Vector2 = Vector2(-dir.y, dir.x)
			var tip: Vector2 = mid + dir * (8.5 * avg_sc)
			var left_pt: Vector2 = mid - dir * (4.5 * avg_sc) + perp * (5.0 * avg_sc)
			var right_pt: Vector2 = mid - dir * (4.5 * avg_sc) - perp * (5.0 * avg_sc)
			draw_colored_polygon(PackedVector2Array([tip, left_pt, right_pt]), Color(1.0, 0.94, 0.58))

	# 5. 在 45° 平面上绘制每个节点的平铺椭圆光环底座 + 垂直支撑引线（承托上方直立图标）
	for nid: int in mesh_map.get_all_node_ids():
		var floor_p: Vector2 = _get_node_floor_pos(nid)
		var sc: float = _get_node_depth_scale(nid)
		var is_visited: bool = mesh_map.is_visited(nid)
		var is_current: bool = (nid == mesh_map.current_node_id)
		var is_available: bool = available_ids.has(nid)
		var is_hovered: bool = (nid == _hovered_node_id)
		var is_corrupt: bool = mesh_map.will_node_trigger_corruption(nid)
		var ntype: int = int(mesh_map.get_node_data(nid).get("node_type", GameEnums.NodeType.COMBAT))

		var hover_mul: float = 1.18 if is_hovered else 1.0
		var rx: float = 34.0 * sc * hover_mul
		var ry: float = 14.5 * sc * hover_mul

		# 地面投影阴影（强化立牌直立于平铺面之上的空间层次）
		_draw_ellipse_filled(floor_p + Vector2(0.0, 4.0 * sc), rx * 0.95, ry * 0.92, Color(0.01, 0.02, 0.03, 0.62))

		var pad_fill := Color(0.12, 0.16, 0.22, 0.85)
		var pad_ring := _node_type_accent_color(ntype)
		if is_current:
			pad_fill = Color(0.32, 0.24, 0.08, 0.92)
			pad_ring = Color(1.0, 0.84, 0.30, 1.0)
		elif is_visited:
			pad_fill = Color(0.08, 0.09, 0.12, 0.72)
			pad_ring = Color(0.32, 0.36, 0.44, 0.45)
		elif is_available:
			pad_fill = Color(0.10, 0.24, 0.24, 0.90) if not is_corrupt else Color(0.28, 0.10, 0.18, 0.90)
			pad_ring = Color(0.30, 0.96, 0.84, 1.0) if not is_corrupt else Color(1.0, 0.42, 0.64, 1.0)
		elif is_corrupt:
			pad_ring = Color(0.92, 0.36, 0.56, 0.82)
		else:
			pad_ring = Color(pad_ring.r, pad_ring.g, pad_ring.b, 0.52)

		_draw_ellipse_filled(floor_p, rx, ry, pad_fill)
		_draw_ellipse_outline(floor_p, rx, ry, pad_ring, 2.2 if (is_current or is_available or is_hovered) else 1.3)
		if is_available or is_current or is_hovered:
			_draw_ellipse_outline(floor_p, rx * 1.24, ry * 1.24, Color(pad_ring.r, pad_ring.g, pad_ring.b, 0.32), 1.2)

		# 平铺中心菱形锚点 + 垂直向上连接立牌底部的纤细引线
		_draw_diamond(floor_p, 5.5 * sc, 2.6 * sc, pad_ring)
		var lift: float = float(_hover_lifts.get(nid, 0.0))
		var stem_top := Vector2(floor_p.x, floor_p.y - (12.0 * sc + lift))
		draw_line(floor_p, stem_top, Color(pad_ring.r, pad_ring.g, pad_ring.b, 0.75), 1.5, true)
