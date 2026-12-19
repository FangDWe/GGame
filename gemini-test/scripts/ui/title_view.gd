class_name TitleView
extends Control

signal new_run_requested(slot_idx: int)
signal load_run_requested(slot_idx: int, save_data: Dictionary)
signal exit_requested()

const STATE_IDLE: String = "IDLE"
const STATE_DECOUPLING: String = "DECOUPLING"
const STATE_FLYING_OUT: String = "FLYING_OUT"
const STATE_SHOWCASE: String = "SHOWCASE"
const STATE_RECALLING: String = "RECALLING"

const COLOR_INK: Color = Color("#241D18")
const COLOR_CREAM: Color = Color("#EAE3CF")
const COLOR_CREAM_MID: Color = Color("#CFC5AD")
const COLOR_CREAM_DARK: Color = Color("#9E947E")
const COLOR_BRASS: Color = Color("#C48E54")
const COLOR_BRASS_LIGHT: Color = Color("#E5CB9A")
const COLOR_CYAN: Color = Color("#72FFE6")
const COLOR_CYAN_MID: Color = Color("#3CC8C8")
const COLOR_ALERT: Color = Color("#D9534F")
const COLOR_BG_DEEP: Color = Color("#0D1117")
const COLOR_TERMINAL_BG: Color = Color("#141B22")

var _ship_canvas: _ShipCanvas = null
var _title_layer: Control = null
var _showcase_layer: Control = null
var _telemetry_panel: PanelContainer = null
var _telemetry_label: Label = null

var _continue_section: VBoxContainer = null
var _continue_btn: _DiamondContinueButton = null
var _archive_summary_label: Label = null

var _pod_grid: GridContainer = null
var _action_bar: PanelContainer = null
var _selected_pod_tag: Label = null
var _selected_pod_desc: Label = null
var _btn_clear_pod: Button = null
var _btn_load_pod: Button = null

var _slots_cache: Array[Dictionary] = []
var _selected_slot_idx: int = -1
var _latest_slot_idx: int = -1
var _ui_built: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	refresh_saves()


func _build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	# 1. 全屏 3D 矩阵投影飞船与离心舱分离画布
	_ship_canvas = _ShipCanvas.new()
	_ship_canvas.name = "ShipCanvas"
	_ship_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ship_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ship_canvas.state_changed.connect(_on_ship_state_changed)
	add_child(_ship_canvas)

	# 2. 顶部遥测过场横幅（解除磁力锁 / 召回对接）
	_telemetry_panel = PanelContainer.new()
	_telemetry_panel.name = "TelemetryBanner"
	_telemetry_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_telemetry_panel.visible = false
	_telemetry_panel.anchor_left = 0.5
	_telemetry_panel.anchor_right = 0.5
	_telemetry_panel.anchor_top = 0.0
	_telemetry_panel.anchor_bottom = 0.0
	_telemetry_panel.offset_left = -250.0
	_telemetry_panel.offset_right = 250.0
	_telemetry_panel.offset_top = 26.0
	_telemetry_panel.offset_bottom = 62.0
	var banner_style: StyleBoxFlat = StyleBoxFlat.new()
	banner_style.bg_color = Color(0.078, 0.106, 0.133, 0.90)
	banner_style.border_color = Color(0.447, 1.0, 0.902, 0.55)
	banner_style.set_border_width_all(1)
	banner_style.set_corner_radius_all(18)
	banner_style.content_margin_left = 20.0
	banner_style.content_margin_right = 20.0
	banner_style.content_margin_top = 6.0
	banner_style.content_margin_bottom = 6.0
	_telemetry_panel.add_theme_stylebox_override("panel", banner_style)
	add_child(_telemetry_panel)

	_telemetry_label = Label.new()
	_telemetry_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_telemetry_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_telemetry_label.add_theme_font_size_override("font_size", 13)
	_telemetry_label.add_theme_color_override("font_color", COLOR_CYAN)
	_telemetry_panel.add_child(_telemetry_label)

	# 3. 初始极简主标题与引导线菜单层 (IDLE 状态，参照 ui_clean_ref.png)
	_build_title_layer()

	# 4. 离心舱分离后的 6 存档终端画廊层 (SHOWCASE 状态)
	_build_showcase_layer()


func _build_title_layer() -> void:
	_title_layer = Control.new()
	_title_layer.name = "TitleLayer"
	_title_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title_layer)

	var left_anchor: VBoxContainer = VBoxContainer.new()
	left_anchor.name = "LeftMenuColumn"
	left_anchor.anchor_left = 0.0
	left_anchor.anchor_right = 0.0
	left_anchor.anchor_top = 0.5
	left_anchor.anchor_bottom = 0.5
	left_anchor.offset_left = 74.0
	left_anchor.offset_right = 510.0
	left_anchor.offset_top = -255.0
	left_anchor.offset_bottom = 265.0
	left_anchor.alignment = BoxContainer.ALIGNMENT_CENTER
	left_anchor.add_theme_constant_override("separation", 0)
	left_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_layer.add_child(left_anchor)

	# 极简眉标
	var eyebrow: Label = Label.new()
	eyebrow.text = "◆   GENERATION ARK  //  CENTRIFUGE RING"
	eyebrow.add_theme_font_size_override("font_size", 11)
	eyebrow.add_theme_color_override("font_color", Color(0.898, 0.796, 0.604, 0.88))
	left_anchor.add_child(eyebrow)

	var sp1: Control = Control.new()
	sp1.custom_minimum_size = Vector2(0, 12)
	left_anchor.add_child(sp1)

	# 主标题：方舟逆序
	var title_lbl: Label = Label.new()
	title_lbl.text = "方 舟 逆 序"
	title_lbl.add_theme_font_size_override("font_size", 52)
	title_lbl.add_theme_color_override("font_color", Color("#F5EFE0"))
	title_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	title_lbl.add_theme_constant_override("shadow_offset_x", 0)
	title_lbl.add_theme_constant_override("shadow_offset_y", 4)
	left_anchor.add_child(title_lbl)

	# 细横线 + 英文副标
	var sub_row: HBoxContainer = HBoxContainer.new()
	sub_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	sub_row.add_theme_constant_override("separation", 12)
	left_anchor.add_child(sub_row)

	var accent_line: ColorRect = ColorRect.new()
	accent_line.custom_minimum_size = Vector2(36, 2)
	accent_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	accent_line.color = COLOR_BRASS
	sub_row.add_child(accent_line)

	var sub_en: Label = Label.new()
	sub_en.text = "A R K   R E G R E S S I O N"
	sub_en.add_theme_font_size_override("font_size", 13)
	sub_en.add_theme_color_override("font_color", COLOR_CYAN)
	sub_row.add_child(sub_en)

	var sp2: Control = Control.new()
	sp2.custom_minimum_size = Vector2(0, 16)
	left_anchor.add_child(sp2)

	var desc_lbl: Label = Label.new()
	desc_lbl.text = "世代方舟的离心休眠环仍在深空维持自转。\n解除磁力锁，接入你封存的航行记忆。"
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override("font_size", 13)
	desc_lbl.add_theme_color_override("font_color", Color(0.812, 0.773, 0.678, 0.78))
	left_anchor.add_child(desc_lbl)

	var sp3: Control = Control.new()
	sp3.custom_minimum_size = Vector2(0, 34)
	left_anchor.add_child(sp3)

	# 极简菱形引导线菜单列表（参照 ui_clean_ref.png）
	var menu_list: VBoxContainer = VBoxContainer.new()
	menu_list.name = "MinimalMenuList"
	menu_list.add_theme_constant_override("separation", 6)
	left_anchor.add_child(menu_list)

	var btn_new: _MinimalMenuItem = _MinimalMenuItem.new("NEW RUN", "开始新航程", false)
	btn_new.pressed.connect(_on_new_run_pressed)
	menu_list.add_child(btn_new)

	var btn_load: _MinimalMenuItem = _MinimalMenuItem.new("LOAD PODS", "读取存档", true)
	btn_load.pressed.connect(_on_load_pods_pressed)
	menu_list.add_child(btn_load)

	var btn_exit: _MinimalMenuItem = _MinimalMenuItem.new("EXIT", "退出系统", false)
	btn_exit.pressed.connect(_on_exit_pressed)
	menu_list.add_child(btn_exit)

	var sp4: Control = Control.new()
	sp4.custom_minimum_size = Vector2(0, 28)
	left_anchor.add_child(sp4)

	# 条件显示的菱形 CONTINUE 继续航程按钮 + 细档案摘要线（参照 ui_clean_ref.png）
	_continue_section = VBoxContainer.new()
	_continue_section.name = "ContinueSection"
	_continue_section.add_theme_constant_override("separation", 10)
	_continue_section.visible = false
	left_anchor.add_child(_continue_section)

	_continue_btn = _DiamondContinueButton.new()
	_continue_btn.custom_minimum_size = Vector2(310, 68)
	_continue_btn.pressed.connect(_on_continue_pressed)
	_continue_section.add_child(_continue_btn)

	var hairline: ColorRect = ColorRect.new()
	hairline.custom_minimum_size = Vector2(330, 1)
	hairline.color = Color(0.898, 0.796, 0.604, 0.30)
	_continue_section.add_child(hairline)

	_archive_summary_label = Label.new()
	_archive_summary_label.text = "ARCHIVE // POD-01 · 第 1 层 仿真生态温室"
	_archive_summary_label.add_theme_font_size_override("font_size", 11)
	_archive_summary_label.add_theme_color_override("font_color", Color(0.812, 0.773, 0.678, 0.78))
	_continue_section.add_child(_archive_summary_label)


