class_name CombatView
extends Control

signal ult_cast_requested(target_enemy_idx: int)
signal ult_window_skipped()

const HAND_CARD_SIZE := Vector2(188.0, 262.0)
const HAND_HOVER_LIFT: float = 46.0
const HAND_HOVER_SCALE: float = 1.06

var engine: CombatEngine = null
var vfx_layer: CombatVfxLayer = null
var selected_target_idx: int = 0
var _weaken_summary_text: String = ""

# 真实美术核心节点（公开引用供验证与动画回调使用）
var greenhouse_bg_rect: TextureRect = null
var hero_sprite: AnimatedSprite2D = null
var proxy_sprite: AnimatedSprite2D = null

# 顶部精简 HUD
var _title_label: Label = null
var _turn_label: Label = null
var _draw_count_label: Label = null
var _discard_count_label: Label = null
var _exhaust_count_label: Label = null
var _turn_draw_label: Label = null
var _event_panel: PanelContainer = null
var _event_label: Label = null
var _speed_button: Button = null
var _skip_vfx_button: Button = null

# 中部舞台：左双人站位（无底板血条+贴图底边水火计数+右侧堆叠异常），右敌方舞台
var _stage_root: Control = null
var _ally_stage: Control = null
var _player_hp_bar: ProgressBar = null
var _player_hp_label: Label = null
var _player_shield_box: HBoxContainer = null
var _player_block_label: Label = null
var _player_gauge_box: HBoxContainer = null
var _player_status_box: VBoxContainer = null
var _player_engines_box: HFlowContainer = null

var _enemy_stage: Control = null
var _enemies_container: HBoxContainer = null
var _enemy_card_controls: Dictionary = {} # int -> Control
var _enemy_anim_sprites: Dictionary = {} # int -> AnimatedSprite2D
var _last_enemy_centers: Dictionary = {} # int -> Vector2

# 角色/敌人悬停详情浮窗
var _unit_hover_tooltip: PanelContainer = null
var _tooltip_title_label: Label = null
var _tooltip_body_label: Label = null
var _hovered_unit_kind: String = "" # "" / "player" / "enemy"
var _hovered_enemy_idx: int = -1

# 底部操作区：能量球/大招 + 放大重叠手牌区 + 日志/结束回合
var _energy_label: Label = null
var _ult_icon_rect: TextureRect = null
var _ult_bar: ProgressBar = null
var _ult_label: Label = null
var _ult_button: Button = null
var _hand_panel: Control = null
var _hand_container: Control = null # 自由重叠手牌容器（保留变量名兼容测试）
var _hand_cards: Array[Control] = []
var _hand_base_pos: Array[Vector2] = []
var _hand_base_rot: Array[float] = []
var _hovered_hand_idx: int = -1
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
	resized.connect(_on_resized)
	if engine != null:
		refresh()


