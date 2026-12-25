class_name MapView
extends Control

signal node_selected(node_id: int)
signal boss_challenge_requested()
signal deck_editor_requested()
signal return_to_title_requested()

const BASE_HITBOX_SIZE := Vector2(96.0, 96.0)
const BASE_ICON_SIZE := 62.0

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
var _node_buttons: Dictionary = {} # int -> Button (透明无框热区)
var _node_icon_rects: Dictionary = {} # int -> TextureRect (独立直立图标)
var _node_mark_overlays: Dictionary = {} # int -> Control (当前节点菱形 / 已封闭 × 矢量印记)
var _node_title_labels: Dictionary = {} # int -> Label (极轻量无框单行舱名)
var _node_base_pos: Dictionary = {} # int -> Vector2
var _node_z_order: Dictionary = {} # int -> int
var _hovered_node_id: int = -1
var _hover_lifts: Dictionary = {} # int -> float
var _hover_scales: Dictionary = {} # int -> float
var _anim_time: float = 0.0

# 悬停无厚框轻浮窗
var _hover_tip_panel: PanelContainer = null
var _hover_tip_title: Label = null
var _hover_tip_meta: Label = null
var _hover_tip_desc: Label = null
var _hover_tip_accent: ColorRect = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	resized.connect(_on_resized)
	if mesh_map != null and run_state != null:
		refresh()


func _process(delta: float) -> void:
	if not visible or mesh_map == null or _node_buttons.is_empty():
		return

	_anim_time += delta
	var has_pulse: bool = false

	for nid: int in _node_buttons.keys():
		var is_hovered: bool = (nid == _hovered_node_id)
		var target_lift: float = 10.0 if is_hovered else 0.0
		var cur_lift: float = float(_hover_lifts.get(nid, 0.0))
		var target_scale: float = 1.16 if is_hovered else 1.0
		var cur_scale: float = float(_hover_scales.get(nid, 1.0))

		var next_lift: float = cur_lift
		var next_scale: float = cur_scale
		var moved: bool = false

		if absf(target_lift - cur_lift) > 0.08:
			next_lift = lerpf(cur_lift, target_lift, clampf(delta * 14.0, 0.0, 1.0))
			_hover_lifts[nid] = next_lift
			moved = true
		elif cur_lift != target_lift:
			next_lift = target_lift
			_hover_lifts[nid] = next_lift
			moved = true

		if absf(target_scale - cur_scale) > 0.004:
			next_scale = lerpf(cur_scale, target_scale, clampf(delta * 14.0, 0.0, 1.0))
			_hover_scales[nid] = next_scale
			moved = true
		elif cur_scale != target_scale:
			next_scale = target_scale
			_hover_scales[nid] = next_scale
			moved = true

		if moved:
			_apply_node_transform(nid, next_lift, next_scale)

		var mark_ctrl: Control = _node_mark_overlays.get(nid, null)
		if mark_ctrl != null and is_instance_valid(mark_ctrl) and nid == mesh_map.current_node_id:
			mark_ctrl.queue_redraw()
			has_pulse = true

	if _hovered_node_id != -1 and _hover_tip_panel != null and _hover_tip_panel.visible:
		_position_hover_tip(_hovered_node_id)

	if has_pulse or not mesh_map.get_available_node_ids().is_empty() or _hovered_node_id != -1:
		queue_redraw()


func setup(map_ref: MeshMap, state_ref: RunState) -> void:
	mesh_map = map_ref
	run_state = state_ref
	_hovered_node_id = -1
	_hover_lifts.clear()
	_hover_scales.clear()
	if is_inside_tree():
		_rebuild_node_buttons()
		refresh()


func set_hovered_node(node_id: int) -> void:
	if _hovered_node_id == node_id:
		return
	var prev_id: int = _hovered_node_id
	_hovered_node_id = node_id

	if prev_id != -1 and _node_buttons.has(prev_id):
		var prev_btn: Button = _node_buttons[prev_id]
		if prev_btn != null and is_instance_valid(prev_btn):
			prev_btn.z_index = int(_node_z_order.get(prev_id, 0))

	if _hovered_node_id != -1 and _node_buttons.has(_hovered_node_id):
		var cur_btn: Button = _node_buttons[_hovered_node_id]
		if cur_btn != null and is_instance_valid(cur_btn):
			cur_btn.z_index = 40
		_update_hover_tip(_hovered_node_id)
	else:
		if _hover_tip_panel != null:
			_hover_tip_panel.visible = false

	queue_redraw()


