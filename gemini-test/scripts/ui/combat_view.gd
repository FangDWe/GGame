class_name CombatView
extends Control

signal ult_cast_requested(target_enemy_idx: int)
signal ult_window_skipped()

var engine: CombatEngine = null
var vfx_layer: CombatVfxLayer = null
var selected_target_idx: int = 0
var _weaken_summary_text: String = ""

# 顶部 UI
var _title_label: Label = null
var _turn_label: Label = null
var _pile_label: Label = null
var _event_panel: PanelContainer = null
var _event_label: Label = null
var _speed_button: Button = null
var _skip_vfx_button: Button = null

# 中部左侧：玩家状态区
var _player_panel: PanelContainer = null
var _player_hp_bar: ProgressBar = null
var _player_hp_label: Label = null
var _player_block_label: Label = null
var _player_status_box: HFlowContainer = null
var _player_engines_box: HFlowContainer = null
var _energy_label: Label = null
var _ult_bar: ProgressBar = null
var _ult_label: Label = null
var _ult_button: Button = null

# 中部右侧：敌方区域
var _enemy_area_panel: PanelContainer = null
var _enemies_container: HBoxContainer = null
var _target_hint_label: Label = null
var _enemy_card_controls: Dictionary = {} # int -> Control
var _last_enemy_centers: Dictionary = {} # int -> Vector2

# 底部：手牌区 + 日志 + 结束回合
var _hand_panel: PanelContainer = null
var _hand_container: HBoxContainer = null
var _log_label: RichTextLabel = null
var _end_turn_button: Button = null

# 回合外大招响应横幅
var _ult_window_backdrop: ColorRect = null
var _ult_window_info_label: Label = null
var _ult_window_target_label: Label = null
var _ult_window_switch_target_btn: Button = null
var _ult_window_cast_btn: Button = null
var _ult_window_skip_btn: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()
	if engine != null:
		refresh()


func bind_engine(combat_engine: CombatEngine, weaken_summary: String = "") -> void:
	if engine != null:
		if engine.state_changed.is_connected(_on_engine_state_changed):
			engine.state_changed.disconnect(_on_engine_state_changed)
		if engine.log_added.is_connected(_on_engine_log_added):
			engine.log_added.disconnect(_on_engine_log_added)
		if engine.ult_window_changed.is_connected(_on_ult_window_changed):
			engine.ult_window_changed.disconnect(_on_ult_window_changed)
		if engine.action_event.is_connected(_on_engine_action_event):
			engine.action_event.disconnect(_on_engine_action_event)

	engine = combat_engine
	_weaken_summary_text = weaken_summary
	selected_target_idx = 0
	_enemy_card_controls.clear()
	_last_enemy_centers.clear()

	if vfx_layer != null:
		vfx_layer.clear_queue()

	if engine != null:
		engine.state_changed.connect(_on_engine_state_changed)
		engine.log_added.connect(_on_engine_log_added)
		engine.ult_window_changed.connect(_on_ult_window_changed)
		engine.action_event.connect(_on_engine_action_event)

	if is_inside_tree():
		_hide_ult_window()
		refresh()


func skip_vfx() -> void:
	if vfx_layer != null:
		vfx_layer.skip_all()
	_update_input_lock_visuals()