func _process(delta: float) -> void:
	if not visible:
		return
	_animate_hand_cards(delta)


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
	_hovered_hand_idx = -1
	_enemy_card_controls.clear()
	_enemy_anim_sprites.clear()
	_last_enemy_centers.clear()
	hide_unit_hover_tooltip()

	if vfx_layer != null:
		vfx_layer.clear_queue()

	if engine != null:
		engine.state_changed.connect(_on_engine_state_changed)
		engine.log_added.connect(_on_engine_log_added)
		engine.ult_window_changed.connect(_on_ult_window_changed)
		engine.action_event.connect(_on_engine_action_event)

	if is_inside_tree():
		_hide_ult_window()
		_play_hero_anim("idle")
		_play_proxy_anim("idle")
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
	# 1. 第 1 层「仿真生态温室」背景（整体上移对齐，使角色双脚稳稳踩在温室道路平面上！）
	var bg_clip := Control.new()
	bg_clip.name = "BackgroundClip"
	bg_clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_clip.clip_contents = true
	bg_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg_clip)

	var bg_base := ColorRect.new()
	bg_base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_base.color = Color(0.035, 0.045, 0.065)
	bg_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_clip.add_child(bg_base)

	greenhouse_bg_rect = TextureRect.new()
	greenhouse_bg_rect.name = "GreenhouseBackground"
	greenhouse_bg_rect.texture = AssetRegistry.get_greenhouse_bg()
	greenhouse_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	greenhouse_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	greenhouse_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_clip.add_child(greenhouse_bg_rect)
	_layout_greenhouse_bg()

	# 底部柔和渐变暗幕（避免生硬分界，同时保证放大手牌清晰可读）
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(0.02, 0.03, 0.05, 0.0),
		Color(0.02, 0.03, 0.05, 0.72),
		Color(0.02, 0.03, 0.05, 0.94),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.32, 1.0])
	var grad_tex := GradientTexture2D.new()
	grad_tex.gradient = grad
	grad_tex.fill_from = Vector2(0.5, 0.0)
	grad_tex.fill_to = Vector2(0.5, 1.0)

	var bottom_shade := TextureRect.new()
	bottom_shade.texture = grad_tex
	bottom_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bottom_shade.anchor_left = 0.0
	bottom_shade.anchor_top = 1.0
	bottom_shade.anchor_right = 1.0
	bottom_shade.anchor_bottom = 1.0
	bottom_shade.offset_left = 0.0
	bottom_shade.offset_top = -255.0
	bottom_shade.offset_right = 0.0
	bottom_shade.offset_bottom = 0.0
	bottom_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_shade)

	# 2. 顶部极简细线 HUD 栏
	var top_bar := _make_clean_panel(Color(0.04, 0.05, 0.08, 0.78), Color(0.56, 0.68, 0.82, 0.28), 1, 0)
	top_bar.anchor_left = 0.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_left = 0.0
	top_bar.offset_top = 0.0
	top_bar.offset_right = 0.0
	top_bar.offset_bottom = 50.0
	add_child(top_bar)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override("separation", 12)
	top_bar.add_child(top_hbox)

	var left_info := HBoxContainer.new()
	left_info.add_theme_constant_override("separation", 12)
	top_hbox.add_child(left_info)

	_title_label = Label.new()
	_title_label.text = "◆ 仿真生态温室"
	_title_label.add_theme_font_size_override("font_size", 15)
	_title_label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
	left_info.add_child(_title_label)

	_turn_label = Label.new()
	_turn_label.text = "第 1 回合"
	_turn_label.add_theme_font_size_override("font_size", 13)
	_turn_label.add_theme_color_override("font_color", Color(0.52, 0.88, 0.98))
	left_info.add_child(_turn_label)

	_event_panel = _make_clean_panel(Color(0.08, 0.11, 0.16, 0.72), Color(0.46, 0.62, 0.78, 0.32), 1, 4)
	_event_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(_event_panel)

	_event_label = Label.new()
	_event_label.text = "LAYER 01 · 仿真生态温室"
	_event_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_event_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_event_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_event_label.add_theme_font_size_override("font_size", 12)
	_event_panel.add_child(_event_label)

	var pile_row := HBoxContainer.new()
	pile_row.add_theme_constant_override("separation", 8)
	top_hbox.add_child(pile_row)

	pile_row.add_child(_make_svg_icon("pile_draw", 17.0))
	_draw_count_label = _make_hud_num("0", Color(0.84, 0.92, 1.0))
	pile_row.add_child(_draw_count_label)

	pile_row.add_child(_make_svg_icon("pile_discard", 17.0))
	_discard_count_label = _make_hud_num("0", Color(0.76, 0.82, 0.90))
	pile_row.add_child(_discard_count_label)

	pile_row.add_child(_make_svg_icon("pile_exhaust", 17.0))
	_exhaust_count_label = _make_hud_num("0", Color(0.88, 0.62, 0.72))
	pile_row.add_child(_exhaust_count_label)

	_turn_draw_label = _make_hud_num("每回抽5", Color(0.62, 0.84, 0.94))
	pile_row.add_child(_turn_draw_label)

	_speed_button = Button.new()
	_speed_button.name = "AnimSpeedButton"
	_speed_button.text = "⚡ 1x"
	_speed_button.custom_minimum_size = Vector2(64.0, 30.0)
	_speed_button.add_theme_font_size_override("font_size", 12)
	_speed_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_clean_button(_speed_button, Color(0.10, 0.14, 0.22, 0.86), Color(0.16, 0.22, 0.34), Color(0.08, 0.10, 0.16), Color(0.48, 0.78, 0.96, 0.55), 1, Color.WHITE)
	_speed_button.pressed.connect(_on_toggle_speed_pressed)
	top_hbox.add_child(_speed_button)

	_skip_vfx_button = Button.new()
	_skip_vfx_button.name = "SkipVfxButton"
	_skip_vfx_button.text = "⏭ 跳过"
	_skip_vfx_button.custom_minimum_size = Vector2(68.0, 30.0)
	_skip_vfx_button.add_theme_font_size_override("font_size", 12)
	_skip_vfx_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_clean_button(_skip_vfx_button, Color(0.16, 0.13, 0.22, 0.86), Color(0.24, 0.18, 0.34), Color(0.12, 0.10, 0.16), Color(0.72, 0.58, 0.88, 0.55), 1, Color.WHITE)
	_skip_vfx_button.pressed.connect(skip_vfx)
	top_hbox.add_child(_skip_vfx_button)

	# 3. 中部通透战场舞台（角色双脚稳稳踩在 y≈448 温室金属道路上！）
	_stage_root = Control.new()
	_stage_root.name = "BattleStage"
	_stage_root.anchor_left = 0.0
	_stage_root.anchor_top = 0.0
	_stage_root.anchor_right = 1.0
	_stage_root.anchor_bottom = 1.0
	_stage_root.offset_left = 0.0
	_stage_root.offset_top = 52.0
	_stage_root.offset_right = 0.0
	_stage_root.offset_bottom = -200.0
	_stage_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage_root)

	# 左侧友方双人区（完全去底板、脚踏温室道路、支持悬停浮窗）
	_ally_stage = Control.new()
	_ally_stage.name = "AllyStage"
	_ally_stage.position = Vector2(44.0, 88.0)
	_ally_stage.size = Vector2(380.0, 360.0)
	_ally_stage.mouse_filter = Control.MOUSE_FILTER_PASS
	_ally_stage.mouse_entered.connect(func() -> void: show_player_hover_tooltip())
	_ally_stage.mouse_exited.connect(func() -> void:
		if _hovered_unit_kind == "player":
			hide_unit_hover_tooltip()
	)
	_stage_root.add_child(_ally_stage)

	# 脚底柔和地面投影（增强角色踩在金属道路上的接地感）
	var ally_shadow := _GroundShadowNode.new()
	ally_shadow.setup_shadows([
		{"center": Vector2(106.0, 306.0), "rx": 46.0, "ry": 11.0, "ring_color": Color(0, 0, 0, 0)},
		{"center": Vector2(248.0, 312.0), "rx": 58.0, "ry": 13.0, "ring_color": Color(0.32, 0.84, 0.98, 0.26)},
	])
	ally_shadow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ally_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ally_stage.add_child(ally_shadow)

	# 后侧站立：主角第 37 号（双脚落于 stage_y=394 / screen_y=446 道路平面）
	hero_sprite = AnimatedSprite2D.new()
	hero_sprite.name = "HeroNo37Sprite"
	var hero_frames: SpriteFrames = AssetRegistry.build_sprite_frames({
		"idle": "girl_idle",
		"work": "girl_work",
		"hit": "girl_hit",
	})
	hero_sprite.sprite_frames = hero_frames
	hero_sprite.flip_h = true
	hero_sprite.scale = Vector2(0.36, 0.36)
	hero_sprite.position = Vector2(106.0, 230.0)
	hero_sprite.animation_finished.connect(_on_hero_anim_finished)
	_ally_stage.add_child(hero_sprite)
	_play_hero_anim("idle")

	# 身前半步：战斗替身旧式护卫机 K-00（双脚落于 stage_y=400 / screen_y=452 道路平面）
	proxy_sprite = AnimatedSprite2D.new()
	proxy_sprite.name = "ProxyK00Sprite"
	var proxy_frames: SpriteFrames = AssetRegistry.build_sprite_frames({
		"idle": "robot_idle",
		"atk": "robot_atk",
		"hit": "robot_hit",
	})
	proxy_sprite.sprite_frames = proxy_frames
	proxy_sprite.flip_h = true
	proxy_sprite.scale = Vector2(0.42, 0.42)
	proxy_sprite.position = Vector2(248.0, 218.0)
	proxy_sprite.animation_finished.connect(_on_proxy_anim_finished)
	_ally_stage.add_child(proxy_sprite)
	_play_proxy_anim("idle")

	# 我方贴图最底边：无底板水/火计数（仅图标 + 纯数字，绝无分数斜杠！）
	_player_gauge_box = HBoxContainer.new()
	_player_gauge_box.name = "PlayerGaugeBox"
	_player_gauge_box.position = Vector2(158.0, 290.0)
	_player_gauge_box.size = Vector2(180.0, 24.0)
	_player_gauge_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_player_gauge_box.add_theme_constant_override("separation", 12)
	_player_gauge_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ally_stage.add_child(_player_gauge_box)

	# 我方贴图右侧边缘：从下往上堆叠其余异常状态（无背景底板，仅图标 + 纯数字）
	_player_status_box = VBoxContainer.new()
	_player_status_box.name = "PlayerStatusStack"
	_player_status_box.position = Vector2(330.0, 118.0)
	_player_status_box.size = Vector2(56.0, 194.0)
	_player_status_box.alignment = BoxContainer.ALIGNMENT_END
	_player_status_box.add_theme_constant_override("separation", 4)
	_player_status_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ally_stage.add_child(_player_status_box)

	# 友方极简无底板裸血条 + 护盾（隐藏常驻角色名称！）
	var ally_hp_row := HBoxContainer.new()
	ally_hp_row.name = "AllyFramelessHpRow"
	ally_hp_row.position = Vector2(78.0, 322.0)
	ally_hp_row.size = Vector2(262.0, 20.0)
	ally_hp_row.add_theme_constant_override("separation", 6)
	ally_hp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ally_stage.add_child(ally_hp_row)

	_player_hp_bar = _make_bar(Color(0.86, 0.26, 0.34), Color(0.08, 0.08, 0.12, 0.78), 10.0)
	_player_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_player_hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ally_hp_row.add_child(_player_hp_bar)

	_player_hp_label = _make_outlined_label("60/60", 12, Color(1.0, 0.90, 0.92))
	ally_hp_row.add_child(_player_hp_label)

	_player_shield_box = HBoxContainer.new()
	_player_shield_box.add_theme_constant_override("separation", 2)
	_player_shield_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_player_shield_box.add_child(_make_svg_icon("shield", 15.0))
	_player_block_label = _make_outlined_label("0", 12, Color(0.48, 0.90, 1.0))
	_player_shield_box.add_child(_player_block_label)
	ally_hp_row.add_child(_player_shield_box)

	# 友方常驻协议 & 临时增益极简浮标（紧贴血条下方，无外层大框）
	_player_engines_box = HFlowContainer.new()
	_player_engines_box.position = Vector2(78.0, 344.0)
	_player_engines_box.size = Vector2(290.0, 24.0)
	_player_engines_box.add_theme_constant_override("h_separation", 4)
	_player_engines_box.add_theme_constant_override("v_separation", 2)
	_player_engines_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ally_stage.add_child(_player_engines_box)

	# 右侧敌方透明站位区（双脚稳稳踩在同一温室道路平面）
	_enemy_stage = Control.new()
	_enemy_stage.name = "EnemyStage"
	_enemy_stage.anchor_left = 0.0
	_enemy_stage.anchor_top = 0.0
	_enemy_stage.anchor_right = 1.0
	_enemy_stage.anchor_bottom = 1.0
	_enemy_stage.offset_left = 480.0
	_enemy_stage.offset_top = 44.0
	_enemy_stage.offset_right = -28.0
	_enemy_stage.offset_bottom = -8.0
	_enemy_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_root.add_child(_enemy_stage)

	_enemies_container = HBoxContainer.new()
	_enemies_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_enemies_container.alignment = BoxContainer.ALIGNMENT_CENTER
	_enemies_container.add_theme_constant_override("separation", 18)
	_enemies_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_enemy_stage.add_child(_enemies_container)

	# 4. 底部操作栏（左：能量球+Override；中：放大重叠折叠手牌；右：精简日志+结束回合）
	# 左侧能量与 Override（紧凑无厚框）
	var left_cmd_panel := _make_clean_panel(Color(0.05, 0.07, 0.11, 0.84), Color(0.50, 0.66, 0.82, 0.34), 1, 4)
	left_cmd_panel.anchor_left = 0.0
	left_cmd_panel.anchor_top = 1.0
	left_cmd_panel.anchor_right = 0.0
	left_cmd_panel.anchor_bottom = 1.0
	left_cmd_panel.offset_left = 14.0
	left_cmd_panel.offset_top = -196.0
	left_cmd_panel.offset_right = 186.0
	left_cmd_panel.offset_bottom = -10.0
	add_child(left_cmd_panel)

	var left_cmd_v := VBoxContainer.new()
	left_cmd_v.alignment = BoxContainer.ALIGNMENT_CENTER
	left_cmd_v.add_theme_constant_override("separation", 6)
	left_cmd_panel.add_child(left_cmd_v)

	var energy_row := HBoxContainer.new()
	energy_row.alignment = BoxContainer.ALIGNMENT_CENTER
	energy_row.add_theme_constant_override("separation", 6)
	left_cmd_v.add_child(energy_row)

	energy_row.add_child(_make_svg_icon("energy_orb", 36.0))
	_energy_label = Label.new()
	_energy_label.text = "3 / 3"
	_energy_label.add_theme_font_size_override("font_size", 22)
	_energy_label.add_theme_color_override("font_color", Color(0.62, 0.94, 1.0))
	energy_row.add_child(_energy_label)

	var sep_cmd := ColorRect.new()
	sep_cmd.custom_minimum_size = Vector2(0.0, 1.0)
	sep_cmd.color = Color(0.52, 0.66, 0.82, 0.24)
	left_cmd_v.add_child(sep_cmd)

	var ult_row := HBoxContainer.new()
	ult_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ult_row.add_theme_constant_override("separation", 5)
	left_cmd_v.add_child(ult_row)

	_ult_icon_rect = _make_svg_icon("ult_gauge_frame", 22.0)
	ult_row.add_child(_ult_icon_rect)

	_ult_label = Label.new()
	_ult_label.text = "中断充能 0/5"
	_ult_label.add_theme_font_size_override("font_size", 11)
	_ult_label.add_theme_color_override("font_color", Color(0.56, 0.92, 1.0))
	ult_row.add_child(_ult_label)

	_ult_bar = _make_bar(Color(0.24, 0.84, 0.98), Color(0.10, 0.14, 0.20), 8.0)
	left_cmd_v.add_child(_ult_bar)

	_ult_button = Button.new()
	_ult_button.name = "UltimateButton"
	_ult_button.text = "◆ 管理员紧急中断\n(+12盾 / 10伤+停机)"
	_ult_button.custom_minimum_size = Vector2(0.0, 44.0)
	_ult_button.add_theme_font_size_override("font_size", 10)
	_ult_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_ult_button.pressed.connect(_on_ult_button_pressed)
	left_cmd_v.add_child(_ult_button)

	# 右侧精简日志 + 结束回合按钮
	var right_ctrl_vbox := VBoxContainer.new()
	right_ctrl_vbox.anchor_left = 1.0
	right_ctrl_vbox.anchor_top = 1.0
	right_ctrl_vbox.anchor_right = 1.0
	right_ctrl_vbox.anchor_bottom = 1.0
	right_ctrl_vbox.offset_left = -238.0
	right_ctrl_vbox.offset_top = -196.0
	right_ctrl_vbox.offset_right = -14.0
	right_ctrl_vbox.offset_bottom = -10.0
	right_ctrl_vbox.add_theme_constant_override("separation", 6)
	add_child(right_ctrl_vbox)

	var log_panel := _make_clean_panel(Color(0.05, 0.07, 0.10, 0.84), Color(0.46, 0.58, 0.72, 0.28), 1, 4)
	log_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_ctrl_vbox.add_child(log_panel)

	var log_vbox := VBoxContainer.new()
	log_vbox.add_theme_constant_override("separation", 2)
	log_panel.add_child(log_vbox)

	var log_title := Label.new()
	log_title.text = "◆ 战术终端日志"
	log_title.add_theme_font_size_override("font_size", 10)
	log_title.add_theme_color_override("font_color", Color(0.64, 0.74, 0.86))
	log_vbox.add_child(log_title)

	_log_label = RichTextLabel.new()
	_log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_label.scroll_following = true
	_log_label.bbcode_enabled = false
	_log_label.add_theme_font_size_override("normal_font_size", 10)
	_log_label.add_theme_color_override("default_color", Color(0.84, 0.88, 0.94))
	log_vbox.add_child(_log_label)

	_end_turn_button = Button.new()
	_end_turn_button.name = "EndTurnButton"
	_end_turn_button.text = "◆ 结束回合 ▶"
	_end_turn_button.custom_minimum_size = Vector2(0.0, 42.0)
	_end_turn_button.add_theme_font_size_override("font_size", 15)
	_end_turn_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_end_turn_button.pressed.connect(_on_end_turn_pressed)
	_style_clean_button(_end_turn_button, Color(0.46, 0.12, 0.18, 0.94), Color(0.62, 0.16, 0.24, 0.98), Color(0.36, 0.08, 0.14), Color(0.96, 0.78, 0.38, 0.86), 1, Color.WHITE)
	right_ctrl_vbox.add_child(_end_turn_button)

	# 中部自由布局手牌舞台（不裁剪上方，支持放大重叠折叠排布与悬停置顶弹出抬升！）
	_hand_panel = Control.new()
	_hand_panel.name = "HandPanel"
	_hand_panel.anchor_left = 0.0
	_hand_panel.anchor_top = 1.0
	_hand_panel.anchor_right = 1.0
	_hand_panel.anchor_bottom = 1.0
	_hand_panel.offset_left = 196.0
	_hand_panel.offset_top = -270.0
	_hand_panel.offset_right = -248.0
	_hand_panel.offset_bottom = 0.0
	_hand_panel.clip_contents = false
	_hand_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hand_panel)

	_hand_container = Control.new()
	_hand_container.name = "HandStage"
	_hand_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hand_container.clip_contents = false
	_hand_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand_panel.add_child(_hand_container)

	# 5. 角色/敌人鼠标悬停详细属性浮窗
	_build_unit_hover_tooltip()

	# 6. 回合外【管理员紧急中断（Override）】响应弹窗
	_build_ult_window_overlay()

	# 7. 简化版战斗中间动画覆盖层（绑定锚点与序列帧动作触发回调）
	vfx_layer = CombatVfxLayer.new()
	vfx_layer.name = "CombatVfxLayer"
	add_child(vfx_layer)
	vfx_layer.bind_anchors({
		"get_player_center": _vfx_get_player_center,
		"get_enemy_center": _vfx_get_enemy_center,
		"get_hand_center": _vfx_get_hand_center,
		"get_player_control": _vfx_get_player_control,
		"get_enemy_control": _vfx_get_enemy_control,
		"on_proxy_attack": _on_vfx_proxy_attack,
		"on_proxy_hit": _on_vfx_proxy_hit,
		"on_hero_cast": _on_vfx_hero_cast,
		"on_enemy_attack": _on_vfx_enemy_attack,
	})
	vfx_layer.step_applied.connect(_on_vfx_step_applied)
	vfx_layer.queue_finished.connect(_on_vfx_queue_finished)