func _build_ui() -> void:
	# 直立无框节点层（置于 _draw() 45° 平面路径与发光底座之上，顶部栏之下）
	_nodes_layer = Control.new()
	_nodes_layer.name = "NodesLayer"
	_nodes_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_nodes_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_nodes_layer)

	# 悬停无厚框简洁信息提示层
	_build_hover_tip()

	# 顶部极简细线状态栏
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


func _build_hover_tip() -> void:
	_hover_tip_panel = PanelContainer.new()
	_hover_tip_panel.name = "NodeHoverTooltip"
	_hover_tip_panel.visible = false
	_hover_tip_panel.z_index = 80
	_hover_tip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 极简无厚框浮层：仅轻透暗底 + 极细柔和阴影，不画粗重矩形边框
	var tip_style := StyleBoxFlat.new()
	tip_style.bg_color = Color(0.04, 0.055, 0.085, 0.84)
	tip_style.corner_radius_top_left = 6
	tip_style.corner_radius_top_right = 6
	tip_style.corner_radius_bottom_left = 6
	tip_style.corner_radius_bottom_right = 6
	tip_style.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	tip_style.shadow_size = 10
	tip_style.shadow_offset = Vector2(0.0, 4.0)
	tip_style.content_margin_left = 12
	tip_style.content_margin_right = 12
	tip_style.content_margin_top = 8
	tip_style.content_margin_bottom = 8
	_hover_tip_panel.add_theme_stylebox_override("panel", tip_style)
	add_child(_hover_tip_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_tip_panel.add_child(vbox)

	_hover_tip_accent = ColorRect.new()
	_hover_tip_accent.custom_minimum_size = Vector2(180.0, 2.0)
	_hover_tip_accent.color = Color(0.32, 0.94, 0.84, 0.88)
	_hover_tip_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_hover_tip_accent)

	_hover_tip_title = Label.new()
	_hover_tip_title.add_theme_font_size_override("font_size", 13)
	_hover_tip_title.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	_hover_tip_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_hover_tip_title)

	_hover_tip_meta = Label.new()
	_hover_tip_meta.add_theme_font_size_override("font_size", 11)
	_hover_tip_meta.add_theme_color_override("font_color", Color(0.56, 0.92, 0.86))
	_hover_tip_meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_hover_tip_meta)

	_hover_tip_desc = Label.new()
	_hover_tip_desc.add_theme_font_size_override("font_size", 11)
	_hover_tip_desc.add_theme_color_override("font_color", Color(0.76, 0.82, 0.90))
	_hover_tip_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_hover_tip_desc)