func _is_input_locked_by_vfx() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	return vfx_layer != null and vfx_layer.is_playing()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.08, 0.09, 0.13)
	add_child(bg)

	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_vbox.offset_left = 14.0
	root_vbox.offset_top = 10.0
	root_vbox.offset_right = -14.0
	root_vbox.offset_bottom = -10.0
	root_vbox.add_theme_constant_override("separation", 10)
	add_child(root_vbox)

	# 1. 顶部横栏（标题 + 事件横幅 + 动画倍速/跳过按钮）
	var top_panel := _make_panel(Color(0.12, 0.14, 0.21), Color(0.28, 0.34, 0.48), 2, 8)
	top_panel.custom_minimum_size = Vector2(0.0, 68.0)
	root_vbox.add_child(top_panel)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 12)
	top_panel.add_child(top_hbox)

	var left_title_box := VBoxContainer.new()
	left_title_box.custom_minimum_size = Vector2(280.0, 0.0)
	top_hbox.add_child(left_title_box)

	_title_label = Label.new()
	_title_label.text = "战斗中"
	_title_label.add_theme_font_size_override("font_size", 19)
	_title_label.add_theme_color_override("font_color", Color(0.98, 0.96, 0.90))
	left_title_box.add_child(_title_label)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 12)
	left_title_box.add_child(sub_row)

	_turn_label = Label.new()
	_turn_label.text = "第 1 回合"
	_turn_label.add_theme_font_size_override("font_size", 13)
	_turn_label.add_theme_color_override("font_color", Color(0.55, 0.90, 1.0))
	sub_row.add_child(_turn_label)

	_pile_label = Label.new()
	_pile_label.text = "抽牌: 0 | 弃牌: 0 | 消耗: 0"
	_pile_label.add_theme_font_size_override("font_size", 12)
	_pile_label.add_theme_color_override("font_color", Color(0.76, 0.80, 0.88))
	sub_row.add_child(_pile_label)

	_event_panel = _make_panel(Color(0.18, 0.20, 0.28), Color(0.36, 0.40, 0.52), 2, 8)
	_event_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(_event_panel)

	_event_label = Label.new()
	_event_label.text = "战场事件：无"
	_event_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_event_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_event_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_event_label.add_theme_font_size_override("font_size", 14)
	_event_panel.add_child(_event_label)

	# 右上角动画控制区（倍速切换 + 跳过动画）
	var vfx_ctrl_row := HBoxContainer.new()
	vfx_ctrl_row.add_theme_constant_override("separation", 8)
	top_hbox.add_child(vfx_ctrl_row)

	_speed_button = Button.new()
	_speed_button.name = "AnimSpeedButton"
	_speed_button.text = "⚡ 速度: 1x"
	_speed_button.custom_minimum_size = Vector2(106.0, 44.0)
	_speed_button.add_theme_font_size_override("font_size", 13)
	_speed_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_button(_speed_button, Color(0.18, 0.26, 0.38), Color(0.24, 0.36, 0.52), Color(0.14, 0.20, 0.30), Color(0.45, 0.78, 0.98), 2, Color.WHITE)
	_speed_button.pressed.connect(_on_toggle_speed_pressed)
	vfx_ctrl_row.add_child(_speed_button)

	_skip_vfx_button = Button.new()
	_skip_vfx_button.name = "SkipVfxButton"
	_skip_vfx_button.text = "⏭ 跳过动画"
	_skip_vfx_button.custom_minimum_size = Vector2(102.0, 44.0)
	_skip_vfx_button.add_theme_font_size_override("font_size", 13)
	_skip_vfx_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_button(_skip_vfx_button, Color(0.28, 0.24, 0.36), Color(0.38, 0.32, 0.48), Color(0.20, 0.18, 0.26), Color(0.70, 0.58, 0.88), 2, Color.WHITE)
	_skip_vfx_button.pressed.connect(skip_vfx)
	vfx_ctrl_row.add_child(_skip_vfx_button)

	# 2. 中部战斗舞台（左玩家，右敌方）
	var middle_hbox := HBoxContainer.new()
	middle_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle_hbox.add_theme_constant_override("separation", 14)
	root_vbox.add_child(middle_hbox)

	# 左侧玩家卡片
	_player_panel = _make_panel(Color(0.12, 0.16, 0.24), Color(0.32, 0.58, 0.88), 2, 10)
	_player_panel.custom_minimum_size = Vector2(345.0, 0.0)
	middle_hbox.add_child(_player_panel)

	var p_vbox := VBoxContainer.new()
	p_vbox.add_theme_constant_override("separation", 6)
	_player_panel.add_child(p_vbox)

	var p_header := HBoxContainer.new()
	p_vbox.add_child(p_header)

	var p_name := Label.new()
	p_name.text = "元素行者（玩家）"
	p_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_name.add_theme_font_size_override("font_size", 17)
	p_name.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	p_header.add_child(p_name)

	_player_block_label = Label.new()
	_player_block_label.text = "🛡 护甲: 0"
	_player_block_label.add_theme_font_size_override("font_size", 15)
	_player_block_label.add_theme_color_override("font_color", Color(0.42, 0.84, 1.0))
	p_header.add_child(_player_block_label)

	_player_hp_bar = _make_bar(Color(0.84, 0.24, 0.28), Color(0.18, 0.12, 0.15), 20.0)
	p_vbox.add_child(_player_hp_bar)

	_player_hp_label = Label.new()
	_player_hp_label.text = "HP: 60 / 60"
	_player_hp_label.add_theme_font_size_override("font_size", 13)
	_player_hp_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.84))
	p_vbox.add_child(_player_hp_label)

	var status_title := Label.new()
	status_title.text = "当前异常状态："
	status_title.add_theme_font_size_override("font_size", 12)
	status_title.add_theme_color_override("font_color", Color(0.72, 0.78, 0.88))
	p_vbox.add_child(status_title)

	_player_status_box = HFlowContainer.new()
	_player_status_box.custom_minimum_size = Vector2(0.0, 28.0)
	_player_status_box.add_theme_constant_override("h_separation", 5)
	_player_status_box.add_theme_constant_override("v_separation", 4)
	p_vbox.add_child(_player_status_box)

	var engine_title := Label.new()
	engine_title.text = "已激活属性引擎："
	engine_title.add_theme_font_size_override("font_size", 12)
	engine_title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.48))
	p_vbox.add_child(engine_title)

	_player_engines_box = HFlowContainer.new()
	_player_engines_box.custom_minimum_size = Vector2(0.0, 32.0)
	_player_engines_box.add_theme_constant_override("h_separation", 5)
	_player_engines_box.add_theme_constant_override("v_separation", 4)
	p_vbox.add_child(_player_engines_box)

	var sep := HSeparator.new()
	p_vbox.add_child(sep)

	# 能量球与职业大招区
	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 10)
	p_vbox.add_child(res_row)

	var energy_panel := _make_panel(Color(0.24, 0.19, 0.08), Color(1.0, 0.78, 0.24), 2, 10)
	energy_panel.custom_minimum_size = Vector2(108.0, 52.0)
	res_row.add_child(energy_panel)

	_energy_label = Label.new()
	_energy_label.text = "⚡ 能量\n3 / 3"
	_energy_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_energy_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_energy_label.add_theme_font_size_override("font_size", 15)
	_energy_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.42))
	energy_panel.add_child(_energy_label)

	var ult_info_vbox := VBoxContainer.new()
	ult_info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ult_info_vbox.add_theme_constant_override("separation", 3)
	res_row.add_child(ult_info_vbox)

	_ult_label = Label.new()
	_ult_label.text = "★ 职业大招充能: 0 / 5"
	_ult_label.add_theme_font_size_override("font_size", 13)
	_ult_label.add_theme_color_override("font_color", Color(0.55, 0.92, 1.0))
	ult_info_vbox.add_child(_ult_label)

	_ult_bar = _make_bar(Color(0.22, 0.80, 0.96), Color(0.11, 0.18, 0.24), 16.0)
	ult_info_vbox.add_child(_ult_bar)

	var ult_rule := Label.new()
	ult_rule.text = "属性攻/异常充能，满 5 可回合内外释放"
	ult_rule.add_theme_font_size_override("font_size", 11)
	ult_rule.add_theme_color_override("font_color", Color(0.66, 0.76, 0.86))
	ult_info_vbox.add_child(ult_rule)

	_ult_button = Button.new()
	_ult_button.name = "UltimateButton"
	_ult_button.text = "★ 释放职业大招（+12甲 / 10水伤+冻结）"
	_ult_button.custom_minimum_size = Vector2(0.0, 40.0)
	_ult_button.add_theme_font_size_override("font_size", 13)
	_ult_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_ult_button.pressed.connect(_on_ult_button_pressed)
	p_vbox.add_child(_ult_button)

	# 右侧敌方区域
	_enemy_area_panel = _make_panel(Color(0.11, 0.12, 0.17), Color(0.36, 0.24, 0.30), 2, 10)
	_enemy_area_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle_hbox.add_child(_enemy_area_panel)

	var e_vbox := VBoxContainer.new()
	e_vbox.add_theme_constant_override("separation", 6)
	_enemy_area_panel.add_child(e_vbox)

	_target_hint_label = Label.new()
	_target_hint_label.text = "敌方阵营（点击敌方卡片切换目标；水/火计数满槽自动触发冻结/2层燃烧）"
	_target_hint_label.add_theme_font_size_override("font_size", 13)
	_target_hint_label.add_theme_color_override("font_color", Color(0.95, 0.76, 0.76))
	e_vbox.add_child(_target_hint_label)

	var enemy_scroll := ScrollContainer.new()
	enemy_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	enemy_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e_vbox.add_child(enemy_scroll)

	_enemies_container = HBoxContainer.new()
	_enemies_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_enemies_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_enemies_container.alignment = BoxContainer.ALIGNMENT_CENTER
	_enemies_container.add_theme_constant_override("separation", 14)
	enemy_scroll.add_child(_enemies_container)

	# 3. 底部：手牌区 + 紧凑战斗日志 + 结束回合按钮
	var bottom_hbox := HBoxContainer.new()
	bottom_hbox.custom_minimum_size = Vector2(0.0, 248.0)
	bottom_hbox.add_theme_constant_override("separation", 12)
	root_vbox.add_child(bottom_hbox)

	_hand_panel = _make_panel(Color(0.10, 0.12, 0.17), Color(0.28, 0.33, 0.45), 2, 10)
	_hand_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_hbox.add_child(_hand_panel)

	var hand_vbox := VBoxContainer.new()
	hand_vbox.add_theme_constant_override("separation", 6)
	_hand_panel.add_child(hand_vbox)

	var hand_title := Label.new()
	hand_title.text = "手牌区（水=计数冻结 / 火=计数&直燃 / 木=不衰减中毒核爆 / 物理=多段流血连击）"
	hand_title.add_theme_font_size_override("font_size", 13)
	hand_title.add_theme_color_override("font_color", Color(0.76, 0.84, 0.96))
	hand_vbox.add_child(hand_title)

	var hand_scroll := ScrollContainer.new()
	hand_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hand_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_vbox.add_child(hand_scroll)

	_hand_container = HBoxContainer.new()
	_hand_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hand_container.add_theme_constant_override("separation", 10)
	hand_scroll.add_child(_hand_container)

	# 右下角日志 + 结束回合
	var right_ctrl_vbox := VBoxContainer.new()
	right_ctrl_vbox.custom_minimum_size = Vector2(315.0, 0.0)
	right_ctrl_vbox.add_theme_constant_override("separation", 8)
	bottom_hbox.add_child(right_ctrl_vbox)

	var log_panel := _make_panel(Color(0.09, 0.10, 0.15), Color(0.26, 0.30, 0.42), 2, 8)
	log_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_ctrl_vbox.add_child(log_panel)

	var log_vbox := VBoxContainer.new()
	log_panel.add_child(log_vbox)

	var log_title := Label.new()
	log_title.text = "战斗日志"
	log_title.add_theme_font_size_override("font_size", 13)
	log_title.add_theme_color_override("font_color", Color(0.78, 0.82, 0.90))
	log_vbox.add_child(log_title)

	_log_label = RichTextLabel.new()
	_log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_label.scroll_following = true
	_log_label.bbcode_enabled = false
	_log_label.add_theme_font_size_override("normal_font_size", 12)
	_log_label.add_theme_color_override("default_color", Color(0.86, 0.89, 0.95))
	log_vbox.add_child(_log_label)

	_end_turn_button = Button.new()
	_end_turn_button.name = "EndTurnButton"
	_end_turn_button.text = "结束回合 ▶"
	_end_turn_button.custom_minimum_size = Vector2(0.0, 48.0)
	_end_turn_button.add_theme_font_size_override("font_size", 18)
	_end_turn_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_end_turn_button.pressed.connect(_on_end_turn_pressed)
	_style_button(_end_turn_button, Color(0.72, 0.42, 0.12), Color(0.86, 0.52, 0.16), Color(0.56, 0.32, 0.08), Color(1.0, 0.82, 0.36), 2, Color.WHITE)
	right_ctrl_vbox.add_child(_end_turn_button)

	# 4. 回合外大招响应横幅（居中弹窗层）
	_build_ult_window_overlay()

	# 5. 战斗中间动画覆盖层（CombatVfxLayer，MOUSE_FILTER_IGNORE 不挡交互）
	vfx_layer = CombatVfxLayer.new()
	vfx_layer.name = "CombatVfxLayer"
	add_child(vfx_layer)
	vfx_layer.bind_anchors({
		"get_player_center": _vfx_get_player_center,
		"get_enemy_center": _vfx_get_enemy_center,
		"get_hand_center": _vfx_get_hand_center,
		"get_player_control": _vfx_get_player_control,
		"get_enemy_control": _vfx_get_enemy_control,
	})
	vfx_layer.step_applied.connect(_on_vfx_step_applied)
	vfx_layer.queue_finished.connect(_on_vfx_queue_finished)