func _layout_greenhouse_bg() -> void:
	if greenhouse_bg_rect == null:
		return
	var vw: float = maxf(size.x, 1280.0)
	var vh: float = maxf(size.y, 720.0)
	# 将温室背景适当放大并整体上移，使温室中金属道路平面正好落在 screen_y ≈ 390~505 处承托双方双脚
	var bg_h: float = vh * 1.12
	var bg_w: float = maxf(vw * 1.12, bg_h * (16.0 / 9.0))
	greenhouse_bg_rect.size = Vector2(bg_w, bg_h)
	greenhouse_bg_rect.position = Vector2((vw - bg_w) * 0.5, -vh * 0.285)


func _on_resized() -> void:
	_layout_greenhouse_bg()
	_layout_hand_cards(true)


func _build_unit_hover_tooltip() -> void:
	_unit_hover_tooltip = _make_clean_panel(Color(0.04, 0.06, 0.10, 0.94), Color(0.56, 0.84, 0.98, 0.78), 1, 5)
	_unit_hover_tooltip.name = "UnitHoverTooltip"
	_unit_hover_tooltip.custom_minimum_size = Vector2(288.0, 0.0)
	_unit_hover_tooltip.z_index = 60
	_unit_hover_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_unit_hover_tooltip.visible = false
	add_child(_unit_hover_tooltip)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_unit_hover_tooltip.add_child(v)

	_tooltip_title_label = Label.new()
	_tooltip_title_label.add_theme_font_size_override("font_size", 14)
	_tooltip_title_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.54))
	_tooltip_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_tooltip_title_label)

	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(0.0, 1.0)
	line.color = Color(0.50, 0.70, 0.86, 0.34)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(line)

	_tooltip_body_label = Label.new()
	_tooltip_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tooltip_body_label.custom_minimum_size = Vector2(268.0, 0.0)
	_tooltip_body_label.add_theme_font_size_override("font_size", 12)
	_tooltip_body_label.add_theme_color_override("font_color", Color(0.88, 0.93, 0.98))
	_tooltip_body_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_tooltip_body_label)


func show_player_hover_tooltip() -> void:
	if engine == null or engine.player == null or _unit_hover_tooltip == null:
		return
	_hovered_unit_kind = "player"
	_hovered_enemy_idx = -1
	var p: CombatUnit = engine.player
	_tooltip_title_label.text = "◆ 第 37 号 & 旧式护卫机 K-00"

	var lines: Array[String] = []
	lines.append("耐久：%d / %d ｜ 护盾：%d" % [p.hp, p.max_hp, p.block])
	lines.append("休眠计数：%d / %d ｜ 过载计数：%d / %d" % [
		p.water_gauge,
		engine.get_water_threshold(),
		p.fire_gauge,
		engine.get_fire_threshold(),
	])
	var engine_ids: Array[String] = engine.get_active_engine_ids()
	if not engine_ids.is_empty():
		var e_names: Array[String] = []
		for eid: String in engine_ids:
			e_names.append(GameEnums.engine_name(eid))
		lines.append("已激活协议：%s" % "、".join(e_names))
	var status_lines: Array[String] = _build_status_detail_lines(p)
	if status_lines.is_empty():
		lines.append("异常状态：无")
	else:
		lines.append("当前异常：")
		for sl: String in status_lines:
			lines.append("  • " + sl)
	_tooltip_body_label.text = "\n".join(lines)
	_position_unit_tooltip(Vector2(376.0, 128.0))
	_unit_hover_tooltip.visible = true