func _update_hover_tip(nid: int) -> void:
	if mesh_map == null or _hover_tip_panel == null:
		return
	var data: Dictionary = mesh_map.get_node_data(nid)
	if data.is_empty():
		_hover_tip_panel.visible = false
		return

	var ntype: int = int(data.get("node_type", GameEnums.NodeType.COMBAT))
	var subtitle: String = str(data.get("subtitle", ""))
	var is_start: bool = mesh_map.is_start_node(nid)
	var is_visited: bool = mesh_map.is_visited(nid)
	var is_current: bool = (nid == mesh_map.current_node_id)
	var is_available: bool = mesh_map.get_available_node_ids().has(nid)
	var is_corrupt: bool = mesh_map.will_node_trigger_corruption(nid)

	_hover_tip_title.text = "%s  ·  #%d" % [subtitle, nid]

	var meta_parts: Array[String] = [GameEnums.node_type_name(ntype)]
	var desc_text: String = ""
	var accent_col: Color = _node_type_accent_color(ntype)

	if is_current:
		meta_parts.append("当前所在舱室")
		desc_text = "请沿青色发光路径前往下一座未封锁舱室"
		accent_col = Color(1.0, 0.84, 0.32)
	elif is_visited:
		meta_parts.append("已封闭")
		desc_text = "气密门已永久焊死，无法再次进入"
		accent_col = Color(0.46, 0.50, 0.58)
	elif is_corrupt:
		meta_parts.append("⚠ 备份重启")
		desc_text = "高危：击杀非机骸目标将触发备份重启生成暴走机骸"
		accent_col = Color(1.0, 0.42, 0.62)
	elif is_start and mesh_map.current_node_id == -1:
		meta_parts.append("接入起点")
		desc_text = "点击立刻由此接入仿真生态温室气密舱网"
		accent_col = Color(0.32, 0.94, 0.84)
	elif ntype == GameEnums.NodeType.ELITE_WEAKEN:
		meta_parts.append("削弱精英设施")
		desc_text = "摧毁后永久削弱层主·芙洛拉并获取高阶战利品"
		accent_col = Color(0.88, 0.48, 0.98)
	elif ntype == GameEnums.NodeType.REST:
		desc_text = "可修复机体耐久或对指令牌执行编译升级"
	elif ntype == GameEnums.NodeType.SHOP:
		desc_text = "消耗算力购买指令牌、模块或重扫展位"
	elif ntype == GameEnums.NodeType.TREASURE:
		desc_text = "开启补给箱获取常驻模块或选择跳过"
	else:
		desc_text = "清除舱内失控机群并获取指令牌与算力"

	if is_available and not is_current and not is_visited and not (is_start and mesh_map.current_node_id == -1):
		meta_parts.append("可立即进入")
		if not is_corrupt:
			accent_col = Color(0.32, 0.94, 0.84)
	elif not is_available and not is_current and not is_visited:
		meta_parts.append("暂未连通")

	_hover_tip_accent.color = accent_col
	_hover_tip_meta.text = " · ".join(meta_parts)
	_hover_tip_meta.add_theme_color_override("font_color", accent_col.lightened(0.18))
	_hover_tip_desc.text = desc_text
	_hover_tip_desc.visible = desc_text != ""

	_hover_tip_panel.visible = true
	_hover_tip_panel.reset_size()
	_position_hover_tip(nid)


func _position_hover_tip(nid: int) -> void:
	if mesh_map == null or _hover_tip_panel == null or not _hover_tip_panel.visible:
		return
	var floor_p: Vector2 = _get_node_floor_pos(nid)
	var sc: float = _get_node_depth_scale(nid)
	var lift: float = float(_hover_lifts.get(nid, 0.0))
	var icon_sz: float = clampf(BASE_ICON_SIZE * sc, 48.0, 72.0)
	var tip_size: Vector2 = _hover_tip_panel.get_combined_minimum_size()

	var tx: float = floor_p.x - tip_size.x * 0.5
	var ty: float = floor_p.y - icon_sz - lift - tip_size.y - 24.0 * sc

	# 防止被顶部栏或左右边界裁切
	var min_x: float = 18.0
	var max_x: float = maxf(min_x, size.x - tip_size.x - 18.0)
	tx = clampf(tx, min_x, max_x)
	if ty < 88.0:
		ty = floor_p.y + 34.0 * sc
	var max_y: float = maxf(88.0, size.y - tip_size.y - 58.0)
	ty = clampf(ty, 88.0, max_y)

	_hover_tip_panel.position = Vector2(tx, ty)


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
	var y_top: float = rect.position.y + rect.size.y * 0.24
	var y_bottom: float = rect.position.y + rect.size.y * 0.87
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


func _apply_frameless_button_style(btn: Button) -> void:
	btn.flat = true
	for state_name: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		btn.add_theme_stylebox_override(state_name, StyleBoxEmpty.new())