func _build_ult_window_overlay() -> void:
	_ult_window_backdrop = ColorRect.new()
	_ult_window_backdrop.name = "UltWindowOverlay"
	_ult_window_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ult_window_backdrop.color = Color(0.02, 0.04, 0.08, 0.62)
	_ult_window_backdrop.visible = false
	add_child(_ult_window_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ult_window_backdrop.add_child(center)

	var banner := _make_panel(Color(0.10, 0.16, 0.26, 0.98), Color(0.32, 0.94, 1.0), 4, 14)
	banner.custom_minimum_size = Vector2(680.0, 235.0)
	center.add_child(banner)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 12)
	banner.add_child(vbox)

	var headline := Label.new()
	headline.text = "⚡ 回合外反制窗口！敌方即将行动"
	headline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	headline.add_theme_font_size_override("font_size", 24)
	headline.add_theme_color_override("font_color", Color(1.0, 0.88, 0.28))
	vbox.add_child(headline)

	_ult_window_info_label = Label.new()
	_ult_window_info_label.text = "职业大招已就绪！可在敌方攻击前获得 +12 护甲并冻结目标敌人。"
	_ult_window_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ult_window_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ult_window_info_label.add_theme_font_size_override("font_size", 15)
	_ult_window_info_label.add_theme_color_override("font_color", Color(0.90, 0.96, 1.0))
	vbox.add_child(_ult_window_info_label)

	var target_row := HBoxContainer.new()
	target_row.alignment = BoxContainer.ALIGNMENT_CENTER
	target_row.add_theme_constant_override("separation", 12)
	vbox.add_child(target_row)

	_ult_window_target_label = Label.new()
	_ult_window_target_label.text = "当前反制目标：—"
	_ult_window_target_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ult_window_target_label.add_theme_font_size_override("font_size", 14)
	_ult_window_target_label.add_theme_color_override("font_color", Color(0.55, 0.96, 0.82))
	target_row.add_child(_ult_window_target_label)

	_ult_window_switch_target_btn = Button.new()
	_ult_window_switch_target_btn.text = "切换目标"
	_ult_window_switch_target_btn.custom_minimum_size = Vector2(96.0, 28.0)
	_ult_window_switch_target_btn.add_theme_font_size_override("font_size", 12)
	_ult_window_switch_target_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_button(_ult_window_switch_target_btn, Color(0.22, 0.28, 0.40), Color(0.30, 0.38, 0.54), Color(0.16, 0.20, 0.30), Color(0.52, 0.72, 0.96), 1, Color.WHITE)
	_ult_window_switch_target_btn.pressed.connect(_on_switch_ult_target_pressed)
	target_row.add_child(_ult_window_switch_target_btn)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 20)
	vbox.add_child(btn_row)

	_ult_window_cast_btn = Button.new()
	_ult_window_cast_btn.name = "UltWindowCastButton"
	_ult_window_cast_btn.text = "【立刻回合外释放大招】"
	_ult_window_cast_btn.custom_minimum_size = Vector2(270.0, 52.0)
	_ult_window_cast_btn.add_theme_font_size_override("font_size", 16)
	_ult_window_cast_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_button(_ult_window_cast_btn, Color(0.12, 0.56, 0.78), Color(0.18, 0.70, 0.92), Color(0.08, 0.42, 0.62), Color(0.65, 0.96, 1.0), 3, Color.WHITE)
	_ult_window_cast_btn.pressed.connect(_on_ult_window_cast_pressed)
	btn_row.add_child(_ult_window_cast_btn)

	_ult_window_skip_btn = Button.new()
	_ult_window_skip_btn.name = "UltWindowSkipButton"
	_ult_window_skip_btn.text = "【跳过，继续敌方回合】"
	_ult_window_skip_btn.custom_minimum_size = Vector2(240.0, 52.0)
	_ult_window_skip_btn.add_theme_font_size_override("font_size", 16)
	_ult_window_skip_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_button(_ult_window_skip_btn, Color(0.28, 0.30, 0.38), Color(0.38, 0.40, 0.50), Color(0.20, 0.22, 0.28), Color(0.58, 0.62, 0.74), 2, Color(0.92, 0.94, 0.98))
	_ult_window_skip_btn.pressed.connect(_on_ult_window_skip_pressed)
	btn_row.add_child(_ult_window_skip_btn)