func show_enemy_hover_tooltip(enemy_idx: int) -> void:
	if engine == null or _unit_hover_tooltip == null:
		return
	if enemy_idx < 0 or enemy_idx >= engine.enemies.size():
		return
	var enemy: CombatUnit = engine.enemies[enemy_idx]
	if not enemy.is_alive():
		return
	_hovered_unit_kind = "enemy"
	_hovered_enemy_idx = enemy_idx

	var role_tag: String = ""
	if enemy.enemy_data != null:
		if enemy.enemy_data.is_boss:
			role_tag = "[第 1 层层主] "
		elif enemy.enemy_data.is_elite_weaken:
			role_tag = "[区域控制设施] "
		elif enemy.enemy_data.is_zombie:
			role_tag = "[备份重启残骸] "
	_tooltip_title_label.text = "◆ %s%s" % [role_tag, enemy.unit_name]

	var lines: Array[String] = []
	lines.append("耐久：%d / %d ｜ 护盾：%d" % [enemy.hp, enemy.max_hp, enemy.block])
	lines.append("下回合意图：%s" % engine.get_effective_intent_text(enemy))
	lines.append("休眠计数：%d / %d ｜ 过载计数：%d / %d" % [
		enemy.water_gauge,
		engine.get_water_threshold(),
		enemy.fire_gauge,
		engine.get_fire_threshold(),
	])
	var status_lines: Array[String] = _build_status_detail_lines(enemy)
	if status_lines.is_empty():
		lines.append("异常状态：无（点击立绘可切换锁定目标）")
	else:
		lines.append("异常状态：")
		for sl: String in status_lines:
			lines.append("  • " + sl)
	_tooltip_body_label.text = "\n".join(lines)

	var anchor_pos: Vector2 = _vfx_get_enemy_center(enemy_idx)
	var desired := Vector2(anchor_pos.x - 320.0, maxf(68.0, anchor_pos.y - 120.0))
	if desired.x < 340.0:
		desired.x = anchor_pos.x + 120.0
	_position_unit_tooltip(desired)
	_unit_hover_tooltip.visible = true


func hide_unit_hover_tooltip() -> void:
	_hovered_unit_kind = ""
	_hovered_enemy_idx = -1
	if _unit_hover_tooltip != null:
		_unit_hover_tooltip.visible = false


func _position_unit_tooltip(desired_pos: Vector2) -> void:
	if _unit_hover_tooltip == null:
		return
	var vw: float = maxf(size.x, 1280.0)
	var vh: float = maxf(size.y, 720.0)
	var est_w: float = maxf(_unit_hover_tooltip.size.x, 296.0)
	var est_h: float = maxf(_unit_hover_tooltip.size.y, 180.0)
	_unit_hover_tooltip.position = Vector2(
		clampf(desired_pos.x, 16.0, vw - est_w - 16.0),
		clampf(desired_pos.y, 60.0, vh - est_h - 210.0)
	)


func _build_status_detail_lines(unit: CombatUnit) -> Array[String]:
	var out: Array[String] = []
	for status_key: Variant in unit.statuses.keys():
		var stacks: int = int(unit.statuses[status_key])
		if stacks <= 0:
			continue
		var sid: int = int(status_key)
		var sname: String = GameEnums.status_name(sid)
		if sid == GameEnums.Status.POISON:
			out.append("%s %d 层（攻防 -%d%%，不衰减）" % [sname, stacks, unit.get_poison_reduction_percent()])
		elif sid == GameEnums.Status.VULNERABLE:
			out.append("%s %d 回合（受击伤害 +25%%）" % [sname, stacks])
		else:
			out.append("%s %d 层（%s）" % [sname, stacks, GameEnums.status_description(sid)])
	return out


func _build_ult_window_overlay() -> void:
	_ult_window_backdrop = ColorRect.new()
	_ult_window_backdrop.name = "UltWindowOverlay"
	_ult_window_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ult_window_backdrop.color = Color(0.02, 0.03, 0.06, 0.66)
	_ult_window_backdrop.z_index = 70
	_ult_window_backdrop.visible = false
	add_child(_ult_window_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ult_window_backdrop.add_child(center)

	var banner := _make_clean_panel(Color(0.06, 0.10, 0.16, 0.97), Color(0.38, 0.90, 1.0, 0.90), 2, 6)
	banner.custom_minimum_size = Vector2(690.0, 236.0)
	center.add_child(banner)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 12)
	banner.add_child(vbox)

	var headline := Label.new()
	headline.text = "◆ —— 管理员紧急中断（OVERRIDE）反制窗口 —— ◆"
	headline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	headline.add_theme_font_size_override("font_size", 21)
	headline.add_theme_color_override("font_color", Color(0.62, 0.96, 1.0))
	vbox.add_child(headline)

	_ult_window_info_label = Label.new()
	_ult_window_info_label.text = "最高权限已就绪！敌方即将执行指令，可强行插队拉起 +12 护盾并令目标停机冻结。"
	_ult_window_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ult_window_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ult_window_info_label.add_theme_font_size_override("font_size", 14)
	_ult_window_info_label.add_theme_color_override("font_color", Color(0.88, 0.94, 1.0))
	vbox.add_child(_ult_window_info_label)

	var target_row := HBoxContainer.new()
	target_row.alignment = BoxContainer.ALIGNMENT_CENTER
	target_row.add_theme_constant_override("separation", 12)
	vbox.add_child(target_row)

	_ult_window_target_label = Label.new()
	_ult_window_target_label.text = "锁定中断目标：—"
	_ult_window_target_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ult_window_target_label.add_theme_font_size_override("font_size", 13)
	_ult_window_target_label.add_theme_color_override("font_color", Color(0.55, 0.96, 0.82))
	target_row.add_child(_ult_window_target_label)

	_ult_window_switch_target_btn = Button.new()
	_ult_window_switch_target_btn.text = "切换目标"
	_ult_window_switch_target_btn.custom_minimum_size = Vector2(92.0, 28.0)
	_ult_window_switch_target_btn.add_theme_font_size_override("font_size", 12)
	_ult_window_switch_target_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_clean_button(_ult_window_switch_target_btn, Color(0.14, 0.20, 0.30), Color(0.20, 0.30, 0.44), Color(0.10, 0.14, 0.22), Color(0.48, 0.72, 0.94, 0.65), 1, Color.WHITE)
	_ult_window_switch_target_btn.pressed.connect(_on_switch_ult_target_pressed)
	target_row.add_child(_ult_window_switch_target_btn)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 20)
	vbox.add_child(btn_row)

	_ult_window_cast_btn = Button.new()
	_ult_window_cast_btn.name = "UltWindowCastButton"
	_ult_window_cast_btn.text = "◆ 立刻回合外触发 Override"
	_ult_window_cast_btn.custom_minimum_size = Vector2(276.0, 48.0)
	_ult_window_cast_btn.add_theme_font_size_override("font_size", 15)
	_ult_window_cast_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_clean_button(_ult_window_cast_btn, Color(0.10, 0.44, 0.64), Color(0.14, 0.56, 0.80), Color(0.08, 0.34, 0.50), Color(0.62, 0.96, 1.0), 2, Color.WHITE)
	_ult_window_cast_btn.pressed.connect(_on_ult_window_cast_pressed)
	btn_row.add_child(_ult_window_cast_btn)

	_ult_window_skip_btn = Button.new()
	_ult_window_skip_btn.name = "UltWindowSkipButton"
	_ult_window_skip_btn.text = "跳过，继续敌方回合"
	_ult_window_skip_btn.custom_minimum_size = Vector2(226.0, 48.0)
	_ult_window_skip_btn.add_theme_font_size_override("font_size", 14)
	_ult_window_skip_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_clean_button(_ult_window_skip_btn, Color(0.16, 0.18, 0.24), Color(0.22, 0.25, 0.34), Color(0.12, 0.14, 0.18), Color(0.52, 0.58, 0.68, 0.60), 1, Color(0.90, 0.92, 0.96))
	_ult_window_skip_btn.pressed.connect(_on_ult_window_skip_pressed)
	btn_row.add_child(_ult_window_skip_btn)


# === 角色序列帧动作驱动 ===
func _play_hero_anim(anim_name: String) -> void:
	if hero_sprite == null or not is_instance_valid(hero_sprite) or hero_sprite.sprite_frames == null:
		return
	if hero_sprite.sprite_frames.has_animation(anim_name):
		hero_sprite.play(anim_name)
	elif hero_sprite.sprite_frames.has_animation("idle"):
		hero_sprite.play("idle")