func _rebuild_node_buttons() -> void:
	for child: Node in _nodes_layer.get_children():
		child.queue_free()
	_node_buttons.clear()
	_node_icon_rects.clear()
	_node_mark_overlays.clear()
	_node_title_labels.clear()
	_node_base_pos.clear()
	_node_z_order.clear()
	_hover_lifts.clear()
	_hover_scales.clear()

	if mesh_map == null:
		return

	# 按深度 v 从远到近（画家算法）排列直立节点，近处自然覆盖远处
	var sorted_ids: Array[int] = mesh_map.get_all_node_ids()
	sorted_ids.sort_custom(func(a: int, b: int) -> bool:
		var pa: Vector2 = mesh_map.get_node_data(a).get("pos", Vector2.ZERO)
		var pb: Vector2 = mesh_map.get_node_data(b).get("pos", Vector2.ZERO)
		return pa.y < pb.y
	)

	var order_idx: int = 1
	for nid: int in sorted_ids:
		var data: Dictionary = mesh_map.get_node_data(nid)
		var ntype: int = int(data.get("node_type", GameEnums.NodeType.COMBAT))

		# 彻底无框透明点击热区（无任何方框/边框/底板）
		var btn := Button.new()
		btn.name = "MapNode_%d" % nid
		btn.z_index = order_idx
		btn.focus_mode = Control.FOCUS_NONE
		btn.clip_contents = false
		_apply_frameless_button_style(btn)

		var captured_id: int = nid
		btn.pressed.connect(func() -> void: node_selected.emit(captured_id))
		btn.mouse_entered.connect(func() -> void: set_hovered_node(captured_id))
		btn.mouse_exited.connect(func() -> void:
			if _hovered_node_id == captured_id:
				set_hovered_node(-1)
		)

		# 独立直立朝向玩家的真实节点图标（直接立在 45° 发光底座正上方）
		var icon_rect := TextureRect.new()
		icon_rect.name = "NodeIcon"
		icon_rect.texture = AssetRegistry.get_map_node_icon(ntype)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(icon_rect)

		# 极简无框状态印记层（当前节点头顶小菱形 / 已封闭节点极简 × / 高危极简角标）
		var mark_overlay := Control.new()
		mark_overlay.name = "NodeMarkOverlay"
		mark_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mark_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark_overlay.draw.connect(_draw_node_mark_overlay.bind(mark_overlay, captured_id))
		btn.add_child(mark_overlay)

		# 底座下方极轻量单行舱名（完全无底框，仅微弱暗阴影防叠字）
		var title_lbl := Label.new()
		title_lbl.name = "NodeTitle"
		title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		title_lbl.add_theme_font_size_override("font_size", 11)
		title_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.92))
		title_lbl.add_theme_constant_override("shadow_offset_x", 0)
		title_lbl.add_theme_constant_override("shadow_offset_y", 1)
		title_lbl.add_theme_constant_override("shadow_outline_size", 3)
		title_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.85))
		title_lbl.add_theme_constant_override("outline_size", 2)
		title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(title_lbl)

		_nodes_layer.add_child(btn)
		_node_buttons[nid] = btn
		_node_icon_rects[nid] = icon_rect
		_node_mark_overlays[nid] = mark_overlay
		_node_title_labels[nid] = title_lbl
		_node_z_order[nid] = order_idx
		_hover_lifts[nid] = 0.0
		_hover_scales[nid] = 1.0
		order_idx += 1