# === VFX 锚点回调 ===
func _vfx_get_player_center() -> Vector2:
	if _player_panel != null and is_instance_valid(_player_panel):
		var rect: Rect2 = _player_panel.get_global_rect()
		if rect.size.x > 1.0:
			return rect.get_center() - global_position
	return Vector2(size.x * 0.16, size.y * 0.40)


func _vfx_get_enemy_center(enemy_idx: int) -> Vector2:
	if _enemy_card_controls.has(enemy_idx):
		var ctrl: Control = _enemy_card_controls[enemy_idx]
		if ctrl != null and is_instance_valid(ctrl):
			var rect: Rect2 = ctrl.get_global_rect()
			if rect.size.x > 1.0:
				var c: Vector2 = rect.get_center() - global_position
				_last_enemy_centers[enemy_idx] = c
				return c
	if _last_enemy_centers.has(enemy_idx):
		return _last_enemy_centers[enemy_idx]
	if _enemy_area_panel != null and is_instance_valid(_enemy_area_panel):
		var area_rect: Rect2 = _enemy_area_panel.get_global_rect()
		if area_rect.size.x > 1.0:
			return area_rect.get_center() - global_position
	return Vector2(size.x * 0.66, size.y * 0.38)


func _vfx_get_hand_center() -> Vector2:
	if _hand_panel != null and is_instance_valid(_hand_panel):
		var rect: Rect2 = _hand_panel.get_global_rect()
		if rect.size.x > 1.0:
			return rect.get_center() - global_position
	return Vector2(size.x * 0.40, size.y * 0.84)


func _vfx_get_player_control() -> Control:
	if _player_panel != null and is_instance_valid(_player_panel):
		return _player_panel
	return null


func _vfx_get_enemy_control(enemy_idx: int) -> Control:
	if _enemy_card_controls.has(enemy_idx):
		var ctrl: Control = _enemy_card_controls[enemy_idx]
		if ctrl != null and is_instance_valid(ctrl):
			return ctrl
	return null


func _on_engine_action_event(evt: Dictionary) -> void:
	if vfx_layer == null or not is_inside_tree():
		return
	vfx_layer.enqueue_event(evt)
	_update_input_lock_visuals()


func _on_vfx_step_applied(_evt: Dictionary) -> void:
	_refresh_log()


func _on_vfx_queue_finished() -> void:
	_update_input_lock_visuals()
	refresh()


func _on_toggle_speed_pressed() -> void:
	if vfx_layer == null:
		return
	if vfx_layer.speed_scale < 1.5:
		vfx_layer.speed_scale = 2.0
		_speed_button.text = "⚡ 速度: 2x"
	else:
		vfx_layer.speed_scale = 1.0
		_speed_button.text = "⚡ 速度: 1x"


func _update_input_lock_visuals() -> void:
	if engine == null or not is_inside_tree():
		return
	var locked: bool = _is_input_locked_by_vfx()
	if _end_turn_button != null:
		_end_turn_button.disabled = locked or (engine.phase != "PLAYER_TURN")
	if _ult_button != null:
		_ult_button.disabled = locked or (not engine.can_cast_ultimate())


func _on_engine_state_changed() -> void:
	refresh()


func _on_engine_log_added(_msg: String) -> void:
	_refresh_log()


func _on_ult_window_changed(active: bool, info_text: String) -> void:
	if active:
		_ensure_valid_target()
		_ult_window_backdrop.visible = true
		if info_text.is_empty():
			_ult_window_info_label.text = "大招已就绪！点击立刻回合外反制：+12 护甲，并对目标造成 10 点水伤 + 1 层冻结。"
		else:
			_ult_window_info_label.text = info_text
		_update_ult_window_target_text()
	else:
		_hide_ult_window()
	refresh()


func _hide_ult_window() -> void:
	if _ult_window_backdrop != null:
		_ult_window_backdrop.visible = false


func _ensure_valid_target() -> void:
	if engine == null or engine.enemies.is_empty():
		selected_target_idx = 0
		return
	if selected_target_idx >= 0 and selected_target_idx < engine.enemies.size():
		if engine.enemies[selected_target_idx].is_alive():
			return
	for i: int in range(engine.enemies.size()):
		if engine.enemies[i].is_alive():
			selected_target_idx = i
			return
	selected_target_idx = 0


func _update_ult_window_target_text() -> void:
	if engine == null or selected_target_idx < 0 or selected_target_idx >= engine.enemies.size():
		_ult_window_target_label.text = "当前反制目标：无"
		if _ult_window_switch_target_btn != null:
			_ult_window_switch_target_btn.visible = false
		return
	var target: CombatUnit = engine.enemies[selected_target_idx]
	_ult_window_target_label.text = "当前反制目标：%s（HP %d/%d · %s）" % [
		target.unit_name,
		target.hp,
		target.max_hp,
		engine.get_effective_intent_text(target),
	]
	if _ult_window_switch_target_btn != null:
		_ult_window_switch_target_btn.visible = engine.get_alive_enemy_count() > 1