func _play_proxy_anim(anim_name: String) -> void:
	if proxy_sprite == null or not is_instance_valid(proxy_sprite) or proxy_sprite.sprite_frames == null:
		return
	if proxy_sprite.sprite_frames.has_animation(anim_name):
		proxy_sprite.play(anim_name)
	elif proxy_sprite.sprite_frames.has_animation("idle"):
		proxy_sprite.play("idle")


func _on_hero_anim_finished() -> void:
	if hero_sprite != null and hero_sprite.animation != "idle":
		_play_hero_anim("idle")


func _on_proxy_anim_finished() -> void:
	if proxy_sprite != null and proxy_sprite.animation != "idle":
		_play_proxy_anim("idle")


func _on_vfx_hero_cast() -> void:
	_play_hero_anim("work")


func _on_vfx_proxy_attack() -> void:
	_play_proxy_anim("atk")


func _on_vfx_proxy_hit() -> void:
	_play_proxy_anim("hit")
	_play_hero_anim("hit")


func _on_vfx_enemy_attack(enemy_idx: int) -> void:
	if _enemy_anim_sprites.has(enemy_idx):
		var anim_sp: AnimatedSprite2D = _enemy_anim_sprites[enemy_idx]
		if anim_sp != null and is_instance_valid(anim_sp) and anim_sp.sprite_frames != null:
			if anim_sp.sprite_frames.has_animation("atk"):
				anim_sp.play("atk")


# === VFX 锚点回调 ===
func _vfx_get_player_center() -> Vector2:
	if proxy_sprite != null and is_instance_valid(proxy_sprite):
		return proxy_sprite.global_position - global_position
	if _ally_stage != null and is_instance_valid(_ally_stage):
		var rect: Rect2 = _ally_stage.get_global_rect()
		if rect.size.x > 1.0:
			return rect.get_center() - global_position
	return Vector2(size.x * 0.24, size.y * 0.48)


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
	if _enemy_stage != null and is_instance_valid(_enemy_stage):
		var area_rect: Rect2 = _enemy_stage.get_global_rect()
		if area_rect.size.x > 1.0:
			return area_rect.get_center() - global_position
	return Vector2(size.x * 0.72, size.y * 0.44)


func _vfx_get_hand_center() -> Vector2:
	if _hand_panel != null and is_instance_valid(_hand_panel):
		var rect: Rect2 = _hand_panel.get_global_rect()
		if rect.size.x > 1.0:
			return rect.get_center() - global_position
	return Vector2(size.x * 0.50, size.y * 0.84)


func _vfx_get_player_control() -> Control:
	if _ally_stage != null and is_instance_valid(_ally_stage):
		return _ally_stage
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
		_speed_button.text = "⚡ 2x"
	else:
		vfx_layer.speed_scale = 1.0
		_speed_button.text = "⚡ 1x"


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
			_ult_window_info_label.text = "管理员紧急中断已就绪！可立即回合外拉起 +12 护盾，并对目标造成 10 点休眠协议伤 + 1 层停机冻结。"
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
		_ult_window_target_label.text = "锁定中断目标：无"
		if _ult_window_switch_target_btn != null:
			_ult_window_switch_target_btn.visible = false
		return
	var target: CombatUnit = engine.enemies[selected_target_idx]
	_ult_window_target_label.text = "锁定中断目标：%s（耐久 %d/%d · %s）" % [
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
	_layout_greenhouse_bg()

	# 顶部信息
	_title_label.text = "◆ %s" % engine.encounter_title
	_turn_label.text = "第 %d 回合 · %s" % [engine.turn_number, _phase_label(engine.phase)]
	_draw_count_label.text = "%d" % engine.draw_pile.size()
	_discard_count_label.text = "%d" % engine.discard_pile.size()
	_exhaust_count_label.text = "%d" % engine.exhaust_pile.size()
	_turn_draw_label.text = "每回抽%d" % engine.turn_draw_count

	# 动态事件横幅
	if engine.battle_event == GameEnums.BattleEvent.CORRUPTION:
		_set_clean_panel_colors(_event_panel, Color(0.28, 0.08, 0.18, 0.84), Color(0.96, 0.36, 0.58, 0.80))
		_event_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.94))
		var txt: String = "⚠ 【备份重启】残骸被失控网络接管，阵亡后将重启为【暴走机骸】继续战斗！"
		if not _weaken_summary_text.is_empty():
			txt += " ｜ " + _weaken_summary_text
		_event_label.text = txt
	else:
		_set_clean_panel_colors(_event_panel, Color(0.08, 0.11, 0.16, 0.72), Color(0.46, 0.62, 0.78, 0.32))
		_event_label.add_theme_color_override("font_color", Color(0.84, 0.92, 0.98))
		if not _weaken_summary_text.is_empty():
			_event_label.text = "◆ %s" % _weaken_summary_text
		else:
			_event_label.text = "LAYER 01 · 仿真生态温室 ｜ 战场事件：%s" % GameEnums.event_name(engine.battle_event)

	# 友方无底板血条、贴图底边水/火计数、右侧从下往上堆叠异常
	if engine.player != null:
		_player_hp_bar.max_value = maxf(1.0, float(engine.player.max_hp))
		_player_hp_bar.value = float(engine.player.hp)
		_player_hp_label.text = "%d/%d" % [engine.player.hp, engine.player.max_hp]
		_player_block_label.text = "%d" % engine.player.block
		_player_shield_box.visible = engine.player.block > 0
		_populate_frameless_gauges(_player_gauge_box, engine.player)
		_populate_frameless_status_stack(_player_status_box, engine.player)

	_populate_active_engines()

	_energy_label.text = "%d / %d" % [engine.energy, engine.max_energy]
	_ult_bar.max_value = maxf(1.0, float(engine.ult_max))
	_ult_bar.value = float(engine.ult_charge)
	_ult_label.text = "中断充能 %d/%d" % [engine.ult_charge, engine.ult_max]

	var locked: bool = _is_input_locked_by_vfx()
	var can_ult: bool = engine.can_cast_ultimate() and not locked
	if _ult_icon_rect != null:
		_ult_icon_rect.texture = AssetRegistry.get_battle_icon("ult_ready_glow" if engine.can_cast_ultimate() else "ult_gauge_frame")
	_ult_button.disabled = not can_ult
	if can_ult:
		_style_clean_button(_ult_button, Color(0.10, 0.44, 0.64, 0.95), Color(0.14, 0.56, 0.80), Color(0.08, 0.32, 0.48), Color(0.62, 0.96, 1.0), 2, Color.WHITE)
	else:
		_style_clean_button(_ult_button, Color(0.10, 0.12, 0.18, 0.82), Color(0.10, 0.12, 0.18, 0.82), Color(0.10, 0.12, 0.18, 0.82), Color(0.32, 0.38, 0.48, 0.42), 1, Color(0.54, 0.60, 0.70))

	# 敌方舞台
	_rebuild_enemies()

	# 手牌区（放大重叠排布）
	_rebuild_hand()

	# 结束回合按钮
	_end_turn_button.disabled = locked or (engine.phase != "PLAYER_TURN")

	# 同步回合外窗口可见性
	if engine.phase == "ENEMY_ULT_WINDOW":
		_ult_window_backdrop.visible = true
		_update_ult_window_target_text()
	else:
		_ult_window_backdrop.visible = false

	# 若悬停浮窗处于开启状态，实时同步其数值
	if _hovered_unit_kind == "player":
		show_player_hover_tooltip()
	elif _hovered_unit_kind == "enemy":
		if _hovered_enemy_idx >= 0 and _hovered_enemy_idx < engine.enemies.size() and engine.enemies[_hovered_enemy_idx].is_alive():
			show_enemy_hover_tooltip(_hovered_enemy_idx)
		else:
			hide_unit_hover_tooltip()

	_refresh_log()


## 贴图最底边：无底板、仅 SVG 图标 + 纯数字（无分数斜杠）的水/火计数显示
func _populate_frameless_gauges(container: HBoxContainer, unit: CombatUnit) -> void:
	for child: Node in container.get_children():
		child.queue_free()

	if unit == null:
		return
	if unit.water_gauge > 0:
		container.add_child(_make_icon_number_pair("gauge_water", unit.water_gauge, Color(0.52, 0.94, 1.0), 19.0))
	if unit.fire_gauge > 0:
		container.add_child(_make_icon_number_pair("gauge_fire", unit.fire_gauge, Color(1.0, 0.60, 0.30), 19.0))