func _build_showcase_layer() -> void:
	_showcase_layer = Control.new()
	_showcase_layer.name = "SaveShowcaseLayer"
	_showcase_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_showcase_layer.visible = false
	_showcase_layer.modulate.a = 0.0
	_showcase_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_showcase_layer)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 44)
	margin.add_theme_constant_override("margin_right", 44)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 26)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_showcase_layer.add_child(margin)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 18)
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(root_vbox)

	# 顶部栏：召回按钮 + 标题
	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 18)
	top_bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	root_vbox.add_child(top_bar)

	var btn_recall: Button = Button.new()
	btn_recall.name = "RecallButton"
	btn_recall.text = "← 召回离心舱 / 返回主舰"
	btn_recall.custom_minimum_size = Vector2(210, 38)
	btn_recall.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_minimal_button(btn_recall, COLOR_CREAM, Color(0.078, 0.106, 0.133, 0.88), COLOR_BRASS_LIGHT)
	btn_recall.pressed.connect(start_recall_sequence)
	top_bar.add_child(btn_recall)

	var header_box: VBoxContainer = VBoxContainer.new()
	header_box.add_theme_constant_override("separation", 2)
	top_bar.add_child(header_box)

	var h_en: Label = Label.new()
	h_en.text = "◆  CENTRIFUGE MEMORY CORES // ONLINE"
	h_en.add_theme_font_size_override("font_size", 11)
	h_en.add_theme_color_override("font_color", COLOR_CYAN)
	header_box.add_child(h_en)

	var h_cn: Label = Label.new()
	h_cn.text = "选择一座已脱离的离心舱以接入航行记忆，或选择空白舱体写入新航程"
	h_cn.add_theme_font_size_override("font_size", 13)
	h_cn.add_theme_color_override("font_color", COLOR_CREAM)
	header_box.add_child(h_cn)

	# 中央 3x2 离心舱终端卡片网格
	var grid_center: CenterContainer = CenterContainer.new()
	grid_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(grid_center)

	_pod_grid = GridContainer.new()
	_pod_grid.name = "PodGrid"
	_pod_grid.columns = 3
	_pod_grid.add_theme_constant_override("h_separation", 20)
	_pod_grid.add_theme_constant_override("v_separation", 18)
	grid_center.add_child(_pod_grid)

	# 底部选中操作确认栏
	var bar_center: CenterContainer = CenterContainer.new()
	bar_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(bar_center)

	_action_bar = PanelContainer.new()
	_action_bar.name = "ActionBar"
	_action_bar.custom_minimum_size = Vector2(720, 56)
	_action_bar.visible = false
	var bar_style: StyleBoxFlat = StyleBoxFlat.new()
	bar_style.bg_color = Color(0.078, 0.106, 0.133, 0.92)
	bar_style.border_color = Color(0.447, 1.0, 0.902, 0.45)
	bar_style.set_border_width_all(1)
	bar_style.set_corner_radius_all(8)
	bar_style.content_margin_left = 18.0
	bar_style.content_margin_right = 18.0
	bar_style.content_margin_top = 10.0
	bar_style.content_margin_bottom = 10.0
	_action_bar.add_theme_stylebox_override("panel", bar_style)
	bar_center.add_child(_action_bar)

	var bar_hbox: HBoxContainer = HBoxContainer.new()
	bar_hbox.add_theme_constant_override("separation", 14)
	bar_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_action_bar.add_child(bar_hbox)

	var tag_panel: PanelContainer = PanelContainer.new()
	var tag_style: StyleBoxFlat = StyleBoxFlat.new()
	tag_style.bg_color = COLOR_BRASS
	tag_style.set_corner_radius_all(4)
	tag_style.content_margin_left = 8.0
	tag_style.content_margin_right = 8.0
	tag_style.content_margin_top = 3.0
	tag_style.content_margin_bottom = 3.0
	tag_panel.add_theme_stylebox_override("panel", tag_style)
	bar_hbox.add_child(tag_panel)

	_selected_pod_tag = Label.new()
	_selected_pod_tag.text = "POD-01"
	_selected_pod_tag.add_theme_font_size_override("font_size", 12)
	_selected_pod_tag.add_theme_color_override("font_color", COLOR_INK)
	tag_panel.add_child(_selected_pod_tag)

	_selected_pod_desc = Label.new()
	_selected_pod_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_selected_pod_desc.add_theme_font_size_override("font_size", 13)
	_selected_pod_desc.add_theme_color_override("font_color", COLOR_CREAM)
	bar_hbox.add_child(_selected_pod_desc)

	_btn_clear_pod = Button.new()
	_btn_clear_pod.name = "ClearPodButton"
	_btn_clear_pod.text = "【清除舱体数据】"
	_btn_clear_pod.custom_minimum_size = Vector2(142, 34)
	_btn_clear_pod.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_minimal_button(_btn_clear_pod, Color("#F4A6A4"), Color(0.24, 0.08, 0.08, 0.85), Color(0.85, 0.33, 0.31, 0.75))
	_btn_clear_pod.pressed.connect(_on_clear_pod_pressed)
	bar_hbox.add_child(_btn_clear_pod)

	_btn_load_pod = Button.new()
	_btn_load_pod.name = "LoadPodButton"
	_btn_load_pod.text = "【接入该离心舱记忆】"
	_btn_load_pod.custom_minimum_size = Vector2(176, 34)
	_btn_load_pod.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_minimal_button(_btn_load_pod, COLOR_INK, COLOR_CYAN, COLOR_CYAN)
	_btn_load_pod.pressed.connect(_on_confirm_pod_pressed)
	bar_hbox.add_child(_btn_load_pod)


func _style_minimal_button(btn: Button, text_col: Color, bg_col: Color, border_col: Color) -> void:
	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.bg_color = bg_col
	normal.border_color = border_col
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(5)
	normal.content_margin_left = 12.0
	normal.content_margin_right = 12.0
	normal.content_margin_top = 6.0
	normal.content_margin_bottom = 6.0

	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = bg_col.lightened(0.14)
	hover.border_color = COLOR_CYAN

	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = bg_col.darkened(0.12)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_font_size_override("font_size", 13)


func refresh_saves() -> void:
	_slots_cache = SaveManager.load_all_slots()
	_latest_slot_idx = SaveManager.get_latest_occupied_slot()
	if not _ui_built:
		return

	# 更新主菜单 CONTINUE 区域
	if _latest_slot_idx >= 0 and _latest_slot_idx < _slots_cache.size():
		var latest: Dictionary = _slots_cache[_latest_slot_idx]
		_continue_section.visible = true
		var ts_txt: String = str(latest.get("timestamp_text", ""))
		var ts_part: String = "  |  " + ts_txt if ts_txt != "" else ""
		_archive_summary_label.text = "ARCHIVE // %s · %s  |  HP %d/%d%s" % [
			str(latest.get("pod_id", "POD-01")),
			str(latest.get("zone", "第 1 层 · 仿真生态温室")),
			int(latest.get("hp", 60)),
			int(latest.get("max_hp", 60)),
			ts_part,
		]
	else:
		_continue_section.visible = false

	# 更新飞船画布上各舱体是否有存档的状态（控制视窗青光/琥珀光）
	if _ship_canvas != null:
		var occupied_flags: Array[bool] = []
		for i: int in range(_slots_cache.size()):
			occupied_flags.append(not bool(_slots_cache[i].get("empty", true)))
		_ship_canvas.set_pod_occupied_flags(occupied_flags)

	_rebuild_pod_cards()
	_update_action_bar()


func get_anim_state() -> String:
	if _ship_canvas == null:
		return STATE_IDLE
	return _ship_canvas.anim_state


func start_decouple_sequence() -> void:
	if not _ui_built:
		_build_ui()
	if _ship_canvas == null:
		return
	refresh_saves()
	_ship_canvas.start_decouple_sequence()


func start_recall_sequence() -> void:
	if not _ui_built:
		_build_ui()
	if _ship_canvas == null:
		return
	_selected_slot_idx = -1
	_update_action_bar()
	_ship_canvas.start_recall_sequence()


func _on_ship_state_changed(new_state: String) -> void:
	if not _ui_built:
		return
	match new_state:
		STATE_DECOUPLING:
			_fade_control(_title_layer, false, 0.32)
			_telemetry_label.text = "正在解除离心舱磁力锁...  //  DECOUPLING PODS"
			_telemetry_panel.visible = true
		STATE_FLYING_OUT:
			_telemetry_label.text = "离心舱脱离轨道，正在展开记忆终端...  //  DEPLOYING CORES"
			_telemetry_panel.visible = true
		STATE_SHOWCASE:
			_telemetry_panel.visible = false
			_title_layer.visible = false
			refresh_saves()
			_fade_control(_showcase_layer, true, 0.28)
		STATE_RECALLING:
			_fade_control(_showcase_layer, false, 0.22)
			_telemetry_label.text = "正在召回离心舱并重新对接...  //  RE-DOCKING PODS"
			_telemetry_panel.visible = true
		STATE_IDLE:
			_telemetry_panel.visible = false
			_showcase_layer.visible = false
			refresh_saves()
			_fade_control(_title_layer, true, 0.30)