func _on_switch_ult_target_pressed() -> void:
	if engine == null or engine.enemies.is_empty():
		return
	var count: int = engine.enemies.size()
	for offset: int in range(1, count + 1):
		var cand: int = (selected_target_idx + offset) % count
		if engine.enemies[cand].is_alive():
			selected_target_idx = cand
			break
	refresh()


func refresh() -> void:
	if engine == null or not is_inside_tree():
		return

	_ensure_valid_target()

	# 顶部信息
	_title_label.text = engine.encounter_title
	_turn_label.text = "第 %d 回合 · %s" % [engine.turn_number, _phase_label(engine.phase)]
	_pile_label.text = "抽牌: %d | 弃牌: %d | 消耗: %d | 每回抽 %d" % [
		engine.draw_pile.size(),
		engine.discard_pile.size(),
		engine.exhaust_pile.size(),
		engine.turn_draw_count,
	]

	# 动态事件横幅
	if engine.battle_event == GameEnums.BattleEvent.CORRUPTION:
		_set_panel_colors(_event_panel, Color(0.36, 0.10, 0.24), Color(0.95, 0.34, 0.56))
		_event_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.94))
		var txt: String = "☠ 【腐化事件】敌人阵亡后将生成腐化僵尸继续战斗！"
		if not _weaken_summary_text.is_empty():
			txt += "\n" + _weaken_summary_text
		_event_label.text = txt
	else:
		_set_panel_colors(_event_panel, Color(0.14, 0.20, 0.26), Color(0.32, 0.48, 0.62))
		_event_label.add_theme_color_override("font_color", Color(0.84, 0.94, 1.0))
		if not _weaken_summary_text.is_empty():
			_event_label.text = "✨ %s" % _weaken_summary_text
		else:
			_event_label.text = "战场事件：%s" % GameEnums.event_name(engine.battle_event)

	# 玩家区
	if engine.player != null:
		_player_hp_bar.max_value = maxf(1.0, float(engine.player.max_hp))
		_player_hp_bar.value = float(engine.player.hp)
		_player_hp_label.text = "HP: %d / %d" % [engine.player.hp, engine.player.max_hp]
		_player_block_label.text = "🛡 护甲: %d" % engine.player.block
		_populate_status_tags(_player_status_box, engine.player)

	_populate_active_engines()

	_energy_label.text = "⚡ 能量\n%d / %d" % [engine.energy, engine.max_energy]
	_ult_bar.max_value = maxf(1.0, float(engine.ult_max))
	_ult_bar.value = float(engine.ult_charge)
	_ult_label.text = "★ 职业大招充能: %d / %d" % [engine.ult_charge, engine.ult_max]

	var locked: bool = _is_input_locked_by_vfx()
	var can_ult: bool = engine.can_cast_ultimate() and not locked
	_ult_button.disabled = not can_ult
	if can_ult:
		_style_button(_ult_button, Color(0.10, 0.56, 0.80), Color(0.16, 0.68, 0.94), Color(0.08, 0.42, 0.62), Color(0.65, 0.98, 1.0), 3, Color.WHITE)
	else:
		_style_button(_ult_button, Color(0.18, 0.21, 0.28), Color(0.18, 0.21, 0.28), Color(0.18, 0.21, 0.28), Color(0.32, 0.36, 0.46), 1, Color(0.56, 0.62, 0.72))

	# 敌方区
	_rebuild_enemies()

	# 手牌区
	_rebuild_hand()

	# 结束回合按钮
	_end_turn_button.disabled = locked or (engine.phase != "PLAYER_TURN")

	# 同步回合外窗口可见性
	if engine.phase == "ENEMY_ULT_WINDOW":
		_ult_window_backdrop.visible = true
		_update_ult_window_target_text()
	else:
		_ult_window_backdrop.visible = false

	_refresh_log()


func _populate_active_engines() -> void:
	for child: Node in _player_engines_box.get_children():
		child.queue_free()

	var engine_ids: Array[String] = engine.get_active_engine_ids()
	var has_temp_buff: bool = engine.next_attack_double or engine.fire_double_this_turn or engine.player_flat_dr > 0
	if engine_ids.is_empty() and not has_temp_buff:
		var none_lbl := Label.new()
		none_lbl.text = "无（打出属性引擎卡或临时增益卡激活）"
		none_lbl.add_theme_font_size_override("font_size", 11)
		none_lbl.add_theme_color_override("font_color", Color(0.50, 0.55, 0.64))
		_player_engines_box.add_child(none_lbl)
		return

	# 本回合临时增益标签（蓄力倍击 / 炽焰增幅 / 树皮护佑）
	if engine.next_attack_double:
		var buff_pill := _make_panel(Color(0.45, 0.34, 0.08), Color(1.0, 0.86, 0.28), 1, 5)
		var b_lbl := Label.new()
		b_lbl.text = "⚡下次攻×2"
		b_lbl.add_theme_font_size_override("font_size", 11)
		b_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.72))
		buff_pill.add_child(b_lbl)
		_player_engines_box.add_child(buff_pill)

	if engine.fire_double_this_turn:
		var fire_pill := _make_panel(Color(0.48, 0.16, 0.10), Color(1.0, 0.48, 0.22), 1, 5)
		var f_lbl := Label.new()
		f_lbl.text = "🔥火/燃×2"
		f_lbl.add_theme_font_size_override("font_size", 11)
		f_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.76))
		fire_pill.add_child(f_lbl)
		_player_engines_box.add_child(fire_pill)

	if engine.player_flat_dr > 0:
		var dr_pill := _make_panel(Color(0.12, 0.36, 0.20), Color(0.38, 0.92, 0.56), 1, 5)
		var d_lbl := Label.new()
		d_lbl.text = "🌿受击-%d" % engine.player_flat_dr
		d_lbl.add_theme_font_size_override("font_size", 11)
		d_lbl.add_theme_color_override("font_color", Color(0.86, 1.0, 0.90))
		dr_pill.add_child(d_lbl)
		_player_engines_box.add_child(dr_pill)

	for eid: String in engine_ids:
		var col: Color = _engine_badge_color(eid)
		var pill := _make_panel(col.darkened(0.45), col, 1, 5)
		var lbl := Label.new()
		var suffix: String = ""
		if eid == "physical_draw":
			suffix = " %d/4" % (engine.physical_bleed_counter % 4)
		lbl.text = "%s%s%s" % [_engine_icon(eid), GameEnums.engine_name(eid), suffix]
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color.WHITE)
		pill.add_child(lbl)
		_player_engines_box.add_child(pill)


func _engine_badge_color(engine_id: String) -> Color:
	if engine_id.begins_with("water"):
		return GameEnums.element_color(GameEnums.Element.WATER)
	if engine_id.begins_with("fire"):
		return GameEnums.element_color(GameEnums.Element.FIRE)
	if engine_id.begins_with("wood"):
		return GameEnums.element_color(GameEnums.Element.WOOD)
	if engine_id.begins_with("physical"):
		return GameEnums.element_color(GameEnums.Element.PHYSICAL)
	return Color(0.75, 0.78, 0.85)