## 角色贴图右侧边缘：无底板、从下往上纵向堆叠、仅状态 SVG 图标 + 纯数字
func _populate_frameless_status_stack(container: VBoxContainer, unit: CombatUnit) -> void:
	for child: Node in container.get_children():
		child.queue_free()

	if unit == null:
		return
	# 收集全部活跃异常状态（保持稳定顺序，ALIGNMENT_END 实现从下往上堆叠）
	var ordered_statuses: Array[int] = [
		GameEnums.Status.FREEZE,
		GameEnums.Status.BURN,
		GameEnums.Status.POISON,
		GameEnums.Status.BLEED,
		GameEnums.Status.VULNERABLE,
		GameEnums.Status.SILENCE,
		GameEnums.Status.HALLUCINATION,
	]
	var active_ids: Array[int] = []
	for sid: int in ordered_statuses:
		if unit.get_status(sid) > 0:
			active_ids.append(sid)
	# 反转插入，使首个状态落在最下方，后续状态逐个向上堆叠
	for idx: int in range(active_ids.size() - 1, -1, -1):
		var sid: int = active_ids[idx]
		var stacks: int = unit.get_status(sid)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var st_tex: Texture2D = AssetRegistry.get_status_icon(sid)
		if st_tex != null:
			var tr := TextureRect.new()
			tr.texture = st_tex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.custom_minimum_size = Vector2(20.0, 20.0)
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(tr)

		var num_lbl := _make_outlined_label("%d" % stacks, 13, _status_color(sid).lightened(0.24))
		row.add_child(num_lbl)
		container.add_child(row)


func _make_icon_number_pair(icon_key: String, value: int, num_col: Color, icon_sz: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tr := _make_svg_icon(icon_key, icon_sz)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(tr)
	var num_lbl := _make_outlined_label("%d" % value, 14, num_col)
	row.add_child(num_lbl)
	return row


func _populate_active_engines() -> void:
	for child: Node in _player_engines_box.get_children():
		child.queue_free()

	var engine_ids: Array[String] = engine.get_active_engine_ids()
	if engine.next_attack_double:
		_player_engines_box.add_child(_make_outlined_label("⚡攻×2", 11, Color(1.0, 0.88, 0.36)))
	if engine.fire_double_this_turn:
		_player_engines_box.add_child(_make_outlined_label("🔥过载×2", 11, Color(1.0, 0.56, 0.28)))
	if engine.player_flat_dr > 0:
		_player_engines_box.add_child(_make_outlined_label("🌿减伤-%d" % engine.player_flat_dr, 11, Color(0.46, 0.94, 0.62)))

	for eid: String in engine_ids:
		var col: Color = _engine_badge_color(eid).lightened(0.22)
		var suffix: String = " %d/4" % (engine.physical_bleed_counter % 4) if eid == "physical_draw" else ""
		_player_engines_box.add_child(_make_outlined_label("◆%s%s" % [GameEnums.engine_name(eid), suffix], 11, col))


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


func _rebuild_enemies() -> void:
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
	_enemy_anim_sprites.clear()

	var alive_count: int = 0
	for i: int in range(engine.enemies.size()):
		var enemy: CombatUnit = engine.enemies[i]
		if not enemy.is_alive():
			continue
		alive_count += 1
		var slot := _create_enemy_slot(enemy, i)
		_enemies_container.add_child(slot)
		_enemy_card_controls[i] = slot

	if alive_count == 0:
		var done_lbl := _make_outlined_label("◆ 扇区威胁已全部清除", 22, Color(0.52, 0.96, 0.78))
		_enemies_container.add_child(done_lbl)


func _create_enemy_slot(enemy: CombatUnit, idx: int) -> Control:
	var is_selected: bool = (idx == selected_target_idx)
	var is_boss: bool = (enemy.enemy_data != null and enemy.enemy_data.is_boss)
	var slot_w: float = 276.0 if is_boss else 238.0
	var slot_h: float = 398.0

	var slot := Control.new()
	slot.name = "EnemySlot_%d" % idx
	slot.custom_minimum_size = Vector2(slot_w, slot_h)
	slot.size = Vector2(slot_w, slot_h)
	slot.mouse_filter = Control.MOUSE_FILTER_PASS
	slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var captured_idx: int = idx
	slot.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				selected_target_idx = captured_idx
				refresh()
	)
	slot.mouse_entered.connect(func() -> void: show_enemy_hover_tooltip(captured_idx))
	slot.mouse_exited.connect(func() -> void:
		if _hovered_unit_kind == "enemy" and _hovered_enemy_idx == captured_idx:
			hide_unit_hover_tooltip()
	)

	var sprite_w: float = 216.0 if is_boss else 176.0
	var sprite_h: float = 236.0 if is_boss else 196.0
	var sprite_x: float = (slot_w - 48.0 - sprite_w) * 0.5 + 8.0
	var feet_y: float = 352.0 # 对齐温室道路平面（stage_top 52 + enemy_stage_top 44 + 352 = screen_y 448！）
	var sprite_y: float = feet_y - sprite_h

	# 地面接触投影 + 锁定目标微光圈（无厚重矩形框）
	var ground_shadow := _GroundShadowNode.new()
	var ring_col: Color = Color(1.0, 0.84, 0.30, 0.90) if is_selected else Color(0.0, 0.0, 0.0, 0.0)
	ground_shadow.setup_shadows([{
		"center": Vector2(sprite_x + sprite_w * 0.5, feet_y - 2.0),
		"rx": 64.0 if is_boss else 52.0,
		"ry": 14.0 if is_boss else 11.5,
		"ring_color": ring_col,
	}])
	ground_shadow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ground_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(ground_shadow)

	# 1. 头顶极简无厚框意图指示（SVG 图标 + 简洁文字，选中目标配金色菱形）
	var intent: Dictionary = enemy.current_intent
	var intent_type: int = int(intent.get("type", GameEnums.EnemyIntentType.ATTACK))
	var intent_row := HBoxContainer.new()
	intent_row.position = Vector2(sprite_x - 8.0, maxf(4.0, sprite_y - 28.0))
	intent_row.size = Vector2(sprite_w + 16.0, 24.0)
	intent_row.alignment = BoxContainer.ALIGNMENT_CENTER
	intent_row.add_theme_constant_override("separation", 5)
	intent_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(intent_row)

	if is_selected:
		intent_row.add_child(_make_outlined_label("◆", 13, Color(1.0, 0.86, 0.34)))

	var intent_tex: Texture2D = AssetRegistry.get_intent_icon(intent_type)
	if intent_tex != null:
		var it_rect := TextureRect.new()
		it_rect.texture = intent_tex
		it_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		it_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		it_rect.custom_minimum_size = Vector2(18.0, 18.0)
		it_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		intent_row.add_child(it_rect)

	var intent_col: Color = Color(1.0, 0.90, 0.72) if intent_type == GameEnums.EnemyIntentType.SUMMON else Color(0.98, 0.96, 0.92)
	intent_row.add_child(_make_outlined_label(engine.get_effective_intent_text(enemy), 12, intent_col))

	# 2. 敌人贴图矩形容器（双脚紧贴 feet_y 道路平面！）
	var visual_holder := Control.new()
	visual_holder.name = "EnemyVisualRect"
	visual_holder.position = Vector2(sprite_x, sprite_y)
	visual_holder.size = Vector2(sprite_w, sprite_h)
	visual_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(visual_holder)

	var anim_prefix: String = enemy.enemy_data.anim_prefix if enemy.enemy_data != null else ""
	var sprite_key: String = enemy.enemy_data.sprite_key if enemy.enemy_data != null else "enemy_drone_orb"

	if anim_prefix == "boss_flora":
		var flora_sp := AnimatedSprite2D.new()
		flora_sp.name = "BossFloraSprite"
		var flora_frames: SpriteFrames = AssetRegistry.build_sprite_frames({
			"idle": "boss_flora_idle",
			"atk": "boss_flora_atk",
		})
		flora_sp.sprite_frames = flora_frames
		flora_sp.scale = Vector2(0.45, 0.45)
		flora_sp.position = Vector2(sprite_w * 0.5, sprite_h * 0.54)
		flora_sp.animation_finished.connect(func() -> void:
			if is_instance_valid(flora_sp) and flora_sp.animation != "idle":
				flora_sp.play("idle")
		)
		visual_holder.add_child(flora_sp)
		if flora_frames.has_animation("idle"):
			flora_sp.play("idle")
		_enemy_anim_sprites[idx] = flora_sp
	else:
		var sp_rect := TextureRect.new()
		sp_rect.name = "EnemySpriteRect"
		sp_rect.texture = AssetRegistry.get_sprite_texture(sprite_key)
		sp_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sp_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sp_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sp_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		visual_holder.add_child(sp_rect)

	# 3. 敌人贴图最底边：无底板水/火计数（仅图标 + 纯数字，无分数斜杠！）
	var enemy_gauge_box := HBoxContainer.new()
	enemy_gauge_box.name = "EnemyGaugeBox"
	enemy_gauge_box.position = Vector2(sprite_x, feet_y - 24.0)
	enemy_gauge_box.size = Vector2(sprite_w, 24.0)
	enemy_gauge_box.alignment = BoxContainer.ALIGNMENT_CENTER
	enemy_gauge_box.add_theme_constant_override("separation", 12)
	enemy_gauge_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(enemy_gauge_box)
	_populate_frameless_gauges(enemy_gauge_box, enemy)

	# 4. 敌人贴图右侧边缘：无底板、从下往上堆叠其余异常状态（仅图标 + 纯数字！）
	var enemy_status_stack := VBoxContainer.new()
	enemy_status_stack.name = "EnemyStatusStack"
	enemy_status_stack.position = Vector2(sprite_x + sprite_w + 2.0, sprite_y + 10.0)
	enemy_status_stack.size = Vector2(54.0, sprite_h - 14.0)
	enemy_status_stack.alignment = BoxContainer.ALIGNMENT_END
	enemy_status_stack.add_theme_constant_override("separation", 4)
	enemy_status_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(enemy_status_stack)
	_populate_frameless_status_stack(enemy_status_stack, enemy)

	# 5. 敌人脚下极简无底板裸血条 + 紧凑数字与小护盾（彻底隐藏常驻敌人名称！）
	var hp_row := HBoxContainer.new()
	hp_row.name = "EnemyFramelessHpRow"
	hp_row.position = Vector2(sprite_x + 4.0, feet_y + 10.0)
	hp_row.size = Vector2(sprite_w - 8.0, 18.0)
	hp_row.add_theme_constant_override("separation", 5)
	hp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(hp_row)

	var hp_bar := _make_bar(Color(0.88, 0.26, 0.34), Color(0.08, 0.08, 0.12, 0.78), 9.0)
	hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hp_bar.max_value = maxf(1.0, float(enemy.max_hp))
	hp_bar.value = float(enemy.hp)
	hp_row.add_child(hp_bar)

	hp_row.add_child(_make_outlined_label("%d/%d" % [enemy.hp, enemy.max_hp], 11, Color(1.0, 0.90, 0.92)))

	if enemy.block > 0:
		var blk_box := HBoxContainer.new()
		blk_box.add_theme_constant_override("separation", 2)
		blk_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		blk_box.add_child(_make_svg_icon("shield", 14.0))
		blk_box.add_child(_make_outlined_label("%d" % enemy.block, 11, Color(0.48, 0.90, 1.0)))
		hp_row.add_child(blk_box)

	return slot