func _draw_node_mark_overlay(overlay: Control, nid: int) -> void:
	if mesh_map == null or not _node_icon_rects.has(nid):
		return
	var icon_rect: TextureRect = _node_icon_rects[nid]
	if icon_rect == null or not is_instance_valid(icon_rect):
		return

	var sc: float = _get_node_depth_scale(nid)
	var icon_center: Vector2 = icon_rect.position + icon_rect.size * 0.5
	var is_current: bool = (nid == mesh_map.current_node_id)
	var is_visited: bool = mesh_map.is_visited(nid)
	var is_corrupt: bool = mesh_map.will_node_trigger_corruption(nid)

	if is_current:
		# 头顶极简金色小菱形指示标（轻微呼吸上下浮动）
		var bob: float = sin(_anim_time * 3.8) * 3.0
		var apex := Vector2(icon_center.x, icon_rect.position.y - 12.0 * sc + bob)
		var rx: float = 5.5 * sc
		var ry: float = 7.5 * sc
		var pts := PackedVector2Array([
			Vector2(apex.x, apex.y - ry),
			Vector2(apex.x + rx, apex.y),
			Vector2(apex.x, apex.y + ry),
			Vector2(apex.x - rx, apex.y),
		])
		overlay.draw_colored_polygon(pts, Color(1.0, 0.88, 0.36, 0.96))
		overlay.draw_polyline(
			PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]),
			Color(1.0, 0.98, 0.80, 0.90),
			1.2,
			true
		)
	elif is_visited:
		# 已封闭节点：极简无框 × 封锁印记（纤细交叉线 + 微弱暗底描边）
		var r: float = 12.5 * sc
		var p_tl := icon_center + Vector2(-r, -r)
		var p_tr := icon_center + Vector2(r, -r)
		var p_bl := icon_center + Vector2(-r, r)
		var p_br := icon_center + Vector2(r, r)
		overlay.draw_line(p_tl, p_br, Color(0.02, 0.03, 0.05, 0.72), 4.2, true)
		overlay.draw_line(p_tr, p_bl, Color(0.02, 0.03, 0.05, 0.72), 4.2, true)
		overlay.draw_line(p_tl, p_br, Color(0.74, 0.42, 0.46, 0.88), 2.0, true)
		overlay.draw_line(p_tr, p_bl, Color(0.74, 0.42, 0.46, 0.88), 2.0, true)
	elif is_corrupt:
		# 备份重启高危节点：图标右上角极简无框玫红警示菱形点
		var warn_pos := Vector2(icon_rect.position.x + icon_rect.size.x - 4.0, icon_rect.position.y + 4.0)
		var pulse: float = 0.72 + 0.28 * sin(_anim_time * 4.5)
		var wr: float = 5.0 * sc
		var wpts := PackedVector2Array([
			Vector2(warn_pos.x, warn_pos.y - wr),
			Vector2(warn_pos.x + wr, warn_pos.y),
			Vector2(warn_pos.x, warn_pos.y + wr),
			Vector2(warn_pos.x - wr, warn_pos.y),
		])
		overlay.draw_colored_polygon(wpts, Color(1.0, 0.36, 0.58, pulse))


func _on_resized() -> void:
	_layout_node_buttons()
	if _hovered_node_id != -1:
		_position_hover_tip(_hovered_node_id)
	queue_redraw()


func _apply_node_transform(nid: int, lift: float, hover_scale: float) -> void:
	if not _node_buttons.has(nid) or not _node_base_pos.has(nid):
		return
	var btn: Button = _node_buttons[nid]
	if btn == null or not is_instance_valid(btn):
		return
	var base_p: Vector2 = _node_base_pos[nid]
	btn.position = Vector2(base_p.x, base_p.y - lift)

	var icon_rect: TextureRect = _node_icon_rects.get(nid, null)
	if icon_rect != null and is_instance_valid(icon_rect):
		icon_rect.pivot_offset = Vector2(icon_rect.size.x * 0.5, icon_rect.size.y * 0.85)
		icon_rect.scale = Vector2(hover_scale, hover_scale)