func _engine_icon(engine_id: String) -> String:
	if engine_id.begins_with("water"):
		return "💧"
	if engine_id.begins_with("fire"):
		return "🔥"
	if engine_id.begins_with("wood"):
		return "🌿"
	if engine_id.begins_with("physical"):
		return "🩸"
	return "★"


func _rebuild_enemies() -> void:
	# 缓存旧敌方卡片中心点，保证阵亡/冻结转移/腐化动画仍能精准定位
	for key: Variant in _enemy_card_controls.keys():
		var old_idx: int = int(key)
		var old_ctrl: Control = _enemy_card_controls[old_idx]
		if old_ctrl != null and is_instance_valid(old_ctrl):
			var rect: Rect2 = old_ctrl.get_global_rect()
			if rect.size.x > 1.0:
				_last_enemy_centers[old_idx] = rect.get_center() - global_position

	for child: Node in _enemies_container.get_children():
		child.queue_free()
	_enemy_card_controls.clear()

	var alive_count: int = 0
	for i: int in range(engine.enemies.size()):
		var enemy: CombatUnit = engine.enemies[i]
		if not enemy.is_alive():
			continue
		alive_count += 1
		var card := _create_enemy_card(enemy, i)
		_enemies_container.add_child(card)
		_enemy_card_controls[i] = card

	if alive_count == 0:
		var done_lbl := Label.new()
		done_lbl.text = "敌方已全灭！"
		done_lbl.add_theme_font_size_override("font_size", 22)
		done_lbl.add_theme_color_override("font_color", Color(0.45, 0.98, 0.70))
		_enemies_container.add_child(done_lbl)


func _create_enemy_card(enemy: CombatUnit, idx: int) -> Control:
	var is_selected: bool = (idx == selected_target_idx)
	var border_col: Color = Color(1.0, 0.80, 0.22) if is_selected else Color(0.42, 0.30, 0.36)
	var bg_col: Color = Color(0.22, 0.14, 0.18) if is_selected else Color(0.15, 0.14, 0.20)
	if enemy.enemy_data != null and enemy.enemy_data.is_zombie:
		bg_col = Color(0.16, 0.22, 0.14) if not is_selected else Color(0.22, 0.30, 0.18)

	var panel := _make_panel(bg_col, border_col, 3 if is_selected else 2, 10)
	panel.custom_minimum_size = Vector2(246.0, 265.0)
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var captured_idx: int = idx
	panel.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				selected_target_idx = captured_idx
				refresh()
	)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	panel.add_child(vbox)

	# 顶部明牌意图栏
	var intent: Dictionary = enemy.current_intent
	var intent_type: int = int(intent.get("type", GameEnums.EnemyIntentType.ATTACK))
	var intent_bg := Color(0.42, 0.14, 0.16)
	var intent_border := Color(0.86, 0.86, 0.92, 0.6)
	var intent_prefix: String = ""
	if intent_type == GameEnums.EnemyIntentType.DEFEND:
		intent_bg = Color(0.14, 0.30, 0.44)
	elif intent_type == GameEnums.EnemyIntentType.BUFF:
		intent_bg = Color(0.36, 0.28, 0.12)
	elif intent_type == GameEnums.EnemyIntentType.DEBUFF:
		intent_bg = Color(0.36, 0.14, 0.42)
	elif intent_type == GameEnums.EnemyIntentType.SUMMON:
		intent_bg = Color(0.44, 0.30, 0.08)
		intent_border = Color(1.0, 0.84, 0.32)
		intent_prefix = "👑 "

	var intent_panel := _make_panel(intent_bg, intent_border, 1, 6)
	vbox.add_child(intent_panel)

	var intent_lbl := Label.new()
	intent_lbl.text = "%s意图：%s" % [intent_prefix, engine.get_effective_intent_text(enemy)]
	intent_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	intent_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intent_lbl.add_theme_font_size_override("font_size", 12)
	intent_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.88))
	intent_panel.add_child(intent_lbl)

	# 名称与身份徽章（避免腐化僵尸前缀重复）
	var badge: String = ""
	if enemy.enemy_data != null:
		if enemy.enemy_data.is_boss:
			badge = "[BOSS] "
		elif enemy.enemy_data.is_elite_weaken:
			badge = "[削弱精英] "
		elif enemy.enemy_data.is_zombie:
			badge = "☠ "

	var name_lbl := Label.new()
	name_lbl.text = "%s%s%s" % [badge, enemy.unit_name, " ★目标" if is_selected else ""]
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.add_theme_font_size_override("font_size", 15)
	name_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.45) if is_selected else Color(0.95, 0.95, 0.98))
	vbox.add_child(name_lbl)

	# 血条与护甲
	var hp_bar := _make_bar(Color(0.86, 0.24, 0.28), Color(0.16, 0.10, 0.14), 16.0)
	hp_bar.max_value = maxf(1.0, float(enemy.max_hp))
	hp_bar.value = float(enemy.hp)
	vbox.add_child(hp_bar)

	var stat_row := HBoxContainer.new()
	stat_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stat_row.add_theme_constant_override("separation", 14)
	vbox.add_child(stat_row)

	var hp_lbl := Label.new()
	hp_lbl.text = "HP: %d/%d" % [enemy.hp, enemy.max_hp]
	hp_lbl.add_theme_font_size_override("font_size", 13)
	hp_lbl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.84))
	stat_row.add_child(hp_lbl)

	var blk_lbl := Label.new()
	blk_lbl.text = "🛡 %d" % enemy.block
	blk_lbl.add_theme_font_size_override("font_size", 13)
	blk_lbl.add_theme_color_override("font_color", Color(0.45, 0.86, 1.0))
	stat_row.add_child(blk_lbl)

	# v2.0 水/火属性计数槽进度显示
	var water_th: int = engine.get_water_threshold()
	var fire_th: int = engine.get_fire_threshold()
	var gauge_row := HBoxContainer.new()
	gauge_row.alignment = BoxContainer.ALIGNMENT_CENTER
	gauge_row.add_theme_constant_override("separation", 8)
	vbox.add_child(gauge_row)

	var water_pill := _make_panel(
		Color(0.10, 0.24, 0.38) if enemy.water_gauge > 0 else Color(0.12, 0.15, 0.22),
		Color(0.32, 0.82, 1.0) if enemy.water_gauge > 0 else Color(0.26, 0.34, 0.44),
		1,
		5
	)
	var water_lbl := Label.new()
	water_lbl.text = "💧 水 %d/%d" % [enemy.water_gauge, water_th]
	water_lbl.add_theme_font_size_override("font_size", 11)
	water_lbl.add_theme_color_override("font_color", Color(0.68, 0.94, 1.0) if enemy.water_gauge > 0 else Color(0.58, 0.68, 0.78))
	water_pill.add_child(water_lbl)
	gauge_row.add_child(water_pill)

	var fire_pill := _make_panel(
		Color(0.38, 0.16, 0.10) if enemy.fire_gauge > 0 else Color(0.18, 0.14, 0.16),
		Color(1.0, 0.48, 0.22) if enemy.fire_gauge > 0 else Color(0.38, 0.28, 0.28),
		1,
		5
	)
	var fire_lbl := Label.new()
	fire_lbl.text = "🔥 火 %d/%d" % [enemy.fire_gauge, fire_th]
	fire_lbl.add_theme_font_size_override("font_size", 11)
	fire_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.62) if enemy.fire_gauge > 0 else Color(0.72, 0.62, 0.60))
	fire_pill.add_child(fire_lbl)
	gauge_row.add_child(fire_pill)

	# 异常状态标签（含中毒减攻防百分比）
	var status_flow := HFlowContainer.new()
	status_flow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	status_flow.add_theme_constant_override("h_separation", 4)
	status_flow.add_theme_constant_override("v_separation", 4)
	vbox.add_child(status_flow)
	_populate_status_tags(status_flow, enemy)

	# 点击选择目标按钮
	var select_btn := Button.new()
	select_btn.text = "当前攻击目标" if is_selected else "设为目标"
	select_btn.disabled = is_selected
	select_btn.add_theme_font_size_override("font_size", 11)
	select_btn.pressed.connect(func() -> void:
		selected_target_idx = captured_idx
		refresh()
	)
	vbox.add_child(select_btn)

	return panel