# === 底部放大重叠折叠手牌区 ===
func set_hovered_hand_index(idx: int, instant: bool = false) -> void:
	if idx < -1 or idx >= _hand_cards.size():
		_hovered_hand_idx = -1
	else:
		_hovered_hand_idx = idx
	if instant:
		_apply_hand_visual_targets(1.0)


func _rebuild_hand() -> void:
	for child: Node in _hand_container.get_children():
		child.queue_free()
	_hand_cards.clear()
	_hand_base_pos.clear()
	_hand_base_rot.clear()
	_hovered_hand_idx = -1

	var player_silenced: bool = (engine.player != null and engine.player.get_status(GameEnums.Status.SILENCE) > 0)
	var vfx_locked: bool = _is_input_locked_by_vfx()

	for i: int in range(engine.hand.size()):
		var card: CardData = engine.hand[i]
		var playable: bool = engine.can_play_card(i) and not vfx_locked
		var blocked_by_silence: bool = player_silenced and (not card.is_basic_attack)
		var card_widget := _create_card_widget(card, i, playable, blocked_by_silence, vfx_locked)
		_hand_container.add_child(card_widget)
		_hand_cards.append(card_widget)

	_layout_hand_cards(true)


func _layout_hand_cards(instant: bool) -> void:
	var n: int = _hand_cards.size()
	_hand_base_pos.clear()
	_hand_base_rot.clear()
	if n == 0:
		return

	var avail_w: float = maxf(_hand_panel.size.x, maxf(size.x - 444.0, 760.0))
	var avail_h: float = maxf(_hand_panel.size.y, 270.0)
	var card_w: float = HAND_CARD_SIZE.x
	var card_h: float = HAND_CARD_SIZE.y

	# 折叠重叠步长：5 张牌自然重叠约 58px，多牌自动收紧保持居中无滚动条
	var stride: float = 130.0
	if n > 1:
		var max_stride: float = (avail_w - card_w - 16.0) / float(n - 1)
		stride = clampf(minf(130.0, max_stride), 62.0, 130.0)

	var total_w: float = card_w + stride * float(n - 1)
	var start_x: float = (avail_w - total_w) * 0.5
	# 静息时所有手牌（含两侧弧度牌）底边完整留在 720px 视口内，绝不切底边或末行描述；悬停再上抬 46px
	var rest_base_y: float = avail_h - card_h - 14.0

	for i: int in range(n):
		var norm: float = 0.0
		if n > 1:
			norm = (float(i) - float(n - 1) * 0.5) / (float(n - 1) * 0.5)
		var arc_y: float = norm * norm * 10.0
		var rot_deg: float = norm * 3.6
		var base_p := Vector2(start_x + float(i) * stride, rest_base_y + arc_y)
		_hand_base_pos.append(base_p)
		_hand_base_rot.append(rot_deg)

		var ctrl: Control = _hand_cards[i]
		ctrl.size = HAND_CARD_SIZE
		ctrl.pivot_offset = Vector2(card_w * 0.5, card_h * 0.85)
		if instant:
			ctrl.position = base_p
			ctrl.rotation_degrees = rot_deg
			ctrl.scale = Vector2.ONE
			ctrl.z_index = i + 1

	if instant and _hovered_hand_idx >= 0:
		_apply_hand_visual_targets(1.0)


func _animate_hand_cards(delta: float) -> void:
	if _hand_cards.is_empty() or _hand_base_pos.size() != _hand_cards.size():
		return
	var weight: float = clampf(delta * 15.0, 0.0, 1.0)
	_apply_hand_visual_targets(weight)


func _apply_hand_visual_targets(weight: float) -> void:
	var n: int = _hand_cards.size()
	for i: int in range(n):
		var ctrl: Control = _hand_cards[i]
		if ctrl == null or not is_instance_valid(ctrl):
			continue
		var is_hov: bool = (i == _hovered_hand_idx)
		var target_pos: Vector2 = _hand_base_pos[i]
		var target_rot: float = _hand_base_rot[i]
		var target_scale := Vector2.ONE

		if is_hov:
			target_pos = Vector2(_hand_base_pos[i].x, _hand_base_pos[i].y - HAND_HOVER_LIFT)
			target_rot = 0.0
			target_scale = Vector2(HAND_HOVER_SCALE, HAND_HOVER_SCALE)
			ctrl.z_index = 40
		else:
			# 悬停某张牌时，两侧相邻牌轻微向两边让位便于阅读
			if _hovered_hand_idx >= 0:
				var diff: int = i - _hovered_hand_idx
				if diff < 0:
					target_pos.x -= maxf(0.0, 26.0 - float(absi(diff) - 1) * 10.0)
				elif diff > 0:
					target_pos.x += maxf(0.0, 26.0 - float(absi(diff) - 1) * 10.0)
			ctrl.z_index = i + 1

		ctrl.position = ctrl.position.lerp(target_pos, weight)
		ctrl.rotation_degrees = lerpf(ctrl.rotation_degrees, target_rot, weight)
		ctrl.scale = ctrl.scale.lerp(target_scale, weight)