func _fade_control(ctrl: Control, show_ctrl: bool, duration: float) -> void:
	if ctrl == null:
		return
	if not is_inside_tree():
		ctrl.visible = show_ctrl
		ctrl.modulate.a = 1.0 if show_ctrl else 0.0
		return
	if show_ctrl:
		ctrl.visible = true
	var tw: Tween = create_tween()
	tw.tween_property(ctrl, "modulate:a", 1.0 if show_ctrl else 0.0, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if not show_ctrl:
		tw.tween_callback(func() -> void: ctrl.visible = false)


func _rebuild_pod_cards() -> void:
	if _pod_grid == null:
		return
	for child: Node in _pod_grid.get_children():
		child.queue_free()

	for i: int in range(_slots_cache.size()):
		var slot: Dictionary = _slots_cache[i]
		var card: PanelContainer = _create_pod_card(slot, i == _selected_slot_idx)
		_pod_grid.add_child(card)


func _create_pod_card(slot: Dictionary, is_selected: bool) -> PanelContainer:
	var idx: int = int(slot.get("slot_idx", 0))
	var is_empty: bool = bool(slot.get("empty", true))

	var card: PanelContainer = PanelContainer.new()
	card.name = "PodCard_%d" % idx
	card.custom_minimum_size = Vector2(318, 178)
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var card_style: StyleBoxFlat = StyleBoxFlat.new()
	if is_empty:
		card_style.bg_color = Color(0.11, 0.14, 0.18, 0.86)
		card_style.border_color = COLOR_CYAN if is_selected else Color(0.62, 0.58, 0.49, 0.40)
	else:
		card_style.bg_color = Color(0.10, 0.14, 0.19, 0.92)
		card_style.border_color = COLOR_CYAN if is_selected else Color(0.898, 0.796, 0.604, 0.62)
	card_style.set_border_width_all(2 if is_selected else 1)
	card_style.set_corner_radius_all(8)
	card_style.content_margin_left = 14.0
	card_style.content_margin_right = 14.0
	card_style.content_margin_top = 12.0
	card_style.content_margin_bottom = 12.0
	card.add_theme_stylebox_override("panel", card_style)

	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				_select_pod(idx)
	)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(vbox)

	# 顶部编号 + 状态指示灯
	var head: HBoxContainer = HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(head)

	var pod_lbl: Label = Label.new()
	pod_lbl.text = "◆  %s" % str(slot.get("pod_id", "POD-01"))
	pod_lbl.add_theme_font_size_override("font_size", 13)
	pod_lbl.add_theme_color_override("font_color", COLOR_BRASS_LIGHT if not is_empty else COLOR_CREAM_DARK)
	head.add_child(pod_lbl)

	var tag_lbl: Label = Label.new()
	tag_lbl.text = "  //  ARCHIVE %02d" % (idx + 1) if not is_empty else "  //  STANDBY"
	tag_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tag_lbl.add_theme_font_size_override("font_size", 11)
	tag_lbl.add_theme_color_override("font_color", Color(0.75, 0.72, 0.65, 0.65))
	head.add_child(tag_lbl)

	var led: ColorRect = ColorRect.new()
	led.custom_minimum_size = Vector2(8, 8)
	led.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	led.color = COLOR_CYAN if not is_empty else Color(0.45, 0.43, 0.39, 0.7)
	led.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(led)

	# 内嵌暗色终端屏幕
	var screen: PanelContainer = PanelContainer.new()
	screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var scr_style: StyleBoxFlat = StyleBoxFlat.new()
	scr_style.bg_color = Color(0.055, 0.078, 0.105, 0.92)
	scr_style.border_color = Color(0.447, 1.0, 0.902, 0.18) if not is_empty else Color(0.62, 0.58, 0.49, 0.15)
	scr_style.set_border_width_all(1)
	scr_style.set_corner_radius_all(5)
	scr_style.content_margin_left = 12.0
	scr_style.content_margin_right = 12.0
	scr_style.content_margin_top = 10.0
	scr_style.content_margin_bottom = 10.0
	screen.add_theme_stylebox_override("panel", scr_style)
	vbox.add_child(screen)

	if is_empty:
		var empty_box: VBoxContainer = VBoxContainer.new()
		empty_box.alignment = BoxContainer.ALIGNMENT_CENTER
		empty_box.add_theme_constant_override("separation", 6)
		empty_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		screen.add_child(empty_box)

		var plus_lbl: Label = Label.new()
		plus_lbl.text = "＋  空白休眠舱"
		plus_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		plus_lbl.add_theme_font_size_override("font_size", 15)
		plus_lbl.add_theme_color_override("font_color", COLOR_CREAM_MID)
		empty_box.add_child(plus_lbl)

		var hint_lbl: Label = Label.new()
		hint_lbl.text = "未写入记忆核心 — 点击新建航程"
		hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint_lbl.add_theme_font_size_override("font_size", 11)
		hint_lbl.add_theme_color_override("font_color", COLOR_CREAM_DARK)
		empty_box.add_child(hint_lbl)
	else:
		var info_box: VBoxContainer = VBoxContainer.new()
		info_box.add_theme_constant_override("separation", 6)
		info_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		screen.add_child(info_box)

		var zone_lbl: Label = Label.new()
		zone_lbl.text = str(slot.get("zone", "第 1 层 · 仿真生态温室"))
		zone_lbl.add_theme_font_size_override("font_size", 14)
		zone_lbl.add_theme_color_override("font_color", Color("#F5EFE0"))
		info_box.add_child(zone_lbl)

		var status_lbl: Label = Label.new()
		var core_name: String = str(slot.get("equipped_core_name", "未装配核心"))
		status_lbl.text = "%s  ·  核心：%s" % [str(slot.get("status", "")), core_name]
		status_lbl.add_theme_font_size_override("font_size", 11)
		status_lbl.add_theme_color_override("font_color", COLOR_CYAN)
		info_box.add_child(status_lbl)

		var sep: ColorRect = ColorRect.new()
		sep.custom_minimum_size = Vector2(0, 1)
		sep.color = Color(1.0, 1.0, 1.0, 0.10)
		info_box.add_child(sep)

		var metrics: HBoxContainer = HBoxContainer.new()
		metrics.add_theme_constant_override("separation", 12)
		metrics.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_box.add_child(metrics)

		var m_hp: Label = Label.new()
		m_hp.text = "耐久 %d/%d" % [int(slot.get("hp", 0)), int(slot.get("max_hp", 0))]
		m_hp.add_theme_font_size_override("font_size", 12)
		m_hp.add_theme_color_override("font_color", Color("#FF9A8B"))
		metrics.add_child(m_hp)

		var m_deck: Label = Label.new()
		m_deck.text = "指令 %d张" % int(slot.get("deck_count", 0))
		m_deck.add_theme_font_size_override("font_size", 12)
		m_deck.add_theme_color_override("font_color", COLOR_CREAM_MID)
		metrics.add_child(m_deck)

		var m_gold: Label = Label.new()
		m_gold.text = "算力 %d" % int(slot.get("gold", 0))
		m_gold.add_theme_font_size_override("font_size", 12)
		m_gold.add_theme_color_override("font_color", COLOR_BRASS_LIGHT)
		metrics.add_child(m_gold)

		var foot: HBoxContainer = HBoxContainer.new()
		foot.size_flags_vertical = Control.SIZE_EXPAND_FILL
		foot.alignment = BoxContainer.ALIGNMENT_END
		foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_box.add_child(foot)

		var sync_lbl: Label = Label.new()
		sync_lbl.text = "SYNC: OK  ·  削弱 %d 次" % int(slot.get("weakened_count", 0))
		sync_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sync_lbl.add_theme_font_size_override("font_size", 10)
		sync_lbl.add_theme_color_override("font_color", COLOR_CREAM_DARK)
		foot.add_child(sync_lbl)

		var time_lbl: Label = Label.new()
		time_lbl.text = str(slot.get("timestamp_text", ""))
		time_lbl.add_theme_font_size_override("font_size", 10)
		time_lbl.add_theme_color_override("font_color", COLOR_CREAM_DARK)
		foot.add_child(time_lbl)

	return card


func _select_pod(idx: int) -> void:
	_selected_slot_idx = idx
	_rebuild_pod_cards()
	_update_action_bar()


func _update_action_bar() -> void:
	if _action_bar == null:
		return
	if _selected_slot_idx < 0 or _selected_slot_idx >= _slots_cache.size():
		_action_bar.visible = false
		return
	var slot: Dictionary = _slots_cache[_selected_slot_idx]
	var is_empty: bool = bool(slot.get("empty", true))
	_selected_pod_tag.text = str(slot.get("pod_id", "POD-01"))
	if is_empty:
		_selected_pod_desc.text = "空白休眠舱 — 点击右侧按钮可写入新航程"
		_btn_load_pod.text = "【写入新航程】"
		_btn_clear_pod.visible = false
	else:
		_selected_pod_desc.text = "%s  (%s)" % [str(slot.get("zone", "")), str(slot.get("status", ""))]
		_btn_load_pod.text = "【接入该离心舱记忆】"
		_btn_clear_pod.visible = true
	_action_bar.visible = true