func _rebuild_hand() -> void:
	for child: Node in _hand_container.get_children():
		child.queue_free()

	var player_silenced: bool = (engine.player != null and engine.player.get_status(GameEnums.Status.SILENCE) > 0)
	var vfx_locked: bool = _is_input_locked_by_vfx()

	for i: int in range(engine.hand.size()):
		var card: CardData = engine.hand[i]
		var playable: bool = engine.can_play_card(i) and not vfx_locked
		var blocked_by_silence: bool = player_silenced and (not card.is_basic_attack)
		var card_widget := _create_card_widget(card, i, playable, blocked_by_silence, vfx_locked)
		_hand_container.add_child(card_widget)


func _create_card_widget(
	card: CardData,
	hand_idx: int,
	playable: bool,
	blocked_by_silence: bool,
	vfx_locked: bool
) -> Control:
	var elem_col: Color = GameEnums.element_color(card.element)
	var bg_col: Color = Color(0.20, 0.17, 0.14) if (card.is_engine_card and playable) else (Color(0.16, 0.18, 0.25) if playable else Color(0.11, 0.12, 0.15))
	var border_col: Color = (Color(1.0, 0.84, 0.28) if card.is_engine_card else elem_col) if playable else Color(0.28, 0.30, 0.36)

	var card_panel := _make_panel(bg_col, border_col, 2, 8)
	card_panel.custom_minimum_size = Vector2(158.0, 202.0)
	if not playable and not vfx_locked:
		card_panel.modulate = Color(0.68, 0.68, 0.72, 0.92)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	card_panel.add_child(vbox)

	# 顶部属性色条
	var color_bar := ColorRect.new()
	color_bar.custom_minimum_size = Vector2(0.0, 9.0)
	color_bar.color = elem_col
	vbox.add_child(color_bar)

	# 费用 + 属性标签行
	var top_row := HBoxContainer.new()
	vbox.add_child(top_row)

	var cost_lbl := Label.new()
	cost_lbl.text = "%d费" % card.cost
	cost_lbl.add_theme_font_size_override("font_size", 14)
	cost_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.32) if playable else Color(0.60, 0.60, 0.65))
	top_row.add_child(cost_lbl)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(spacer)

	var elem_lbl := Label.new()
	elem_lbl.text = "%s·%s" % [GameEnums.element_name(card.element), GameEnums.card_type_name(card.card_type)]
	elem_lbl.add_theme_font_size_override("font_size", 11)
	elem_lbl.add_theme_color_override("font_color", elem_col.lightened(0.28))
	top_row.add_child(elem_lbl)

	# 卡名
	var name_lbl := Label.new()
	name_lbl.text = card.card_name
	name_lbl.add_theme_font_size_override("font_size", 14)
	name_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.56) if card.is_engine_card else (Color(0.98, 0.98, 1.0) if playable else Color(0.65, 0.68, 0.74)))
	vbox.add_child(name_lbl)

	# v3.0 特性徽章行（唯一 / 先机 / 专属引擎 / 多段连击 / 属性计数 / 特殊增益 / 沉默提示）
	var tags: Array[String] = []
	if card.is_unique:
		tags.append("[唯一]")
	if card.is_opener:
		tags.append("[先机]")
	if card.is_engine_card:
		tags.append("[专属引擎]")
	if card.hit_count > 1:
		tags.append("×%d段" % card.hit_count)
	if card.element_gauge_add > 0 and (card.element == GameEnums.Element.WATER or card.element == GameEnums.Element.FIRE):
		tags.append("+%d%s计数" % [card.element_gauge_add, GameEnums.element_name(card.element)])
	if card.poison_scale_per_stack > 0:
		tags.append("毒×%d" % card.poison_scale_per_stack)
	if card.burn_scale_damage > 0 or card.burn_scale_block > 0:
		tags.append("燃伤+燃甲")
	if card.double_burn_and_fire_turn:
		tags.append("火/燃×2")
	if card.double_next_attack:
		tags.append("下次攻×2")
	if card.flat_damage_reduction_turn > 0:
		tags.append("受击-%d" % card.flat_damage_reduction_turn)
	if card.refund_on_bleed:
		tags.append("流血退费")
	if card.is_basic_attack:
		tags.append("基础攻击")

	if blocked_by_silence:
		var sil_lbl := Label.new()
		sil_lbl.text = "【沉默禁打】"
		sil_lbl.add_theme_font_size_override("font_size", 11)
		sil_lbl.add_theme_color_override("font_color", Color(1.0, 0.44, 0.50))
		vbox.add_child(sil_lbl)
	elif not tags.is_empty():
		var tag_lbl := Label.new()
		tag_lbl.text = " · ".join(tags)
		tag_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tag_lbl.add_theme_font_size_override("font_size", 10)
		tag_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.36) if card.is_engine_card else Color(0.56, 0.94, 0.84))
		vbox.add_child(tag_lbl)

	# 效果说明
	var desc_lbl := Label.new()
	desc_lbl.text = card.description
	desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override("font_size", 11)
	desc_lbl.add_theme_color_override("font_color", Color(0.84, 0.88, 0.95) if playable else Color(0.56, 0.58, 0.64))
	vbox.add_child(desc_lbl)

	# 出牌按钮
	var play_btn := Button.new()
	if blocked_by_silence:
		play_btn.text = "沉默禁打"
	elif vfx_locked:
		play_btn.text = "动画结算中..."
	elif playable:
		play_btn.text = "打出"
	else:
		play_btn.text = "能量不足"
	play_btn.disabled = not playable
	play_btn.custom_minimum_size = Vector2(0.0, 28.0)
	play_btn.add_theme_font_size_override("font_size", 12)
	play_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if playable:
		_style_button(play_btn, elem_col.darkened(0.35), elem_col.darkened(0.15), elem_col.darkened(0.45), elem_col.lightened(0.25), 2, Color.WHITE)
	else:
		_style_button(play_btn, Color(0.18, 0.19, 0.24), Color(0.18, 0.19, 0.24), Color(0.18, 0.19, 0.24), Color(0.30, 0.32, 0.38), 1, Color(0.55, 0.58, 0.64))

	var captured_idx: int = hand_idx
	play_btn.pressed.connect(func() -> void:
		if engine != null and not _is_input_locked_by_vfx():
			_ensure_valid_target()
			engine.play_card(captured_idx, selected_target_idx)
	)
	vbox.add_child(play_btn)

	return card_panel