func _create_card_widget(
	card: CardData,
	hand_idx: int,
	playable: bool,
	blocked_by_silence: bool,
	vfx_locked: bool
) -> Control:
	var elem_col: Color = GameEnums.element_color(card.element)
	var card_w: float = HAND_CARD_SIZE.x
	var card_h: float = HAND_CARD_SIZE.y

	var root_btn := Button.new()
	root_btn.name = "HandCard_%d" % hand_idx
	root_btn.flat = true
	root_btn.size = Vector2(card_w, card_h)
	root_btn.custom_minimum_size = Vector2(card_w, card_h)
	root_btn.clip_contents = true
	root_btn.disabled = not playable
	root_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if playable else Control.CURSOR_ARROW
	if not playable and not vfx_locked:
		root_btn.modulate = Color(0.62, 0.64, 0.70, 0.88)

	var empty_sb := StyleBoxEmpty.new()
	for st: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		root_btn.add_theme_stylebox_override(st, empty_sb)

	# 上半窗口底色（按属性色淡雅着色，衬托真实 card_frame.png 透明窗）
	var art_bg := ColorRect.new()
	art_bg.position = Vector2(22.0, 24.0)
	art_bg.size = Vector2(144.0, 106.0)
	art_bg.color = Color(elem_col.r * 0.24 + 0.06, elem_col.g * 0.24 + 0.07, elem_col.b * 0.24 + 0.10, 0.95)
	art_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_btn.add_child(art_bg)

	# 真实卡牌画框（card_frame.png，放大至 188×262 宽敞清晰）
	var frame_rect := TextureRect.new()
	frame_rect.texture = AssetRegistry.get_card_ui_texture("card_frame")
	frame_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame_rect.stretch_mode = TextureRect.STRETCH_SCALE
	frame_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_btn.add_child(frame_rect)

	# 左上六边形晶核内的能量数字
	var cost_lbl := Label.new()
	cost_lbl.text = "%d" % card.cost
	cost_lbl.position = Vector2(16.0, 18.0)
	cost_lbl.size = Vector2(30.0, 30.0)
	cost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cost_lbl.add_theme_font_size_override("font_size", 15)
	cost_lbl.add_theme_color_override("font_color", Color(0.06, 0.10, 0.16) if playable else Color(0.28, 0.30, 0.34))
	cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_btn.add_child(cost_lbl)

	# 上半窗内容：属性协议标识 + [优先加载]/[独有协议] 真实 SVG 标牌 + 机制标签（字号克制不放大）
	var upper_v := VBoxContainer.new()
	upper_v.position = Vector2(28.0, 34.0)
	upper_v.size = Vector2(132.0, 90.0)
	upper_v.clip_contents = true
	upper_v.alignment = BoxContainer.ALIGNMENT_CENTER
	upper_v.add_theme_constant_override("separation", 5)
	upper_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_btn.add_child(upper_v)

	var elem_lbl := Label.new()
	elem_lbl.text = "◆ %s" % GameEnums.element_name(card.element)
	elem_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	elem_lbl.add_theme_font_size_override("font_size", 10)
	elem_lbl.add_theme_color_override("font_color", elem_col.lightened(0.32))
	elem_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	upper_v.add_child(elem_lbl)

	var svg_tags_row := HBoxContainer.new()
	svg_tags_row.alignment = BoxContainer.ALIGNMENT_CENTER
	svg_tags_row.add_theme_constant_override("separation", 5)
	svg_tags_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	upper_v.add_child(svg_tags_row)

	if card.is_opener:
		var op_tex: Texture2D = AssetRegistry.get_card_ui_texture("tag_opener")
		if op_tex != null:
			var op_tr := TextureRect.new()
			op_tr.texture = op_tex
			op_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			op_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			op_tr.custom_minimum_size = Vector2(46.0, 18.0)
			op_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			svg_tags_row.add_child(op_tr)
	if card.is_unique:
		var uq_tex: Texture2D = AssetRegistry.get_card_ui_texture("tag_unique")
		if uq_tex != null:
			var uq_tr := TextureRect.new()
			uq_tr.texture = uq_tex
			uq_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			uq_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			uq_tr.custom_minimum_size = Vector2(46.0, 18.0)
			uq_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			svg_tags_row.add_child(uq_tr)

	var tags: Array[String] = []
	if card.is_engine_card:
		tags.append("★常驻协议")
	if card.hit_count > 1:
		tags.append("×%d段" % card.hit_count)
	if card.element_gauge_add > 0 and (card.element == GameEnums.Element.WATER or card.element == GameEnums.Element.FIRE):
		tags.append("+%d%s" % [card.element_gauge_add, GameEnums.element_short_name(card.element)])
	if card.poison_scale_per_stack > 0:
		tags.append("错乱×%d" % card.poison_scale_per_stack)
	if card.refund_on_bleed:
		tags.append("裂解退能")
	if blocked_by_silence:
		tags = ["【静默禁打】"]

	if not tags.is_empty():
		var tag_lbl := Label.new()
		tag_lbl.text = " ".join(tags)
		tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag_lbl.add_theme_font_size_override("font_size", 10)
		tag_lbl.add_theme_color_override("font_color", Color(1.0, 0.44, 0.50) if blocked_by_silence else Color(1.0, 0.88, 0.44))
		tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		upper_v.add_child(tag_lbl)

	# 中部奶油色卡名横条（保持小而精致的 10px 字号）
	var name_clip := Control.new()
	name_clip.position = Vector2(24.0, 138.0)
	name_clip.size = Vector2(140.0, 22.0)
	name_clip.clip_contents = true
	name_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_btn.add_child(name_clip)

	var name_lbl := Label.new()
	name_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_size_override("font_size", 10)
	name_lbl.add_theme_color_override("font_color", Color(0.11, 0.13, 0.17))
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.text = card.card_name
	name_clip.add_child(name_lbl)

	# 下半宽敞暗蓝屏区（134×74 宽敞空间 + 保持 9px 精致小字号，完整展示全部描述绝不截断！）
	var desc_clip := Control.new()
	desc_clip.name = "CardDescClip"
	desc_clip.position = Vector2(27.0, 165.0)
	desc_clip.size = Vector2(134.0, 74.0)
	desc_clip.clip_contents = true
	desc_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_btn.add_child(desc_clip)

	var desc_lbl := Label.new()
	desc_lbl.name = "CardDescLabel"
	desc_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	desc_lbl.clip_text = true
	desc_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	desc_lbl.add_theme_font_size_override("font_size", 9)
	desc_lbl.add_theme_color_override("font_color", Color(0.88, 0.94, 0.99))
	desc_lbl.add_theme_constant_override("line_spacing", 2)
	desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc_lbl.text = card.description
	desc_clip.add_child(desc_lbl)

	# 悬停置顶弹出抬升 + 点击直接出牌
	var captured_idx: int = hand_idx
	root_btn.mouse_entered.connect(func() -> void:
		_hovered_hand_idx = captured_idx
	)
	root_btn.mouse_exited.connect(func() -> void:
		if _hovered_hand_idx == captured_idx:
			_hovered_hand_idx = -1
	)
	root_btn.pressed.connect(func() -> void:
		if engine != null and not _is_input_locked_by_vfx():
			_ensure_valid_target()
			engine.play_card(captured_idx, selected_target_idx)
	)

	return root_btn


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
			return "指令阶段"
		"ENEMY_ULT_WINDOW":
			return "Override 中断窗口"
		"ENEMY_TURN":
			return "敌方执行"
		"VICTORY":
			return "扇区清除"
		"DEFEAT":
			return "连接中断"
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


func _make_svg_icon(icon_key: String, sz: float) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = AssetRegistry.get_battle_icon(icon_key)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(sz, sz)
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return tr


func _make_hud_num(text: String, col: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", col)
	return lbl


func _make_outlined_label(text: String, font_size: int, col: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.94))
	lbl.add_theme_constant_override("outline_size", 3)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl


func _make_clean_panel(bg_col: Color, border_col: Color, border_w: int, radius: int) -> PanelContainer:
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
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	p.add_theme_stylebox_override("panel", sb)
	return p


func _set_clean_panel_colors(panel: PanelContainer, bg_col: Color, border_col: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", sb)


func _make_bar(fill_col: Color, bg_col: Color, height: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0.0, height)
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = bg_col
	bg_sb.border_color = Color(0.02, 0.03, 0.05, 0.92)
	bg_sb.border_width_left = 1
	bg_sb.border_width_right = 1
	bg_sb.border_width_top = 1
	bg_sb.border_width_bottom = 1
	bg_sb.corner_radius_top_left = 2
	bg_sb.corner_radius_top_right = 2
	bg_sb.corner_radius_bottom_left = 2
	bg_sb.corner_radius_bottom_right = 2
	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = fill_col
	fill_sb.corner_radius_top_left = 2
	fill_sb.corner_radius_top_right = 2
	fill_sb.corner_radius_bottom_left = 2
	fill_sb.corner_radius_bottom_right = 2
	bar.add_theme_stylebox_override("background", bg_sb)
	bar.add_theme_stylebox_override("fill", fill_sb)
	return bar


func _style_clean_button(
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


class _GroundShadowNode:
	extends Control

	var _items: Array[Dictionary] = []

	func setup_shadows(items: Array[Dictionary]) -> void:
		_items = items
		queue_redraw()

	func _draw() -> void:
		for item: Dictionary in _items:
			var c: Vector2 = item.get("center", Vector2.ZERO)
			var rx: float = float(item.get("rx", 48.0))
			var ry: float = float(item.get("ry", 11.0))
			var ring_col: Color = item.get("ring_color", Color(0, 0, 0, 0))
			_draw_ellipse(c, rx, ry, Color(0.01, 0.02, 0.03, 0.56))
			if ring_col.a > 0.01:
				_draw_ellipse_ring(c, rx * 1.12, ry * 1.16, ring_col, 2.0)

	func _draw_ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
		var pts := PackedVector2Array()
		for i: int in range(28):
			var a: float = (float(i) / 28.0) * TAU
			pts.append(Vector2(center.x + cos(a) * rx, center.y + sin(a) * ry))
		draw_colored_polygon(pts, col)

	func _draw_ellipse_ring(center: Vector2, rx: float, ry: float, col: Color, width: float) -> void:
		var pts := PackedVector2Array()
		for i: int in range(33):
			var a: float = (float(i) / 32.0) * TAU
			pts.append(Vector2(center.x + cos(a) * rx, center.y + sin(a) * ry))
		draw_polyline(pts, col, width, true)