func _on_new_run_pressed() -> void:
	var target_slot: int = SaveManager.find_first_empty_slot()
	new_run_requested.emit(target_slot)


func _on_load_pods_pressed() -> void:
	start_decouple_sequence()


func _on_continue_pressed() -> void:
	if _latest_slot_idx < 0 or _latest_slot_idx >= _slots_cache.size():
		return
	var raw: Dictionary = SaveManager.load_run_data(_latest_slot_idx)
	if raw.is_empty():
		refresh_saves()
		return
	load_run_requested.emit(_latest_slot_idx, raw)


func _on_exit_pressed() -> void:
	exit_requested.emit()


func _on_confirm_pod_pressed() -> void:
	if _selected_slot_idx < 0 or _selected_slot_idx >= _slots_cache.size():
		return
	var slot: Dictionary = _slots_cache[_selected_slot_idx]
	if bool(slot.get("empty", true)):
		new_run_requested.emit(_selected_slot_idx)
	else:
		var raw: Dictionary = SaveManager.load_run_data(_selected_slot_idx)
		if not raw.is_empty():
			load_run_requested.emit(_selected_slot_idx, raw)


func _on_clear_pod_pressed() -> void:
	if _selected_slot_idx < 0 or _selected_slot_idx >= _slots_cache.size():
		return
	SaveManager.delete_slot(_selected_slot_idx)
	refresh_saves()