func _populate_status_tags(container: HFlowContainer, unit: CombatUnit) -> void:
	for child: Node in container.get_children():
		child.queue_free()

	var count: int = 0
	for status_key: Variant in unit.statuses.keys():
		var stacks: int = int(unit.statuses[status_key])
		if stacks <= 0:
			continue
		count += 1
		var status_id: int = int(status_key)
		var pill := _make_panel(_status_color(status_id).darkened(0.45), _status_color(status_id), 1, 5)
		pill.tooltip_text = GameEnums.status_description(status_id)
		var lbl := Label.new()
		if status_id == GameEnums.Status.POISON:
			lbl.text = "☠ 中毒 %d (-%d%%)" % [stacks, unit.get_poison_reduction_percent()]
		elif status_id == GameEnums.Status.VULNERABLE:
			lbl.text = "🎯 易伤 %d (+25%%)" % stacks
		else:
			lbl.text = "%s %d" % [GameEnums.status_name(status_id), stacks]
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color.WHITE)
		pill.add_child(lbl)
		container.add_child(pill)

	if count == 0:
		var none_lbl := Label.new()
		none_lbl.text = "无异常状态"
		none_lbl.add_theme_font_size_override("font_size", 11)
		none_lbl.add_theme_color_override("font_color", Color(0.50, 0.55, 0.64))
		container.add_child(none_lbl)


func _status_color(status_id: int) -> Color:
	match status_id:
		GameEnums.Status.FREEZE:
			return Color(0.32, 0.78, 1.0)
		GameEnums.Status.SILENCE:
			return Color(0.76, 0.44, 0.96)
		GameEnums.Status.HALLUCINATION:
			return Color(0.96, 0.42, 0.82)
		GameEnums.Status.POISON:
			return Color(0.32, 0.86, 0.46)
		GameEnums.Status.BURN:
			return Color(1.0, 0.46, 0.22)
		GameEnums.Status.BLEED:
			return Color(0.96, 0.26, 0.32)
		GameEnums.Status.VULNERABLE:
			return Color(1.0, 0.42, 0.62)
		_:
			return Color(0.65, 0.70, 0.80)


func _refresh_log() -> void:
	if engine == null or _log_label == null:
		return
	var start_idx: int = maxi(0, engine.combat_log.size() - 28)
	var lines: PackedStringArray = PackedStringArray()
	for i: int in range(start_idx, engine.combat_log.size()):
		lines.append(engine.combat_log[i])
	_log_label.text = "\n".join(lines)


func _phase_label(phase_str: String) -> String:
	match phase_str:
		"PLAYER_TURN":
			return "玩家回合"
		"ENEMY_ULT_WINDOW":
			return "回合外大招反制窗口"
		"ENEMY_TURN":
			return "敌方行动"
		"VICTORY":
			return "战斗胜利"
		"DEFEAT":
			return "战斗战败"
		_:
			return phase_str


func _on_ult_button_pressed() -> void:
	if engine == null or _is_input_locked_by_vfx():
		return
	_ensure_valid_target()
	ult_cast_requested.emit(selected_target_idx)
	engine.cast_ultimate(selected_target_idx)


func _on_end_turn_pressed() -> void:
	if engine != null and not _is_input_locked_by_vfx():
		engine.end_player_turn()


func _on_ult_window_cast_pressed() -> void:
	if engine == null:
		return
	_ensure_valid_target()
	ult_cast_requested.emit(selected_target_idx)
	engine.cast_ultimate(selected_target_idx)
	if engine.phase == "ENEMY_ULT_WINDOW":
		engine.proceed_enemy_turn()


func _on_ult_window_skip_pressed() -> void:
	if engine == null:
		return
	ult_window_skipped.emit()
	engine.proceed_enemy_turn()


func _make_panel(bg_col: Color, border_col: Color, border_w: int, radius: int) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.border_width_left = border_w
	sb.border_width_right = border_w
	sb.border_width_top = border_w
	sb.border_width_bottom = border_w
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", sb)
	return p


func _set_panel_colors(panel: PanelContainer, bg_col: Color, border_col: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", sb)


func _make_bar(fill_col: Color, bg_col: Color, height: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, height)
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = bg_col
	bg_sb.corner_radius_top_left = 5
	bg_sb.corner_radius_top_right = 5
	bg_sb.corner_radius_bottom_left = 5
	bg_sb.corner_radius_bottom_right = 5
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = fill_col
	fill_sb.corner_radius_top_left = 5
	fill_sb.corner_radius_top_right = 5
	fill_sb.corner_radius_bottom_left = 5
	fill_sb.corner_radius_bottom_right = 5
	bar.add_theme_stylebox_override("background", bg_sb)
	bar.add_theme_stylebox_override("fill", fill_sb)
	return bar


func _style_button(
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
		sb.corner_radius_top_left = 7
		sb.corner_radius_top_right = 7
		sb.corner_radius_bottom_left = 7
		sb.corner_radius_bottom_right = 7
		btn.add_theme_stylebox_override(state_name, sb)
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", font_col)
	btn.add_theme_color_override("font_pressed_color", font_col)
	btn.add_theme_color_override("font_disabled_color", font_col)