func _layout_node_buttons() -> void:
	if mesh_map == null:
		return
	for nid: int in _node_buttons.keys():
		var btn: Button = _node_buttons[nid]
		var icon_rect: TextureRect = _node_icon_rects.get(nid, null)
		var title_lbl: Label = _node_title_labels.get(nid, null)

		var floor_p: Vector2 = _get_node_floor_pos(nid)
		var sc: float = _get_node_depth_scale(nid)
		var hit_size: Vector2 = BASE_HITBOX_SIZE * clampf(sc, 0.82, 1.08)
		var icon_sz: float = clampf(BASE_ICON_SIZE * sc, 48.0, 72.0)

		# 节点热区底部对齐平铺椭圆底座中心略下方，图标直接独立立在底座正上方
		var base_top_left := Vector2(floor_p.x - hit_size.x * 0.5, floor_p.y - icon_sz - 6.0 * sc)
		_node_base_pos[nid] = base_top_left

		btn.size = Vector2(hit_size.x, icon_sz + 32.0 * sc)
		btn.custom_minimum_size = btn.size

		if icon_rect != null:
			icon_rect.position = Vector2((btn.size.x - icon_sz) * 0.5, 2.0)
			icon_rect.size = Vector2(icon_sz, icon_sz)

		if title_lbl != null:
			var lbl_w: float = maxf(btn.size.x + 28.0, 118.0)
			title_lbl.position = Vector2((btn.size.x - lbl_w) * 0.5, icon_sz + 14.0 * sc)
			title_lbl.size = Vector2(lbl_w, 18.0)

		var cur_lift: float = float(_hover_lifts.get(nid, 0.0))
		var cur_scale: float = float(_hover_scales.get(nid, 1.0))
		_apply_node_transform(nid, cur_lift, cur_scale)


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

	# 刷新 12 座无框立起节点视觉状态
	var available_ids: Array[int] = mesh_map.get_available_node_ids()
	for nid: int in _node_buttons.keys():
		var btn: Button = _node_buttons[nid]
		var title_lbl: Label = _node_title_labels[nid]
		var icon_rect: TextureRect = _node_icon_rects[nid]
		var mark_ctrl: Control = _node_mark_overlays[nid]

		var data: Dictionary = mesh_map.get_node_data(nid)
		var ntype: int = int(data["node_type"])
		var subtitle: String = str(data.get("subtitle", ""))
		var is_visited: bool = mesh_map.is_visited(nid)
		var is_current: bool = (nid == mesh_map.current_node_id)
		var is_available: bool = available_ids.has(nid)
		var is_corrupted_warn: bool = mesh_map.will_node_trigger_corruption(nid)

		btn.disabled = not is_available
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if is_available else Control.CURSOR_ARROW
		btn.tooltip_text = ""

		if is_corrupted_warn and not is_visited:
			title_lbl.text = "⚠ " + subtitle
		else:
			title_lbl.text = subtitle

		if is_current:
			title_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.58, 0.98))
			icon_rect.modulate = Color(1.12, 1.06, 0.92, 1.0)
		elif is_visited:
			title_lbl.add_theme_color_override("font_color", Color(0.46, 0.50, 0.58, 0.56))
			icon_rect.modulate = Color(0.38, 0.42, 0.48, 0.42)
		elif is_available:
			var lbl_col: Color = Color(1.0, 0.68, 0.78, 0.98) if is_corrupted_warn else Color(0.86, 0.98, 0.96, 0.98)
			title_lbl.add_theme_color_override("font_color", lbl_col)
			icon_rect.modulate = Color(1.06, 1.08, 1.10, 1.0)
		else:
			var muted_col: Color = Color(0.92, 0.56, 0.68, 0.80) if is_corrupted_warn else Color(0.72, 0.78, 0.86, 0.78)
			title_lbl.add_theme_color_override("font_color", muted_col)
			icon_rect.modulate = Color(0.80, 0.84, 0.90, 0.80)

		if mark_ctrl != null and is_instance_valid(mark_ctrl):
			mark_ctrl.queue_redraw()

	if _hovered_node_id != -1:
		_update_hover_tip(_hovered_node_id)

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

	# 顶部极轻斜线装饰点缀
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
		Color(0.082, 0.102, 0.144, 0.52)
	)
	# 底部轻微厚度阴影边缘增强 45° 悬浮平台立体感
	draw_colored_polygon(
		PackedVector2Array([c_bl, c_br, c_br + Vector2(0.0, 7.0), c_bl + Vector2(0.0, 7.0)]),
		Color(0.025, 0.035, 0.055, 0.70)
	)
	draw_polyline(
		PackedVector2Array([c_tl, c_tr, c_br, c_bl, c_tl]),
		Color(0.50, 0.64, 0.80, 0.24),
		1.2,
		true
	)
	for corner: Vector2 in [c_tl, c_tr, c_br, c_bl]:
		_draw_diamond(corner, 4.5, 2.4, Color(0.58, 0.78, 0.94, 0.48))

	var available_ids: Array[int] = mesh_map.get_available_node_ids()

	# 2. 绘制平铺在 45° 平面上的全部网状连线
	for edge: Vector2i in mesh_map.get_edges():
		var p1: Vector2 = _get_node_floor_pos(edge.x)
		var p2: Vector2 = _get_node_floor_pos(edge.y)
		var sc: float = (_get_node_depth_scale(edge.x) + _get_node_depth_scale(edge.y)) * 0.5
		var is_dead: bool = mesh_map.is_visited(edge.x) or mesh_map.is_visited(edge.y)
		var line_col: Color = Color(0.24, 0.28, 0.36, 0.28) if is_dead else Color(0.46, 0.56, 0.70, 0.48)
		var line_w: float = (1.5 if is_dead else 2.2) * sc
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

	# 5. 在 45° 平面上绘制每个节点的平铺椭圆光环底座 + 轻微地面投影（直接承托上方独立无框图标）
	var pulse_wave: float = 0.5 + 0.5 * sin(_anim_time * 3.2)
	for nid: int in mesh_map.get_all_node_ids():
		var floor_p: Vector2 = _get_node_floor_pos(nid)
		var sc: float = _get_node_depth_scale(nid)
		var is_visited: bool = mesh_map.is_visited(nid)
		var is_current: bool = (nid == mesh_map.current_node_id)
		var is_available: bool = available_ids.has(nid)
		var is_hovered: bool = (nid == _hovered_node_id)
		var is_corrupt: bool = mesh_map.will_node_trigger_corruption(nid)
		var ntype: int = int(mesh_map.get_node_data(nid).get("node_type", GameEnums.NodeType.COMBAT))

		var hover_mul: float = 1.16 if is_hovered else 1.0
		var rx: float = 34.0 * sc * hover_mul
		var ry: float = 14.5 * sc * hover_mul

		# 柔和地面接触投影（让独立无框图标自然稳立于 45° 网格底座之上）
		_draw_ellipse_filled(floor_p + Vector2(0.0, 3.5 * sc), rx * 0.92, ry * 0.88, Color(0.01, 0.015, 0.028, 0.56))

		var pad_fill := Color(0.11, 0.15, 0.21, 0.72)
		var pad_ring := _node_type_accent_color(ntype)
		if is_current:
			pad_fill = Color(0.34, 0.25, 0.08, 0.84)
			pad_ring = Color(1.0, 0.84, 0.30, 1.0)
		elif is_visited:
			pad_fill = Color(0.08, 0.09, 0.12, 0.54)
			pad_ring = Color(0.32, 0.36, 0.44, 0.38)
		elif is_available:
			pad_fill = Color(0.09, 0.24, 0.24, 0.82) if not is_corrupt else Color(0.28, 0.10, 0.18, 0.82)
			pad_ring = Color(0.30, 0.96, 0.84, 1.0) if not is_corrupt else Color(1.0, 0.42, 0.64, 1.0)
		elif is_corrupt:
			pad_ring = Color(0.92, 0.36, 0.56, 0.76)
		else:
			pad_ring = Color(pad_ring.r, pad_ring.g, pad_ring.b, 0.46)

		# 内层底座柔光盘 + 轮廓环
		_draw_ellipse_filled(floor_p, rx, ry, pad_fill)
		_draw_ellipse_outline(floor_p, rx, ry, pad_ring, 2.2 if (is_current or is_available or is_hovered) else 1.2)

		# 可行节点 / 当前节点 / 悬停节点的呼吸脉动外光环
		if is_available or is_current or is_hovered:
			var ring_expand: float = lerpf(1.18, 1.34, pulse_wave) if (is_available or is_current) else 1.26
			var ring_alpha: float = lerpf(0.20, 0.52, pulse_wave) if (is_available or is_current) else 0.46
			_draw_ellipse_outline(
				floor_p,
				rx * ring_expand,
				ry * ring_expand,
				Color(pad_ring.r, pad_ring.g, pad_ring.b, ring_alpha),
				1.5
			)
			# 底座正中柔和承托微光（无生硬支架棍，纯光感托举立起图标）
			_draw_ellipse_filled(
				floor_p,
				rx * 0.52,
				ry * 0.50,
				Color(pad_ring.r, pad_ring.g, pad_ring.b, 0.24)
			)
		elif not is_visited:
			_draw_ellipse_filled(
				floor_p,
				rx * 0.38,
				ry * 0.36,
				Color(pad_ring.r, pad_ring.g, pad_ring.b, 0.16)
			)