# =============================================================================
# 内部自定义控件 1：极简菱形引导线菜单项 (参照 ui_clean_ref.png)
# =============================================================================
class _MinimalMenuItem:
	extends Control

	signal pressed()

	var label_en: String = ""
	var label_cn: String = ""
	var is_accent: bool = false
	var _hovered: bool = false
	var _hover_t: float = 0.0

	func _init(p_en: String = "", p_cn: String = "", p_accent: bool = false) -> void:
		label_en = p_en
		label_cn = p_cn
		is_accent = p_accent
		custom_minimum_size = Vector2(340, 38)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_ENTER:
			_hovered = true
		elif what == NOTIFICATION_MOUSE_EXIT:
			_hovered = false

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				pressed.emit()

	func _process(delta: float) -> void:
		var target: float = 1.0 if _hovered else 0.0
		if absf(_hover_t - target) > 0.005:
			_hover_t = lerpf(_hover_t, target, minf(1.0, delta * 14.0))
			queue_redraw()

	func _draw() -> void:
		var font: Font = ThemeDB.fallback_font
		var cy: float = size.y * 0.5
		var shift: float = _hover_t * 10.0

		# 左侧菱形小点
		var dx: float = 8.0 + shift * 0.3
		var dr: float = 3.2 + _hover_t * 1.1
		var diamond_pts: PackedVector2Array = PackedVector2Array([
			Vector2(dx, cy - dr),
			Vector2(dx + dr, cy),
			Vector2(dx, cy + dr),
			Vector2(dx - dr, cy),
		])
		var diamond_col: Color = TitleView.COLOR_CYAN if (is_accent or _hovered) else TitleView.COLOR_BRASS_LIGHT
		draw_colored_polygon(diamond_pts, diamond_col)

		# 纤细水平引导线
		var line_start: float = dx + 10.0
		var line_len: float = 26.0 + _hover_t * 16.0
		var line_col: Color = Color(0.447, 1.0, 0.902, 0.85) if (is_accent or _hovered) else Color(0.812, 0.773, 0.678, 0.48)
		draw_line(Vector2(line_start, cy), Vector2(line_start + line_len, cy), line_col, 1.2, true)

		# 英文主标
		var text_x: float = line_start + line_len + 14.0
		var en_col: Color = TitleView.COLOR_CYAN if _hovered else (Color("#F5EFE0") if not is_accent else Color("#C8FFF4"))
		draw_string(font, Vector2(text_x, cy + 6.0), label_en, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, en_col)

		# 中文副标
		var en_w: float = font.get_string_size(label_en, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		var cn_col: Color = Color("#F5EFE0") if _hovered else Color(0.812, 0.773, 0.678, 0.78)
		draw_string(font, Vector2(text_x + en_w + 14.0, cy + 5.0), label_cn, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, cn_col)


# =============================================================================
# 内部自定义控件 2：极简菱形 CONTINUE 按钮 (参照 ui_clean_ref.png)
# =============================================================================
class _DiamondContinueButton:
	extends Control

	signal pressed()

	var _hovered: bool = false
	var _hover_t: float = 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_ENTER:
			_hovered = true
		elif what == NOTIFICATION_MOUSE_EXIT:
			_hovered = false

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				pressed.emit()

	func _process(delta: float) -> void:
		var target: float = 1.0 if _hovered else 0.0
		if absf(_hover_t - target) > 0.005:
			_hover_t = lerpf(_hover_t, target, minf(1.0, delta * 12.0))
			queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var cx: float = w * 0.5
		var cy: float = h * 0.5

		# 外层修长菱形轮廓（参照 ui_clean_ref.png 的 CONTINUE 切面晶体造型，融入方舟青铜/青色配色）
		var pts: PackedVector2Array = PackedVector2Array([
			Vector2(cx, 2.0),
			Vector2(w - 4.0, cy),
			Vector2(cx, h - 2.0),
			Vector2(4.0, cy),
		])
		var upper_tri: PackedVector2Array = PackedVector2Array([
			Vector2(cx, 2.0),
			Vector2(w - 4.0, cy),
			Vector2(4.0, cy),
		])
		var lower_tri: PackedVector2Array = PackedVector2Array([
			Vector2(4.0, cy),
			Vector2(w - 4.0, cy),
			Vector2(cx, h - 2.0),
		])

		var top_col: Color = Color(0.11, 0.34, 0.36, 0.88).lerp(Color(0.16, 0.48, 0.48, 0.95), _hover_t)
		var bot_col: Color = Color(0.06, 0.19, 0.23, 0.92).lerp(Color(0.09, 0.29, 0.32, 0.96), _hover_t)
		draw_colored_polygon(upper_tri, top_col)
		draw_colored_polygon(lower_tri, bot_col)

		# 中央细切面高光线
		draw_line(Vector2(14.0, cy), Vector2(w - 14.0, cy), Color(0.447, 1.0, 0.902, 0.35 + _hover_t * 0.35), 1.0, true)

		# 边框线
		var border_pts: PackedVector2Array = PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])
		var border_col: Color = TitleView.COLOR_BRASS_LIGHT.lerp(TitleView.COLOR_CYAN, 0.4 + _hover_t * 0.6)
		draw_polyline(border_pts, border_col, 1.5 + _hover_t * 0.6, true)

		# 居中文字 CONTINUE / 继续航程
		var font: Font = ThemeDB.fallback_font
		var en_txt: String = "C O N T I N U E"
		var en_size: Vector2 = font.get_string_size(en_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
		draw_string(font, Vector2(cx - en_size.x * 0.5, cy + 2.0), en_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#F8F4EA"))

		var cn_txt: String = "继 续 航 程"
		var cn_size: Vector2 = font.get_string_size(cn_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
		draw_string(font, Vector2(cx - cn_size.x * 0.5, cy + 20.0), cn_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, TitleView.COLOR_CYAN)


# =============================================================================
# 内部自定义控件 3：全屏 3D 矩阵投影世代方舟与离心舱分离动画画布
# 忠实移植自 assets_src/ref/动画效果.html + plane1.jpg
# =============================================================================
class _ShipCanvas:
	extends Control

	signal state_changed(new_state: String)

	const POD_COUNT: int = 10
	const RING_RADIUS: float = 132.0

	var anim_state: String = TitleView.STATE_IDLE
	var _state_time: float = 0.0
	var _elapsed_time: float = 0.0
	var _ring_angle: float = 0.25
	var _ship_recede: float = 0.0
	var _camera_shake: float = 0.0

	var _mouse_x: float = 0.5
	var _mouse_y: float = 0.5
	var _mouse_tx: float = 0.5
	var _mouse_ty: float = 0.5

	var _stars: Array[Dictionary] = []
	var _veins: Array[Dictionary] = []
	var _particles: Array[Dictionary] = []
	var _pods: Array[Dictionary] = []
	var _pod_occupied: Array[bool] = [false, false, false, false, false, false]
	var _bg_initialized_size: Vector2 = Vector2.ZERO
	var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

	func _init() -> void:
		_rng.seed = 372026
		_init_pods()
		_init_background(Vector2(1280.0, 720.0))

	func _ready() -> void:
		if _pods.is_empty():
			_init_pods()
		if _stars.is_empty():
			_init_background(Vector2(1280.0, 720.0))

	func _init_pods() -> void:
		_pods.clear()
		for i: int in range(POD_COUNT):
			_pods.append({
				"index": i,
				"id": "POD-%02d" % (i + 1),
				"base_angle": (float(i) / float(POD_COUNT)) * TAU,
				"detached": false,
				"sx": 0.0, "sy": 0.0, "s_scale": 1.0,
				"cx": 0.0, "cy": 0.0,
				"tx": 0.0, "ty": 0.0, "t_scale": 1.0,
				"x": 640.0, "y": 360.0, "scale": 1.0,
				"rot": 0.0,
				"alpha": 1.0,
				"is_featured": i < 6,
			})

	func set_pod_occupied_flags(flags: Array[bool]) -> void:
		_pod_occupied = flags.duplicate()

	func _init_background(vp: Vector2) -> void:
		var w: float = maxf(640.0, vp.x)
		var h: float = maxf(360.0, vp.y)
		_bg_initialized_size = Vector2(w, h)
		_stars.clear()
		for _i: int in range(95):
			_stars.append({
				"x": _rng.randf() * w,
				"y": _rng.randf() * h,
				"r": 0.8 + _rng.randf() * 1.6,
				"a": 0.22 + _rng.randf() * 0.62,
				"twinkle": _rng.randf() * TAU,
			})
		_veins.clear()
		for i: int in range(7):
			_veins.append({
				"y_base": h * (0.12 + (float(i) / 7.0) * 0.78),
				"amp": 26.0 + _rng.randf() * 52.0,
				"freq": 0.002 + _rng.randf() * 0.0024,
				"phase": _rng.randf() * TAU,
				"speed": 0.25 + _rng.randf() * 0.35,
				"is_cyan": (i % 3) == 0,
			})

	func _input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			var mm: InputEventMouseMotion = event
			var w: float = maxf(1.0, size.x)
			var h: float = maxf(1.0, size.y)
			_mouse_tx = clampf(mm.position.x / w, 0.0, 1.0)
			_mouse_ty = clampf(mm.position.y / h, 0.0, 1.0)

	func start_decouple_sequence() -> void:
		if anim_state != TitleView.STATE_IDLE:
			return
		anim_state = TitleView.STATE_DECOUPLING
		_state_time = 0.0
		_camera_shake = 0.65
		state_changed.emit(anim_state)

		# 更新所有离心舱当前投影点并触发磁力锁解锁火花
		var tf: Dictionary = _get_ship_transform(_elapsed_time)
		for i: int in range(POD_COUNT):
			var pod: Dictionary = _pods[i]
			var a0: float = _ring_angle + float(pod["base_angle"])
			var proj: Dictionary = _project_3d(0.0, cos(a0) * RING_RADIUS, sin(a0) * RING_RADIUS, tf)
			pod["x"] = proj["x"]
			pod["y"] = proj["y"]
			pod["scale"] = proj["p"]
			_spawn_burst(float(proj["x"]), float(proj["y"]), 12, TitleView.COLOR_CYAN, TitleView.COLOR_BRASS_LIGHT, 3.2)

	func _launch_detached_pods() -> void:
		anim_state = TitleView.STATE_FLYING_OUT
		_state_time = 0.0
		state_changed.emit(anim_state)

		var w: float = maxf(640.0, size.x)
		var h: float = maxf(360.0, size.y)
		var cols: int = 3
		var rows: int = 2
		var grid_w: float = minf(w - 120.0, 1020.0)
		var grid_h: float = minf(h * 0.54, 400.0)
		var start_x: float = (w - grid_w) * 0.5 + grid_w / float(cols * 2)
		var start_y: float = h * 0.50 - grid_h * 0.5 + grid_h / float(rows * 2)

		for idx: int in range(POD_COUNT):
			var p: Dictionary = _pods[idx]
			p["detached"] = true
			p["sx"] = p["x"]
			p["sy"] = p["y"]
			p["s_scale"] = maxf(0.35, float(p["scale"]) * 0.55)
			p["alpha"] = 1.0

			if bool(p["is_featured"]):
				var col: int = idx % cols
				var row: int = idx / cols
				var tx: float = start_x + float(col) * (grid_w / float(cols))
				var ty: float = start_y + float(row) * (grid_h / float(rows))
				p["tx"] = tx
				p["ty"] = ty
				p["t_scale"] = 1.72
				p["cx"] = (float(p["sx"]) + tx) * 0.5 + float(col - 1) * 90.0
				p["cy"] = (float(p["sy"]) + ty) * 0.5 - 80.0 + (-40.0 if row == 0 else 40.0)
			else:
				var dir_angle: float = float(p["base_angle"]) + _ring_angle
				var tx: float = w * 0.5 + cos(dir_angle) * w * 0.95
				var ty: float = h * 0.5 + sin(dir_angle) * h * 0.95
				p["tx"] = tx
				p["ty"] = ty
				p["t_scale"] = 2.35
				p["cx"] = (float(p["sx"]) + tx) * 0.5
				p["cy"] = (float(p["sy"]) + ty) * 0.5 - 60.0

			_spawn_burst(float(p["sx"]), float(p["sy"]), 8, TitleView.COLOR_BRASS_LIGHT, TitleView.COLOR_CYAN, 2.4)

	func start_recall_sequence() -> void:
		if anim_state != TitleView.STATE_SHOWCASE:
			return
		anim_state = TitleView.STATE_RECALLING
		_state_time = 0.0
		state_changed.emit(anim_state)

		for p: Dictionary in _pods:
			p["sx"] = p["tx"]
			p["sy"] = p["ty"]
			p["s_scale"] = p["t_scale"]
			p["alpha"] = 1.0 if bool(p["is_featured"]) else 0.65

	func _process(delta: float) -> void:
		var dt: float = minf(0.05, maxf(0.001, delta))
		_elapsed_time += dt

		if size.x > 100.0 and size.y > 100.0 and (absf(size.x - _bg_initialized_size.x) > 4.0 or absf(size.y - _bg_initialized_size.y) > 4.0):
			_init_background(size)

		_mouse_x += (_mouse_tx - _mouse_x) * 0.07
		_mouse_y += (_mouse_ty - _mouse_y) * 0.07
		if _camera_shake > 0.0:
			_camera_shake = maxf(0.0, _camera_shake - dt * 1.8)

		var rot_speed: float = 0.35 if (anim_state == TitleView.STATE_SHOWCASE or anim_state == TitleView.STATE_FLYING_OUT) else 0.68
		_ring_angle += dt * rot_speed

		if anim_state == TitleView.STATE_DECOUPLING:
			_state_time += dt
			if _state_time >= 0.45:
				_launch_detached_pods()
		elif anim_state == TitleView.STATE_FLYING_OUT:
			_state_time += dt
			var u: float = minf(1.0, _state_time / 1.0)
			var e: float = _ease_out_cubic(u)
			_ship_recede = e

			for p: Dictionary in _pods:
				var inv: float = 1.0 - e
				p["x"] = inv * inv * float(p["sx"]) + 2.0 * inv * e * float(p["cx"]) + e * e * float(p["tx"])
				p["y"] = inv * inv * float(p["sy"]) + 2.0 * inv * e * float(p["cy"]) + e * e * float(p["ty"])
				p["scale"] = float(p["s_scale"]) + (float(p["t_scale"]) - float(p["s_scale"])) * e
				p["rot"] = (1.0 - e) * (0.45 if (int(p["index"]) % 2 == 0) else -0.45)
				if not bool(p["is_featured"]):
					p["alpha"] = maxf(0.0, 1.0 - u * 1.2)
				else:
					p["alpha"] = maxf(0.0, 1.0 - (u - 0.82) / 0.18) if u > 0.82 else 1.0

			if u >= 1.0:
				anim_state = TitleView.STATE_SHOWCASE
				_ship_recede = 1.0
				state_changed.emit(anim_state)
		elif anim_state == TitleView.STATE_RECALLING:
			_state_time += dt
			var u: float = minf(1.0, _state_time / 1.05)
			var e: float = _ease_in_out_cubic(u)
			_ship_recede = 1.0 - e

			var tf: Dictionary = _get_ship_transform(_elapsed_time)
			for p: Dictionary in _pods:
				var cur_angle: float = _ring_angle + float(p["base_angle"])
				var dest: Dictionary = _project_3d(0.0, cos(cur_angle) * RING_RADIUS, sin(cur_angle) * RING_RADIUS, tf)
				var inv: float = 1.0 - e
				p["x"] = inv * inv * float(p["sx"]) + 2.0 * inv * e * float(p["cx"]) + e * e * float(dest["x"])
				p["y"] = inv * inv * float(p["sy"]) + 2.0 * inv * e * float(p["cy"]) + e * e * float(dest["y"])
				p["scale"] = float(p["s_scale"]) + (float(dest["p"]) * 0.55 - float(p["s_scale"])) * e
				p["rot"] = e * 0.25
				p["alpha"] = 1.0 if bool(p["is_featured"]) else minf(1.0, u * 1.4)

			if u >= 1.0:
				anim_state = TitleView.STATE_IDLE
				_ship_recede = 0.0
				var tf_end: Dictionary = _get_ship_transform(_elapsed_time)
				for p: Dictionary in _pods:
					p["detached"] = false
					var cur_angle: float = _ring_angle + float(p["base_angle"])
					var dest: Dictionary = _project_3d(0.0, cos(cur_angle) * RING_RADIUS, sin(cur_angle) * RING_RADIUS, tf_end)
					_spawn_burst(float(dest["x"]), float(dest["y"]), 10, TitleView.COLOR_CYAN, Color.WHITE, 2.5)
				state_changed.emit(anim_state)

		_update_particles(dt)
		queue_redraw()

	func _ease_out_cubic(x: float) -> float:
		return 1.0 - pow(1.0 - x, 3.0)

	func _ease_in_out_cubic(x: float) -> float:
		if x < 0.5:
			return 4.0 * x * x * x
		return 1.0 - pow(-2.0 * x + 2.0, 3.0) * 0.5

	func _get_ship_transform(t: float) -> Dictionary:
		var w: float = maxf(640.0, size.x)
		var h: float = maxf(360.0, size.y)
		var base_scale: float = minf(w / 980.0, h / 620.0) * (0.92 if w < 640.0 else 1.06)
		var sc: float = base_scale * (1.0 - _ship_recede * 0.26)

		var bob_y: float = sin(t * 1.4) * 6.0 * (1.0 - _ship_recede * 0.5)
		var px: float = (_mouse_x - 0.5) * 26.0 * (1.0 - _ship_recede * 0.6)
		var py: float = (_mouse_y - 0.5) * 18.0 * (1.0 - _ship_recede * 0.6)

		var cx: float = w * 0.63 + _ship_recede * w * 0.13 - px
		var cy: float = h * 0.49 - _ship_recede * h * 0.14 + bob_y - py

		var shake_x: float = (_rng.randf() - 0.5) * _camera_shake * 14.0 if _camera_shake > 0.0 else 0.0
		var shake_y: float = (_rng.randf() - 0.5) * _camera_shake * 14.0 if _camera_shake > 0.0 else 0.0

		return {"cx": cx + shake_x, "cy": cy + shake_y, "scale": sc}

	func _project_3d(x: float, y: float, z: float, tf: Dictionary) -> Dictionary:
		# 1) 绕 Y 轴偏航 (-32deg)
		var yaw: float = -0.56
		var cy_a: float = cos(yaw)
		var sy_a: float = sin(yaw)
		var x1: float = x * cy_a - z * sy_a
		var z1: float = x * sy_a + z * cy_a
		var y1: float = y

		# 2) 绕 Z 轴倾斜 (-24deg)
		var roll: float = -0.42
		var cr: float = cos(roll)
		var sr: float = sin(roll)
		var x2: float = x1 * cr - y1 * sr
		var y2: float = x1 * sr + y1 * cr
		var z2: float = z1

		# 3) 绕 X 轴俯仰 (18deg)
		var pitch: float = 0.28
		var cp: float = cos(pitch)
		var sp: float = sin(pitch)
		var y3: float = y2 * cp - z2 * sp
		var z3: float = y2 * sp + z2 * cp
		var x3: float = x2

		var fov: float = 920.0
		var persp: float = fov / (fov + z3)
		var sc: float = float(tf["scale"])
		return {
			"x": float(tf["cx"]) + x3 * persp * sc,
			"y": float(tf["cy"]) + y3 * persp * sc,
			"z": z3,
			"p": persp * sc,
		}

	func _draw() -> void:
		_draw_background(_elapsed_time)
		var ship_alpha: float = 1.0 - _ship_recede * 0.42
		_build_and_draw_ship(_elapsed_time, ship_alpha)
		if anim_state == TitleView.STATE_FLYING_OUT or anim_state == TitleView.STATE_RECALLING:
			_draw_detached_pods()
		_draw_particles()

	func _draw_background(t: float) -> void:
		var w: float = maxf(640.0, size.x)
		var h: float = maxf(360.0, size.y)

		# 深邃暗石板靛蓝底色 + 柔和径向光晕
		draw_rect(Rect2(0.0, 0.0, w, h), Color("#0B0E14"), true)
		var glow_center: Vector2 = Vector2(w * 0.63, h * 0.48)
		draw_circle(glow_center, maxf(w, h) * 0.55, Color(0.098, 0.133, 0.180, 0.42))
		draw_circle(glow_center, maxf(w, h) * 0.32, Color(0.118, 0.175, 0.225, 0.36))
		draw_circle(glow_center, maxf(w, h) * 0.16, Color(0.24, 0.56, 0.56, 0.08))

		# 远景微光星点
		for s: Dictionary in _stars:
			var a: float = float(s["a"]) * (0.65 + 0.35 * sin(t * 1.6 + float(s["twinkle"])))
			var r: float = float(s["r"])
			draw_rect(Rect2(float(s["x"]), float(s["y"]), r, r), Color(0.918, 0.890, 0.812, a), true)

		# 流动的「逆序脉络」丝线
		for v: Dictionary in _veins:
			var pts: PackedVector2Array = PackedVector2Array()
			var y_base: float = float(v["y_base"])
			var amp: float = float(v["amp"])
			var freq: float = float(v["freq"])
			var phase: float = float(v["phase"])
			var spd: float = float(v["speed"])
			var x: float = 0.0
			while x <= w + 28.0:
				var y: float = y_base + sin(x * freq + t * spd + phase) * amp
				pts.append(Vector2(x, y))
				x += 32.0
			var is_cyan: bool = bool(v["is_cyan"])
			var col: Color = Color(0.447, 1.0, 0.902, 0.085) if is_cyan else Color(0.769, 0.557, 0.329, 0.095)
			draw_polyline(pts, col, 1.5 if is_cyan else 2.2, true)

	func _add_quad(list: Array[Dictionary], pts3d: Array, fill: Color, stroke: Color, line_w: float, tf: Dictionary, extra_kind: String = "", extra_val: int = 0) -> void:
		var p2: Array[Dictionary] = []
		var avg_z: float = 0.0
		for pt: Array in pts3d:
			var proj: Dictionary = _project_3d(float(pt[0]), float(pt[1]), float(pt[2]), tf)
			p2.append(proj)
			avg_z += float(proj["z"])
		avg_z *= 0.25
		list.append({
			"z": avg_z,
			"kind": "quad",
			"p2": p2,
			"fill": fill,
			"stroke": stroke,
			"line_w": line_w,
			"extra_kind": extra_kind,
			"extra_val": extra_val,
		})

	func _add_cylinder(list: Array[Dictionary], x0: float, x1: float, r0: float, r1: float, sides: int, colors: Array[Color], tf: Dictionary, offset_y: float = 0.0, offset_z: float = 0.0) -> void:
		for i: int in range(sides):
			var a0: float = (float(i) / float(sides)) * TAU
			var a1: float = (float(i + 1) / float(sides)) * TAU
			var am: float = (a0 + a1) * 0.5

			var y00: float = offset_y + cos(a0) * r0
			var z00: float = offset_z + sin(a0) * r0
			var y01: float = offset_y + cos(a1) * r0
			var z01: float = offset_z + sin(a1) * r0
			var y10: float = offset_y + cos(a0) * r1
			var z10: float = offset_z + sin(a0) * r1
			var y11: float = offset_y + cos(a1) * r1
			var z11: float = offset_z + sin(a1) * r1

			var shade: float = cos(am + 0.65)
			var fill: Color = colors[0] if shade > 0.35 else (colors[1] if shade > -0.35 else colors[2])
			_add_quad(
				list,
				[[x0, y00, z00], [x1, y10, z10], [x1, y11, z11], [x0, y01, z01]],
				fill, TitleView.COLOR_INK, 1.8, tf
			)

	func _add_centrifuge_pod(list: Array[Dictionary], angle: float, tf: Dictionary, pod_idx: int) -> void:
		var ca: float = cos(angle)
		var sa: float = sin(angle)
		var hx: float = 22.0
		var hr: float = 20.0
		var ht: float = 21.0
		var base_r: float = RING_RADIUS

		var v: Array = [
			[-hx, ca * (base_r - hr) - sa * (-ht), sa * (base_r - hr) + ca * (-ht)],
			[ hx, ca * (base_r - hr) - sa * (-ht), sa * (base_r - hr) + ca * (-ht)],
			[ hx, ca * (base_r + hr) - sa * (-ht), sa * (base_r + hr) + ca * (-ht)],
			[-hx, ca * (base_r + hr) - sa * (-ht), sa * (base_r + hr) + ca * (-ht)],
			[-hx, ca * (base_r - hr) - sa * ( ht), sa * (base_r - hr) + ca * ( ht)],
			[ hx, ca * (base_r - hr) - sa * ( ht), sa * (base_r - hr) + ca * ( ht)],
			[ hx, ca * (base_r + hr) - sa * ( ht), sa * (base_r + hr) + ca * ( ht)],
			[-hx, ca * (base_r + hr) - sa * ( ht), sa * (base_r + hr) + ca * ( ht)],
		]

		var faces: Array[Dictionary] = [
			{"idx": [0, 1, 2, 3], "col": Color("#CFC5AD"), "win": false},
			{"idx": [4, 5, 6, 7], "col": Color("#EAE3CF"), "win": true},
			{"idx": [0, 4, 7, 3], "col": Color("#EAE3CF"), "win": true},
			{"idx": [1, 5, 6, 2], "col": Color("#9E947E"), "win": false},
			{"idx": [3, 2, 6, 7], "col": Color("#F2ECD9"), "win": false},
			{"idx": [0, 1, 5, 4], "col": Color("#8E846E"), "win": false},
		]

		var is_lit: int = 1 if (pod_idx < _pod_occupied.size() and _pod_occupied[pod_idx]) else (1 if pod_idx < 4 and _pod_occupied.is_empty() else 0)
		for f: Dictionary in faces:
			var idxs: Array = f["idx"]
			var pts: Array = [v[idxs[0]], v[idxs[1]], v[idxs[2]], v[idxs[3]]]
			_add_quad(
				list,
				pts,
				f["col"],
				TitleView.COLOR_INK,
				2.0,
				tf,
				"pod_window" if bool(f["win"]) else "",
				is_lit
			)

	func _build_and_draw_ship(t: float, alpha: float) -> void:
		var tf: Dictionary = _get_ship_transform(t)
		var draw_list: Array[Dictionary] = []

		var hull_cream: Array[Color] = [Color("#EAE3CF"), Color("#CFC5AD"), Color("#9E947E")]
		var hull_spine: Array[Color] = [Color("#9E947E"), Color("#7B7361"), Color("#575145")]
		var nozzle_cols: Array[Color] = [Color("#8C867A"), Color("#5A5852"), Color("#34322E")]
		var bow_cols: Array[Color] = [Color("#72FFE6"), Color("#3F5E88"), Color("#24374F")]

		# A. 尾部 7 推进喷口与青白色等离子尾焰
		var nozzle_offsets: Array = [
			[0.0, 0.0], [0.0, 26.0], [0.0, -26.0],
			[24.0, 13.0], [24.0, -13.0], [-24.0, 13.0], [-24.0, -13.0]
		]
		for idx: int in range(nozzle_offsets.size()):
			var oy: float = float(nozzle_offsets[idx][0])
			var oz: float = float(nozzle_offsets[idx][1])
			_add_cylinder(draw_list, 245.0, 286.0, 12.0, 16.0, 6, nozzle_cols, tf, oy, oz)
			var flame_len: float = 48.0 + sin(t * 22.0 + float(idx) * 1.7) * 14.0 + (18.0 if anim_state == TitleView.STATE_DECOUPLING else 0.0)
			var p_start: Dictionary = _project_3d(286.0, oy, oz, tf)
			var p_mid: Dictionary = _project_3d(286.0 + flame_len * 0.45, oy, oz, tf)
			var p_end: Dictionary = _project_3d(286.0 + flame_len, oy, oz, tf)
			draw_list.append({
				"z": float(p_start["z"]) + 8.0,
				"kind": "flame",
				"p_start": p_start,
				"p_mid": p_mid,
				"p_end": p_end,
			})

		# B. 6 片风化青铜散热翼
		_add_cylinder(draw_list, 190.0, 248.0, 38.0, 36.0, 8, hull_cream, tf)
		for i: int in range(6):
			var a: float = (float(i) / 6.0) * TAU + 0.35
			var ca: float = cos(a)
			var sa: float = sin(a)
			var r_in: float = 38.0
			var r_out: float = 128.0
			var pts: Array = [
				[202.0, ca * r_in - sa * 14.0, sa * r_in + ca * 14.0],
				[238.0, ca * r_in - sa * 14.0, sa * r_in + ca * 14.0],
				[246.0, ca * r_out - sa * 20.0, sa * r_out + ca * 20.0],
				[196.0, ca * r_out - sa * 20.0, sa * r_out + ca * 20.0],
			]
			var shade: Color = Color("#C48E54") if ca > 0.0 else Color("#9A6838")
			_add_quad(draw_list, pts, shade, TitleView.COLOR_INK, 2.0, tf, "radiator_ribs")

		# C. 后部脊柱 + 4 簇状燃料罐 + 2 深蓝太阳能板
		_add_cylinder(draw_list, 35.0, 192.0, 22.0, 22.0, 8, hull_spine, tf)
		var tank_angles: Array[float] = [0.4, 1.9, 3.5, 5.0]
		for ta: float in tank_angles:
			_add_cylinder(draw_list, 72.0, 168.0, 17.0, 17.0, 7, hull_cream, tf, cos(ta) * 32.0, sin(ta) * 32.0)
		for side: float in [-1.0, 1.0]:
			var spts: Array = [
				[92.0, side * 34.0, 18.0], [164.0, side * 34.0, 18.0],
				[164.0, side * 34.0, 58.0], [92.0, side * 34.0, 58.0],
			]
			_add_quad(draw_list, spts, Color("#3F5E88"), TitleView.COLOR_INK, 1.8, tf)

		# D. 中央旋转离心环
		_add_cylinder(draw_list, -26.0, 26.0, 34.0, 34.0, 8, hull_cream, tf)

		# 8 根桁架辐条
		for i: int in range(8):
			var a: float = _ring_angle + (float(i) / 8.0) * TAU
			var p_in: Dictionary = _project_3d(0.0, cos(a) * 32.0, sin(a) * 32.0, tf)
			var p_out: Dictionary = _project_3d(0.0, cos(a) * (RING_RADIUS - 14.0), sin(a) * (RING_RADIUS - 14.0), tf)
			draw_list.append({
				"z": (float(p_in["z"]) + float(p_out["z"])) * 0.5,
				"kind": "beam",
				"p0": p_in,
				"p1": p_out,
				"outer_w": maxf(4.0, 11.0 * float(p_in["p"])),
				"inner_w": maxf(2.2, 6.5 * float(p_in["p"])),
				"inner_col": Color("#676E5B"),
			})

		# 10 段外环桁架连接梁 + 3 片环装钴蓝太阳能翼 + 10 座离心舱
		for i: int in range(POD_COUNT):
			var a0: float = _ring_angle + (float(i) / float(POD_COUNT)) * TAU
			var a1: float = _ring_angle + (float(i + 1) / float(POD_COUNT)) * TAU
			var p0: Dictionary = _project_3d(0.0, cos(a0) * RING_RADIUS, sin(a0) * RING_RADIUS, tf)
			var p1: Dictionary = _project_3d(0.0, cos(a1) * RING_RADIUS, sin(a1) * RING_RADIUS, tf)
			draw_list.append({
				"z": (float(p0["z"]) + float(p1["z"])) * 0.5,
				"kind": "beam",
				"p0": p0,
				"p1": p1,
				"outer_w": maxf(3.5, 9.0 * float(p0["p"])),
				"inner_w": maxf(2.0, 5.0 * float(p0["p"])),
				"inner_col": Color("#5B6350"),
			})

			if i == 1 or i == 4 or i == 8:
				var sa: float = a0 + 0.31
				var ca: float = cos(sa)
				var ssa: float = sin(sa)
				var wpts: Array = [
					[-14.0, ca * (RING_RADIUS + 8.0), ssa * (RING_RADIUS + 8.0)],
					[ 14.0, ca * (RING_RADIUS + 8.0), ssa * (RING_RADIUS + 8.0)],
					[ 14.0, ca * (RING_RADIUS + 68.0), ssa * (RING_RADIUS + 68.0)],
					[-14.0, ca * (RING_RADIUS + 68.0), ssa * (RING_RADIUS + 68.0)],
				]
				_add_quad(draw_list, wpts, Color("#3F5E88"), TitleView.COLOR_INK, 1.8, tf, "solar_rib")

			var pod: Dictionary = _pods[i]
			if not bool(pod["detached"]):
				_add_centrifuge_pod(draw_list, a0, tf, i)
				pod["x"] = p0["x"]
				pod["y"] = p0["y"]
				pod["scale"] = p0["p"]

		# E. 前部指挥舰桥模块 + 双天线 + 3 抛物面雷达盘
		_add_cylinder(draw_list, -125.0, -28.0, 30.0, 26.0, 8, hull_cream, tf)
		_add_cylinder(draw_list, -198.0, -125.0, 24.0, 30.0, 8, hull_cream, tf)
		_add_cylinder(draw_list, -216.0, -198.0, 15.0, 24.0, 8, bow_cols, tf)

		var ant1a: Dictionary = _project_3d(-212.0, -8.0, 6.0, tf)
		var ant1b: Dictionary = _project_3d(-262.0, -12.0, 10.0, tf)
		var ant2a: Dictionary = _project_3d(-212.0, 8.0, -4.0, tf)
		var ant2b: Dictionary = _project_3d(-256.0, 12.0, -8.0, tf)
		draw_list.append({
			"z": float(ant1b["z"]) - 20.0,
			"kind": "antennas",
			"a1": ant1a, "b1": ant1b,
			"a2": ant2a, "b2": ant2b,
		})

		var dishes: Array = [[-158.0, -32.0, 12.0], [-185.0, -28.0, -16.0], [-135.0, 32.0, 16.0]]
		for d: Array in dishes:
			var rx: float = float(d[0])
			var ry: float = float(d[1])
			var rz: float = float(d[2])
			var p_base: Dictionary = _project_3d(rx, ry * 0.65, rz * 0.65, tf)
			var p_dish: Dictionary = _project_3d(rx, ry * 1.15, rz * 1.15, tf)
			draw_list.append({
				"z": float(p_dish["z"]),
				"kind": "dish",
				"p_base": p_base,
				"p_dish": p_dish,
			})

		# 画家算法按深度由远到近排序绘制
		draw_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["z"]) > float(b["z"])
		)

		for item: Dictionary in draw_list:
			var kind: String = str(item["kind"])
			match kind:
				"quad":
					_render_quad(item, alpha)
				"flame":
					_render_flame(item, alpha)
				"beam":
					_render_beam(item, alpha)
				"antennas":
					_render_antennas(item, alpha)
				"dish":
					_render_dish(item, alpha)

	func _render_quad(item: Dictionary, alpha: float) -> void:
		var p2: Array = item["p2"]
		var poly: PackedVector2Array = PackedVector2Array([
			Vector2(float(p2[0]["x"]), float(p2[0]["y"])),
			Vector2(float(p2[1]["x"]), float(p2[1]["y"])),
			Vector2(float(p2[2]["x"]), float(p2[2]["y"])),
			Vector2(float(p2[3]["x"]), float(p2[3]["y"])),
		])
		var fill: Color = item["fill"]
		fill.a *= alpha
		draw_colored_polygon(poly, fill)

		var stroke: Color = item["stroke"]
		stroke.a *= alpha
		var lw: float = maxf(1.2, float(item["line_w"]) * float(p2[0]["p"]))
		var loop: PackedVector2Array = PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[0]])
		draw_polyline(loop, stroke, lw, true)

		var extra: String = str(item["extra_kind"])
		if extra == "radiator_ribs":
			var rib_col: Color = Color(0.141, 0.114, 0.094, 0.55 * alpha)
			for k: int in range(1, 4):
				var u: float = float(k) * 0.25
				var s_pt: Vector2 = poly[0].lerp(poly[3], u)
				var e_pt: Vector2 = poly[1].lerp(poly[2], u)
				draw_line(s_pt, e_pt, rib_col, 1.2, true)
		elif extra == "solar_rib":
			var s_mid: Vector2 = (poly[0] + poly[1]) * 0.5
			var e_mid: Vector2 = (poly[2] + poly[3]) * 0.5
			draw_line(s_mid, e_mid, Color(0.918, 0.890, 0.812, 0.45 * alpha), 1.0, true)
		elif extra == "pod_window":
			var center: Vector2 = (poly[0] + poly[1] + poly[2] + poly[3]) * 0.25
			var s: float = 4.2 * float(p2[0]["p"])
			draw_rect(Rect2(center.x - s, center.y - s * 0.65, s * 2.0, s * 1.3), Color(0.180, 0.220, 0.247, alpha), true)
			var win_col: Color = TitleView.COLOR_CYAN if int(item["extra_val"]) > 0 else TitleView.COLOR_BRASS_LIGHT
			win_col.a *= alpha
			draw_rect(Rect2(center.x - s * 0.65, center.y - s * 0.25, s * 1.3, s * 0.5), win_col, true)

	func _render_flame(item: Dictionary, alpha: float) -> void:
		var ps: Dictionary = item["p_start"]
		var pm: Dictionary = item["p_mid"]
		var pe: Dictionary = item["p_end"]
		var v0: Vector2 = Vector2(float(ps["x"]), float(ps["y"]))
		var v1: Vector2 = Vector2(float(pm["x"]), float(pm["y"]))
		var v2: Vector2 = Vector2(float(pe["x"]), float(pe["y"]))
		var w_base: float = maxf(4.0, 15.0 * float(ps["p"]))
		draw_line(v0, v2, Color(0.235, 0.784, 0.784, 0.22 * alpha), w_base * 1.35, true)
		draw_line(v0, v1, Color(0.447, 1.0, 0.902, 0.72 * alpha), w_base * 0.95, true)
		draw_line(v0, v0.lerp(v1, 0.55), Color(0.92, 1.0, 0.99, 0.95 * alpha), w_base * 0.55, true)

	func _render_beam(item: Dictionary, alpha: float) -> void:
		var p0: Vector2 = Vector2(float(item["p0"]["x"]), float(item["p0"]["y"]))
		var p1: Vector2 = Vector2(float(item["p1"]["x"]), float(item["p1"]["y"]))
		var ink: Color = TitleView.COLOR_INK
		ink.a *= alpha
		var inner: Color = item["inner_col"]
		inner.a *= alpha
		draw_line(p0, p1, ink, float(item["outer_w"]), true)
		draw_line(p0, p1, inner, float(item["inner_w"]), true)

	func _render_antennas(item: Dictionary, alpha: float) -> void:
		var a1: Dictionary = item["a1"]
		var b1: Dictionary = item["b1"]
		var a2: Dictionary = item["a2"]
		var b2: Dictionary = item["b2"]
		var col: Color = TitleView.COLOR_INK
		col.a *= alpha
		var lw: float = maxf(1.8, 2.8 * float(a1["p"]))
		draw_line(Vector2(float(a1["x"]), float(a1["y"])), Vector2(float(b1["x"]), float(b1["y"])), col, lw, true)
		draw_line(Vector2(float(a2["x"]), float(a2["y"])), Vector2(float(b2["x"]), float(b2["y"])), col, lw, true)

	func _render_dish(item: Dictionary, alpha: float) -> void:
		var pb: Dictionary = item["p_base"]
		var pd: Dictionary = item["p_dish"]
		var v_base: Vector2 = Vector2(float(pb["x"]), float(pb["y"]))
		var v_dish: Vector2 = Vector2(float(pd["x"]), float(pd["y"]))
		var sc: float = float(pd["p"])
		var ink: Color = TitleView.COLOR_INK
		ink.a *= alpha
		var cream: Color = TitleView.COLOR_CREAM
		cream.a *= alpha
		draw_line(v_base, v_dish, ink, maxf(1.5, 2.2 * sc), true)
		draw_set_transform(v_dish, -0.5, Vector2(1.0, 0.64))
		draw_circle(Vector2.ZERO, 10.5 * sc, cream)
		draw_arc(Vector2.ZERO, 10.5 * sc, 0.0, TAU, 20, ink, maxf(1.4, 1.8 * sc), true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _draw_detached_pods() -> void:
		var detached_list: Array[Dictionary] = []
		for p: Dictionary in _pods:
			if bool(p["detached"]) and float(p["alpha"]) > 0.02:
				detached_list.append(p)
		detached_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["scale"]) < float(b["scale"])
		)

		var font: Font = ThemeDB.fallback_font
		for p: Dictionary in detached_list:
			var sc: float = float(p["scale"])
			var alpha: float = float(p["alpha"])
			var w: float = 135.0 * sc
			var h: float = 92.0 * sc

			draw_set_transform(Vector2(float(p["x"]), float(p["y"])), float(p["rot"]), Vector2.ONE)

			# 速度感尾迹线
			draw_line(
				Vector2(-w * 0.6, 0.0),
				Vector2(-w * 1.35, -h * 0.25),
				Color(0.447, 1.0, 0.902, 0.35 * alpha),
				maxf(1.5, 3.5 * sc),
				true
			)

			# 外阴影
			draw_rect(Rect2(-w * 0.5 + 5.0, -h * 0.5 + 6.0, w, h), Color(0.047, 0.063, 0.086, 0.45 * alpha), true)

			# 舱体主壳（奶油白手绘质感）
			var hull_rect: Rect2 = Rect2(-w * 0.5, -h * 0.5, w, h)
			draw_rect(hull_rect, Color(0.918, 0.890, 0.812, alpha), true)
			draw_rect(hull_rect, Color(0.141, 0.114, 0.094, alpha), false, maxf(1.8, 2.6 * sc))

			# 内部暗色终端屏幕
			var scr_rect: Rect2 = Rect2(-w * 0.40, -h * 0.32, w * 0.80, h * 0.58)
			draw_rect(scr_rect, Color(0.078, 0.106, 0.133, alpha), true)
			draw_rect(scr_rect, Color(0.141, 0.114, 0.094, alpha), false, maxf(1.4, 2.0 * sc))

			# 屏幕发光横条
			var bar_col: Color = TitleView.COLOR_CYAN if bool(p["is_featured"]) else TitleView.COLOR_BRASS
			bar_col.a *= alpha
			draw_rect(Rect2(-w * 0.33, -h * 0.20, w * 0.42, maxf(2.0, 4.0 * sc)), bar_col, true)
			draw_rect(Rect2(-w * 0.33, -h * 0.04, w * 0.62, maxf(1.5, 3.0 * sc)), Color(0.898, 0.796, 0.604, 0.70 * alpha), true)

			if sc > 0.55:
				var fsize: int = maxi(9, int(round(11.0 * sc)))
				draw_string(font, Vector2(-w * 0.40, -h * 0.36), str(p["id"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.141, 0.114, 0.094, alpha))

			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _spawn_burst(x: float, y: float, count: int, color_a: Color, color_b: Color, speed: float = 3.5) -> void:
		for _i: int in range(count):
			var a: float = _rng.randf() * TAU
			var v: float = (0.4 + _rng.randf() * 0.9) * speed
			_particles.append({
				"x": x,
				"y": y,
				"vx": cos(a) * v,
				"vy": sin(a) * v,
				"life": 0.45 + _rng.randf() * 0.45,
				"max_life": 0.90,
				"r": 1.8 + _rng.randf() * 3.2,
				"color": color_a if _rng.randf() > 0.45 else color_b,
			})

	func _update_particles(dt: float) -> void:
		for i: int in range(_particles.size() - 1, -1, -1):
			var p: Dictionary = _particles[i]
			var life: float = float(p["life"]) - dt
			if life <= 0.0:
				_particles.remove_at(i)
				continue
			p["life"] = life
			p["x"] = float(p["x"]) + float(p["vx"]) * (dt * 60.0)
			p["y"] = float(p["y"]) + float(p["vy"]) * (dt * 60.0)
			p["vx"] = float(p["vx"]) * 0.96
			p["vy"] = float(p["vy"]) * 0.96

	func _draw_particles() -> void:
		for p: Dictionary in _particles:
			var alpha: float = clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
			var col: Color = p["color"]
			col.a = alpha
			draw_circle(Vector2(float(p["x"]), float(p["y"])), float(p["r"]) * alpha, col)
