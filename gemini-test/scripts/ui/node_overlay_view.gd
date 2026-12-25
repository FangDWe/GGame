class_name NodeOverlayView
extends Control

signal overlay_closed()
signal restart_requested()

const SHOP_BUY_PRICE: int = 40
const SHOP_REGULAR_RELIC_PRICE: int = 55
const SHOP_ENERGY_RELIC_PRICE: int = 70
const SHOP_CORE_RELIC_PRICE: int = 65
const SHOP_REFRESH_BASE_COST: int = 25
const SHOP_REFRESH_COST_STEP: int = 15
const REST_HEAL_AMOUNT: int = 18

const BACKDROP_FRAMED_COLOR := Color(0.02, 0.03, 0.05, 0.84)
const BACKDROP_REWARD_COLOR := Color(0.02, 0.03, 0.05, 0.86)

var _run_state: RunState = null
var _backdrop: ColorRect = null
var _dialog_center: CenterContainer = null
var _dialog_panel: PanelContainer = null
var _frameless_layer: Control = null
var _hover_preview_layer: Control = null
var _hover_preview_panel: Panel = null
var _hover_preview_owner: Control = null

var _title_label: Label = null
var _subtitle_label: Label = null
var _content_box: VBoxContainer = null
var _footer_box: HBoxContainer = null
var _feedback_label: Label = null

# 维护终端（商店）状态（公开变量供自动化测试检验）
var _shop_cards: Array[CardData] = []
var _shop_bought_flags: Array[bool] = []
var _shop_regular_relics: Array[Dictionary] = []
var _shop_regular_bought_flags: Array[bool] = []
var _shop_core_relics: Array[Dictionary] = []
var _shop_core_relic_bought_id: String = ""
var _shop_refresh_cost: int = SHOP_REFRESH_BASE_COST

# 补给箱待选遗物（支持跳过/不拿）
var _pending_treasure_relic: Dictionary = {}

# 追踪当前界面的 CardWidget 列表（供交互与自动化验收）
var _deck_card_widgets: Array[CardWidget] = []
var _reward_card_widgets: Array[CardWidget] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 120
	visible = false
	_build_ui()


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.name = "OverlayBackdrop"
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = BACKDROP_FRAMED_COLOR
	add_child(_backdrop)

	# 1. 常规有框弹窗层（开局选芯 / 牌库编辑 / 休整舱 / 维护终端 / 补给箱 / 胜负结算）
	_dialog_center = CenterContainer.new()
	_dialog_center.name = "FramedDialogCenter"
	_dialog_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_dialog_center)

	_dialog_panel = PanelContainer.new()
	_dialog_panel.name = "FramedDialogPanel"
	_dialog_panel.custom_minimum_size = Vector2(1140.0, 656.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.068, 0.080, 0.112, 0.97)
	sb.border_color = Color(0.58, 0.68, 0.80, 0.42)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	_dialog_panel.add_theme_stylebox_override("panel", sb)
	_dialog_center.add_child(_dialog_panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 8)
	_dialog_panel.add_child(root_vbox)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 22)
	_title_label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
	root_vbox.add_child(_title_label)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0.0, 1.0)
	divider.color = Color(0.56, 0.68, 0.82, 0.25)
	root_vbox.add_child(divider)

	_subtitle_label = Label.new()
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.add_theme_font_size_override("font_size", 13)
	_subtitle_label.add_theme_color_override("font_color", Color(0.74, 0.80, 0.88))
	root_vbox.add_child(_subtitle_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(scroll)

	_content_box = VBoxContainer.new()
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_content_box)

	_feedback_label = Label.new()
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_label.add_theme_font_size_override("font_size", 13)
	_feedback_label.add_theme_color_override("font_color", Color(0.42, 0.92, 0.80))
	root_vbox.add_child(_feedback_label)

	_footer_box = HBoxContainer.new()
	_footer_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_footer_box.add_theme_constant_override("separation", 16)
	root_vbox.add_child(_footer_box)

	# 2. 无框聚焦层（通关卡牌奖励界面：无外层弹窗面板与边框，直接呈现在深黑半透明遮罩之上）
	_frameless_layer = Control.new()
	_frameless_layer.name = "FramelessRewardLayer"
	_frameless_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frameless_layer.visible = false
	add_child(_frameless_layer)

	# 3. 全局非阻塞卡牌放大详情浮窗层（展示放大新版卡牌 + 升级(+)效果对比，永不遮挡 ×/+ 点击）
	_hover_preview_layer = Control.new()
	_hover_preview_layer.name = "CardHoverPreviewLayer"
	_hover_preview_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hover_preview_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_preview_layer.z_index = 60
	add_child(_hover_preview_layer)

	_hover_preview_panel = Panel.new()
	_hover_preview_panel.name = "CardHoverPreviewPanel"
	_hover_preview_panel.size = Vector2(486.0, 304.0)
	_hover_preview_panel.custom_minimum_size = Vector2(486.0, 304.0)
	_hover_preview_panel.clip_contents = true
	_hover_preview_panel.visible = false
	_hover_preview_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var prev_sb := StyleBoxFlat.new()
	prev_sb.bg_color = Color(0.045, 0.060, 0.095, 0.96)
	prev_sb.border_color = Color(0.48, 0.78, 0.96, 0.72)
	prev_sb.border_width_left = 1
	prev_sb.border_width_right = 1
	prev_sb.border_width_top = 1
	prev_sb.border_width_bottom = 1
	prev_sb.corner_radius_top_left = 6
	prev_sb.corner_radius_top_right = 6
	prev_sb.corner_radius_bottom_left = 6
	prev_sb.corner_radius_bottom_right = 6
	prev_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	prev_sb.shadow_size = 10
	_hover_preview_panel.add_theme_stylebox_override("panel", prev_sb)
	_hover_preview_layer.add_child(_hover_preview_panel)


func get_deck_card_widgets() -> Array[CardWidget]:
	return _deck_card_widgets


func get_reward_card_widgets() -> Array[CardWidget]:
	return _reward_card_widgets


func is_frameless_mode() -> bool:
	return _frameless_layer != null and _frameless_layer.visible and (_dialog_center == null or not _dialog_center.visible)


func is_hover_preview_visible() -> bool:
	return _hover_preview_panel != null and _hover_preview_panel.visible


func get_hover_preview_panel() -> Control:
	return _hover_preview_panel


func hide_card_preview() -> void:
	_hover_preview_owner = null
	if _hover_preview_panel != null:
		_hover_preview_panel.visible = false


func _set_presentation_mode(frameless: bool) -> void:
	if _dialog_center != null:
		_dialog_center.visible = not frameless
	if _frameless_layer != null:
		_frameless_layer.visible = frameless
	if _backdrop != null:
		_backdrop.color = BACKDROP_REWARD_COLOR if frameless else BACKDROP_FRAMED_COLOR


func _clear_sections() -> void:
	hide_card_preview()
	_deck_card_widgets.clear()
	_reward_card_widgets.clear()
	for child: Node in _content_box.get_children():
		child.queue_free()
	for child: Node in _footer_box.get_children():
		child.queue_free()
	for child: Node in _frameless_layer.get_children():
		child.queue_free()
	_feedback_label.text = ""
	_feedback_label.add_theme_color_override("font_color", Color(0.42, 0.92, 0.80))
	_title_label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))


func _show_card_hover_preview(card: CardData, anchor_widget: Control, status_badge: String = "") -> void:
	if card == null or _hover_preview_panel == null:
		return
	_hover_preview_owner = anchor_widget

	for child: Node in _hover_preview_panel.get_children():
		_hover_preview_panel.remove_child(child)
		child.queue_free()

	var detail: Dictionary = CardWidget.build_detail_with_upgrade(card)
	var elem_col: Color = GameEnums.element_color(card.element)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 14.0
	hbox.offset_top = 14.0
	hbox.offset_right = -14.0
	hbox.offset_bottom = -14.0
	hbox.add_theme_constant_override("separation", 14)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_preview_panel.add_child(hbox)

	# 左侧：放大版新版卡牌（196×274，顶部对齐，锁定在 304px 浮窗内绝不偏移）
	var big_card := CardWidget.new()
	big_card.name = "PreviewMagnifiedCard"
	big_card.setup(card, Vector2(196.0, 274.0), false)
	big_card.set_dimmed(false)
	big_card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	hbox.add_child(big_card)

	# 右侧：详细属性与升级（+）对比面板（横向并排，总高严格限制在 276px 内）
	var info_v := VBoxContainer.new()
	info_v.custom_minimum_size = Vector2(246.0, 276.0)
	info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info_v.clip_contents = true
	info_v.add_theme_constant_override("separation", 5)
	info_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(info_v)

	var header_lbl := Label.new()
	header_lbl.text = "%s（%d 能）" % [str(detail["name"]), int(detail["cost"])]
	header_lbl.custom_minimum_size = Vector2(244.0, 0.0)
	header_lbl.add_theme_font_size_override("font_size", 16)
	header_lbl.add_theme_color_override("font_color", Color(0.48, 0.98, 0.78) if bool(detail["is_upgraded"]) else Color(0.98, 0.96, 0.90))
	header_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_v.add_child(header_lbl)

	var meta_lbl := Label.new()
	var meta_str: String = "%s · %s" % [str(detail["element_name"]), str(detail["type_name"])]
	if not status_badge.is_empty():
		meta_str += " ｜ %s" % status_badge
	meta_lbl.text = meta_str
	meta_lbl.custom_minimum_size = Vector2(244.0, 0.0)
	meta_lbl.add_theme_font_size_override("font_size", 11)
	meta_lbl.add_theme_color_override("font_color", elem_col.lightened(0.30))
	meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_v.add_child(meta_lbl)

	var sep1 := ColorRect.new()
	sep1.custom_minimum_size = Vector2(244.0, 1.0)
	sep1.color = Color(0.48, 0.64, 0.80, 0.30)
	sep1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_v.add_child(sep1)

	var base_title := Label.new()
	base_title.text = "◆ 当前效果（已升级+）" if bool(detail["is_upgraded"]) else "◆ 基础效果"
	base_title.custom_minimum_size = Vector2(244.0, 0.0)
	base_title.add_theme_font_size_override("font_size", 12)
	base_title.add_theme_color_override("font_color", Color(0.68, 0.88, 1.0))
	base_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_v.add_child(base_title)

	var base_desc := Label.new()
	base_desc.text = str(detail["base_desc"])
	base_desc.custom_minimum_size = Vector2(244.0, 0.0)
	base_desc.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	base_desc.add_theme_font_size_override("font_size", 12)
	base_desc.add_theme_color_override("font_color", Color(0.88, 0.93, 0.98))
	base_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_v.add_child(base_desc)

	var sep2 := ColorRect.new()
	sep2.custom_minimum_size = Vector2(244.0, 1.0)
	sep2.color = Color(0.36, 0.78, 0.62, 0.35)
	sep2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_v.add_child(sep2)

	var upg_title := Label.new()
	upg_title.name = "UpgradePreviewHeader"
	upg_title.text = "★ 升级（+）后效果：%s（%d 能）" % [str(detail["upgraded_name"]), int(detail["upgraded_cost"])]
	upg_title.custom_minimum_size = Vector2(244.0, 0.0)
	upg_title.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	upg_title.add_theme_font_size_override("font_size", 12)
	upg_title.add_theme_color_override("font_color", Color(0.46, 0.98, 0.76))
	upg_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_v.add_child(upg_title)

	var diff_lbl := Label.new()
	diff_lbl.name = "UpgradeDiffLabel"
	diff_lbl.text = "变化：%s" % str(detail["diff_summary"])
	diff_lbl.custom_minimum_size = Vector2(244.0, 0.0)
	diff_lbl.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	diff_lbl.add_theme_font_size_override("font_size", 11)
	diff_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.44))
	diff_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_v.add_child(diff_lbl)

	var upg_desc := Label.new()
	upg_desc.name = "UpgradeDescLabel"
	upg_desc.text = str(detail["upgraded_desc"])
	upg_desc.custom_minimum_size = Vector2(244.0, 0.0)
	upg_desc.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	upg_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	upg_desc.clip_text = true
	upg_desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	upg_desc.add_theme_font_size_override("font_size", 12)
	upg_desc.add_theme_color_override("font_color", Color(0.80, 0.98, 0.90))
	upg_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_v.add_child(upg_desc)

	_hover_preview_panel.custom_minimum_size = Vector2(486.0, 304.0)
	_hover_preview_panel.size = Vector2(486.0, 304.0)
	_hover_preview_panel.visible = true
	_position_hover_preview(anchor_widget)


func _position_hover_preview(anchor_widget: Control) -> void:
	if _hover_preview_panel == null:
		return
	var vp_size: Vector2 = size
	if vp_size.x < 100.0 or vp_size.y < 100.0:
		vp_size = get_viewport_rect().size
	if vp_size.x < 100.0 or vp_size.y < 100.0:
		vp_size = Vector2(1280.0, 720.0)

	var panel_sz := Vector2(486.0, 304.0)
	_hover_preview_panel.size = panel_sz
	var target_pos := Vector2(vp_size.x - panel_sz.x - 24.0, (vp_size.y - panel_sz.y) * 0.5)

	if anchor_widget != null and is_instance_valid(anchor_widget):
		var a_rect: Rect2 = anchor_widget.get_global_rect()
		var a_center_x: float = a_rect.position.x + a_rect.size.x * 0.5
		var gap: float = 20.0
		var px: float = 0.0
		if a_center_x < vp_size.x * 0.52:
			px = a_rect.position.x + a_rect.size.x + gap
		else:
			px = a_rect.position.x - panel_sz.x - gap
		px = clampf(px, 16.0, maxf(16.0, vp_size.x - panel_sz.x - 16.0))
		var py: float = a_rect.position.y + (a_rect.size.y - panel_sz.y) * 0.5
		py = clampf(py, 16.0, maxf(16.0, vp_size.y - panel_sz.y - 16.0))
		target_pos = Vector2(px, py)

	_hover_preview_panel.position = target_pos


func _hide_card_hover_preview(anchor_widget: Control) -> void:
	if _hover_preview_owner == anchor_widget:
		hide_card_preview()


func _make_icon_rect(tex: Texture2D, sz: Vector2) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = sz
	tr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return tr


# 1. 开局 4 选 1 核心插槽模块（芯片）
func show_starting_relic_select(state: RunState) -> void:
	_run_state = state
	_set_presentation_mode(false)
	_clear_sections()
	visible = true

	_title_label.text = "◆ —— 核心插槽初始化 · 4 选 1 初始芯片 —— ◆"
	_subtitle_label.text = "为旧式护卫机 K-00 装配首枚【核心插槽模块】后进入仿真生态温室气密舱网。未选芯片可在维护终端轮换购入并在战前自由插拔。"

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	_content_box.add_child(row)

	var core_relics: Array[Dictionary] = ContentDB.get_core_relics()
	for relic: Dictionary in core_relics:
		var r_id: String = str(relic.get("id", ""))
		var elem: int = int(relic.get("element", GameEnums.Element.NONE))
		var elem_col: Color = GameEnums.element_color(elem)
		var card := _make_banner(Color(0.09, 0.11, 0.16, 0.95), Color(elem_col.r, elem_col.g, elem_col.b, 0.65))
		card.custom_minimum_size = Vector2(248.0, 360.0)

		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 10)
		card.add_child(v)

		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(0.0, 3.0)
		bar.color = elem_col
		v.add_child(bar)

		var tag_lbl := Label.new()
		tag_lbl.text = "%s · %s" % [GameEnums.element_name(elem), _core_relic_archetype_tip(r_id)]
		tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag_lbl.add_theme_font_size_override("font_size", 12)
		tag_lbl.add_theme_color_override("font_color", elem_col.lightened(0.26))
		v.add_child(tag_lbl)

		var icon_tex: Texture2D = AssetRegistry.get_relic_icon(r_id)
		if icon_tex != null:
			v.add_child(_make_icon_rect(icon_tex, Vector2(96.0, 96.0)))

		var name_lbl := Label.new()
		name_lbl.text = str(relic.get("name", "核心芯片"))
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 20)
		name_lbl.add_theme_color_override("font_color", Color(0.98, 0.96, 0.88))
		v.add_child(name_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = str(relic.get("description", ""))
		desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", 14)
		desc_lbl.add_theme_color_override("font_color", Color(0.84, 0.89, 0.96))
		v.add_child(desc_lbl)

		var captured_id: String = r_id
		var pick_btn := _make_action_button("◆ 装配此核心芯片", elem_col.darkened(0.32))
		pick_btn.custom_minimum_size = Vector2(180.0, 44.0)
		pick_btn.pressed.connect(func() -> void:
			_run_state.choose_starting_relic(captured_id)
			_close()
		)
		v.add_child(pick_btn)

		row.add_child(card)


func _core_relic_archetype_tip(relic_id: String) -> String:
	match relic_id:
		"core_water":
			return "停机控场流"
		"core_fire":
			return "熔毁过热流"
		"core_wood":
			return "病毒核爆流"
		"core_physical":
			return "裂解连击流"
		_:
			return "核心模块"


# 2. 指令缓存集整备（新版 CardWidget 资产 + 明暗区分 + 悬停右上角 ×/+ 快捷角标 + 悬停放大升级预览）
func show_deck_editor(state: RunState) -> void:
	_run_state = state
	_set_presentation_mode(false)
	visible = true
	_render_deck_editor("")


func _render_deck_editor(feedback_msg: String) -> void:
	_clear_sections()
	var active_count: int = _run_state.get_active_deck().size()
	var eff_limit: int = _run_state.get_effective_deck_limit()
	var min_size: int = _run_state.get_min_active_deck_size()
	var is_large: bool = (_run_state.deck_size_mode == RunState.DECK_SIZE_LARGE)
	var deck_bonus: int = 3 if _run_state.has_relic("energy_deck_curse") else 0
	var large_cap: int = RunState.DECK_SIZE_LARGE + deck_bonus
	var small_cap: int = RunState.DECK_SIZE_SMALL + deck_bonus

	_title_label.text = "◆ —— 指令缓存集整备（兼容 %d / 精简 %d · 核心插槽单装备） —— ◆" % [large_cap, small_cap]
	_subtitle_label.text = (
		"当前模式：【%s（上限 %d）】 ｜ 出战指令：%d / %d ｜ 指令库：%d 条（高亮=已编入 · 变暗=备用 · 悬停查看升级效果与右上角 ×/+ 快捷增删）"
	) % [
		"兼容模式" if is_large else "精简模式",
		eff_limit,
		active_count,
		eff_limit,
		_run_state.collection.size(),
	]
	_feedback_label.text = feedback_msg

	# 顶部区块：核心插槽模块单装备切换栏
	var core_section := _make_banner(Color(0.08, 0.10, 0.15, 0.95), Color(0.46, 0.72, 0.90, 0.45))
	_content_box.add_child(core_section)

	var core_vbox := VBoxContainer.new()
	core_vbox.add_theme_constant_override("separation", 6)
	core_section.add_child(core_vbox)

	var core_head := HBoxContainer.new()
	core_vbox.add_child(core_head)

	var core_title := Label.new()
	core_title.text = "◆ 核心插槽模块切换（可多收集，进入战斗仅当前插入主控槽的 1 枚生效）："
	core_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	core_title.add_theme_font_size_override("font_size", 13)
	core_title.add_theme_color_override("font_color", Color(0.62, 0.90, 0.98))
	core_head.add_child(core_title)

	var energy_relic: Dictionary = _run_state.get_equipped_energy_relic()
	var energy_lbl := Label.new()
	if energy_relic.is_empty():
		energy_lbl.text = "违禁超频电源：无 ｜ 每回合能源 %d · 读取 %d" % [_run_state.get_effective_max_energy(), _run_state.get_effective_turn_draw()]
		energy_lbl.add_theme_color_override("font_color", Color(0.62, 0.70, 0.80))
	else:
		energy_lbl.text = "⚡ 超频电源：%s（能源 %d · 读取 %d）" % [
			str(energy_relic.get("name", "")),
			_run_state.get_effective_max_energy(),
			_run_state.get_effective_turn_draw(),
		]
		energy_lbl.add_theme_color_override("font_color", Color(0.98, 0.78, 0.38))
	energy_lbl.add_theme_font_size_override("font_size", 12)
	core_head.add_child(energy_lbl)

	var core_row := HBoxContainer.new()
	core_row.add_theme_constant_override("separation", 10)
	core_vbox.add_child(core_row)

	var owned_cores: Array[Dictionary] = _run_state.get_owned_core_relics()
	if owned_cores.is_empty():
		var no_core := Label.new()
		no_core.text = "尚未拥有核心插槽模块。"
		core_row.add_child(no_core)
	else:
		for relic: Dictionary in owned_cores:
			var rid: String = str(relic.get("id", ""))
			var rname: String = str(relic.get("name", ""))
			var rdesc: String = str(relic.get("description", ""))
			var elem: int = int(relic.get("element", GameEnums.Element.NONE))
			var elem_col: Color = GameEnums.element_color(elem)
			var is_equipped: bool = (rid == _run_state.equipped_core_relic_id)

			var slot_panel := _make_banner(
				Color(0.11, 0.16, 0.22, 0.96) if is_equipped else Color(0.08, 0.10, 0.14, 0.90),
				elem_col if is_equipped else Color(0.36, 0.42, 0.52, 0.45)
			)
			slot_panel.custom_minimum_size = Vector2(252.0, 70.0)
			var sh := HBoxContainer.new()
			sh.add_theme_constant_override("separation", 8)
			slot_panel.add_child(sh)

			var icon_tex: Texture2D = AssetRegistry.get_relic_icon(rid)
			if icon_tex != null:
				sh.add_child(_make_icon_rect(icon_tex, Vector2(44.0, 44.0)))

			var sv := VBoxContainer.new()
			sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sv.add_theme_constant_override("separation", 2)
			sh.add_child(sv)

			var n_lbl := Label.new()
			n_lbl.text = "%s %s" % ["◆[已插入]" if is_equipped else "◇", rname]
			n_lbl.add_theme_font_size_override("font_size", 13)
			n_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72) if is_equipped else Color(0.84, 0.88, 0.94))
			sv.add_child(n_lbl)

			var d_lbl := Label.new()
			d_lbl.text = rdesc
			d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			d_lbl.add_theme_font_size_override("font_size", 10)
			d_lbl.add_theme_color_override("font_color", Color(0.70, 0.76, 0.86))
			sv.add_child(d_lbl)

			if not is_equipped:
				var captured_rid: String = rid
				var captured_name: String = rname
				var sw_btn := _make_action_button("切换装备", Color(0.18, 0.28, 0.40))
				sw_btn.custom_minimum_size = Vector2(74.0, 28.0)
				sw_btn.add_theme_font_size_override("font_size", 11)
				sw_btn.pressed.connect(func() -> void:
					if _run_state.equip_core_relic(captured_rid):
						_render_deck_editor("已切换主控槽核心模块为：【%s】！" % captured_name)
				)
				sh.add_child(sw_btn)

			core_row.add_child(slot_panel)

	# 规格切换栏
	var mode_row := HBoxContainer.new()
	mode_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mode_row.add_theme_constant_override("separation", 18)
	_content_box.add_child(mode_row)

	var large_btn := _make_action_button(
		"◆ 兼容缓存集（%d 条上限）%s" % [large_cap, " · 当前" if is_large else ""],
		Color(0.14, 0.34, 0.50) if is_large else Color(0.14, 0.16, 0.22)
	)
	large_btn.custom_minimum_size = Vector2(284.0, 38.0)
	large_btn.pressed.connect(func() -> void:
		_run_state.set_deck_size_mode(RunState.DECK_SIZE_LARGE)
		_render_deck_editor("已切换为【兼容 %d 条】指令缓存集！" % _run_state.get_effective_deck_limit())
	)
	mode_row.add_child(large_btn)

	var small_btn := _make_action_button(
		"◆ 精简缓存集（%d 条上限）%s" % [small_cap, " · 当前" if not is_large else ""],
		Color(0.46, 0.26, 0.14) if not is_large else Color(0.14, 0.16, 0.22)
	)
	small_btn.custom_minimum_size = Vector2(284.0, 38.0)
	small_btn.pressed.connect(func() -> void:
		_run_state.set_deck_size_mode(RunState.DECK_SIZE_SMALL)
		_render_deck_editor("已切换为【精简 %d 条】指令缓存集，超出部分已退回指令库备用！" % _run_state.get_effective_deck_limit())
	)
	mode_row.add_child(small_btn)

	# 已破解指令库网格（6 列新版 CardWidget 卡牌，明暗直观区分 + 悬停右上角 ×/+ 快捷增删）
	var grid_center := CenterContainer.new()
	grid_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_child(grid_center)

	var grid := GridContainer.new()
	grid.name = "DeckCardsGrid"
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid_center.add_child(grid)

	for idx: int in range(_run_state.collection.size()):
		var card: CardData = _run_state.collection[idx]
		var is_active: bool = _run_state.is_card_active(card.uid)
		var captured_uid: int = card.uid
		var captured_name: String = card.card_name
		var was_active: bool = is_active

		var card_w := CardWidget.new()
		card_w.name = "DeckCard_%d" % idx
		card_w.setup(card, Vector2(156.0, 218.0), true)
		card_w.set_dimmed(not is_active)
		card_w.set_quick_action_mode("REMOVE" if is_active else "ADD")

		var on_toggle: Callable = func(_c: CardData) -> void:
			var ok: bool = _run_state.toggle_card_in_deck(captured_uid)
			if ok:
				var action_str: String = "已将【%s】移回指令库备用" if was_active else "已将【%s】编入出战缓存集"
				_render_deck_editor(action_str % captured_name)
			else:
				if not was_active:
					_render_deck_editor("⚠ 已达当前缓存上限（%d 条），请先点击右上角 × 移出 1 条指令或切换兼容模式！" % _run_state.get_effective_deck_limit())
				else:
					_render_deck_editor("⚠ 出战缓存集至少需保留 1 条指令。")

		card_w.quick_action_clicked.connect(on_toggle)
		card_w.card_clicked.connect(on_toggle)

		var status_text: String = "◆ 已编入出战" if is_active else "◇ 指令库备用"
		card_w.card_hovered.connect(func(hovered_card: CardData, w: Control) -> void:
			_show_card_hover_preview(hovered_card, w, status_text)
		)
		card_w.card_unhovered.connect(func(_unhovered_card: CardData, w: Control) -> void:
			_hide_card_hover_preview(w)
		)

		grid.add_child(card_w)
		_deck_card_widgets.append(card_w)

	var can_confirm: bool = _run_state.can_confirm_deck()
	if not can_confirm:
		_feedback_label.text = "⚠ 当前仅载入 %d 条，请至少载入 %d 条指令后再返回气密舱网！" % [active_count, min_size]
		_feedback_label.add_theme_color_override("font_color", Color(1.0, 0.54, 0.48))
	else:
		_feedback_label.add_theme_color_override("font_color", Color(0.42, 0.92, 0.80))

	var confirm_btn := _make_action_button("◆ 确认整备，返回舱网", Color(0.14, 0.42, 0.34))
	confirm_btn.custom_minimum_size = Vector2(240.0, 42.0)
	confirm_btn.disabled = not can_confirm
	confirm_btn.pressed.connect(_close)
	_footer_box.add_child(confirm_btn)


# 3. 战斗胜利战利品三选一（彻底去框化聚焦展示：深黑半透明全屏遮罩 + 中央 3 张放大新版 CardWidget + 极简无框跳过）
func show_combat_reward(state: RunState, reward_cards: Array[CardData], gold_gained: int, is_elite_weaken: bool) -> void:
	_run_state = state
	_set_presentation_mode(true)
	_clear_sections()
	visible = true

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frameless_layer.add_child(center)

	var root_v := VBoxContainer.new()
	root_v.alignment = BoxContainer.ALIGNMENT_CENTER
	root_v.add_theme_constant_override("separation", 20)
	center.add_child(root_v)

	# 极简无框标题区
	var title_v := VBoxContainer.new()
	title_v.alignment = BoxContainer.ALIGNMENT_CENTER
	title_v.add_theme_constant_override("separation", 6)
	root_v.add_child(title_v)

	var title_lbl := Label.new()
	title_lbl.name = "RewardTitleLabel"
	title_lbl.text = "指令提取 · 3 选 1"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 28)
	title_lbl.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	title_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	title_lbl.add_theme_constant_override("shadow_offset_y", 2)
	title_v.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.name = "RewardSubtitleLabel"
	sub_lbl.text = "回收算力 +%d（当前 %d） · 点击任意指令直接收入指令库 · 悬停预览升级（+）效果" % [gold_gained, state.gold]
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.add_theme_font_size_override("font_size", 13)
	sub_lbl.add_theme_color_override("font_color", Color(0.76, 0.84, 0.94, 0.92))
	title_v.add_child(sub_lbl)

	if is_elite_weaken:
		var weaken_lbl := Label.new()
		weaken_lbl.name = "RewardWeakenLabel"
		weaken_lbl.text = "◆ 区域控制设施已破坏！层主·芙洛拉最大耐久与攻击永久下降，修剪蜂解除【备份重启】（累计 %d 座）" % state.boss_weakened_count
		weaken_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		weaken_lbl.add_theme_font_size_override("font_size", 13)
		weaken_lbl.add_theme_color_override("font_color", Color(0.96, 0.82, 0.98))
		title_v.add_child(weaken_lbl)

	# 中央 3 张放大清晰的新版 CardWidget（无任何外围框板）
	var cards_row := HBoxContainer.new()
	cards_row.name = "RewardCardsRow"
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_row.add_theme_constant_override("separation", 40)
	root_v.add_child(cards_row)

	var reward_card_size := Vector2(216.0, 302.0)
	for idx: int in range(reward_cards.size()):
		var c_ref: CardData = reward_cards[idx]

		# 透明定位槽，用于悬停平滑上浮而不抖动 HBoxContainer 布局
		var slot := Control.new()
		slot.custom_minimum_size = Vector2(reward_card_size.x, reward_card_size.y + 24.0)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cards_row.add_child(slot)

		var cw := CardWidget.new()
		cw.name = "RewardCard_%d" % idx
		cw.setup(c_ref, reward_card_size, true)
		cw.set_dimmed(false)
		cw.set_quick_action_mode("NONE")
		cw.position = Vector2(0.0, 16.0)
		slot.add_child(cw)

		cw.card_clicked.connect(func(_clicked: CardData) -> void:
			_run_state.add_card(c_ref.duplicate_card())
			_close()
		)
		cw.card_hovered.connect(func(hovered_card: CardData, w: Control) -> void:
			var tw := create_tween()
			tw.tween_property(w, "position:y", 0.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_show_card_hover_preview(hovered_card, w, "点击收入指令库")
		)
		cw.card_unhovered.connect(func(_unhovered_card: CardData, w: Control) -> void:
			var tw := create_tween()
			tw.tween_property(w, "position:y", 16.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_hide_card_hover_preview(w)
		)

		_reward_card_widgets.append(cw)

	# 底部极简无框「跳过奖励」文字按钮
	var skip_btn := Button.new()
	skip_btn.name = "RewardSkipButton"
	skip_btn.text = "跳过奖励"
	skip_btn.flat = true
	skip_btn.custom_minimum_size = Vector2(140.0, 36.0)
	skip_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	skip_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	skip_btn.add_theme_font_size_override("font_size", 15)
	skip_btn.add_theme_color_override("font_color", Color(0.72, 0.78, 0.88, 0.86))
	skip_btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0, 1.0))
	skip_btn.add_theme_color_override("font_pressed_color", Color(0.62, 0.88, 0.98, 1.0))
	var empty_sb := StyleBoxEmpty.new()
	for st: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		skip_btn.add_theme_stylebox_override(st, empty_sb)
	skip_btn.pressed.connect(_close)
	root_v.add_child(skip_btn)


# 4. 休整舱（统一使用新版 CardWidget 展示可重构指令 + 悬停查看升级对比）
func show_rest(state: RunState) -> void:
	_run_state = state
	_set_presentation_mode(false)
	_clear_sections()
	visible = true

	_title_label.text = "◆ —— 生态休整舱 · 机骸维护 —— ◆"
	_subtitle_label.text = "当前耐久 %d / %d。可为护卫机 K-00 执行应急自修，或超频重构指令库中的 1 条未升级指令（悬停预览升级+效果）。" % [state.player_hp, state.player_max_hp]

	var top_actions := HBoxContainer.new()
	top_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	top_actions.add_theme_constant_override("separation", 20)
	_content_box.add_child(top_actions)

	var heal_target: int = mini(state.player_max_hp, state.player_hp + REST_HEAL_AMOUNT)
	var heal_btn := _make_action_button("◆ 舱体修复 +%d 耐久（%d → %d）" % [REST_HEAL_AMOUNT, state.player_hp, heal_target], Color(0.12, 0.36, 0.26))
	heal_btn.custom_minimum_size = Vector2(320.0, 48.0)
	heal_btn.pressed.connect(func() -> void:
		_run_state.heal(REST_HEAL_AMOUNT)
		_close()
	)
	top_actions.add_child(heal_btn)

	var upgradable_cards: Array[CardData] = []
	for c: CardData in state.collection:
		if not c.upgraded:
			upgradable_cards.append(c)

	var rand_upg_btn := _make_action_button("◆ 随机重构 1 条未升级指令", Color(0.36, 0.26, 0.12))
	rand_upg_btn.custom_minimum_size = Vector2(280.0, 48.0)
	rand_upg_btn.disabled = upgradable_cards.is_empty()
	rand_upg_btn.pressed.connect(func() -> void:
		if not upgradable_cards.is_empty():
			var picked_card: CardData = upgradable_cards[randi() % upgradable_cards.size()]
			picked_card.upgrade()
		_close()
	)
	top_actions.add_child(rand_upg_btn)

	var list_title := Label.new()
	list_title.text = "或自选以下 1 条未升级指令进行重构升级（点击卡牌即升级并返回舱网）："
	list_title.add_theme_font_size_override("font_size", 13)
	list_title.add_theme_color_override("font_color", Color(0.76, 0.82, 0.92))
	_content_box.add_child(list_title)

	var grid_center := CenterContainer.new()
	grid_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_child(grid_center)

	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid_center.add_child(grid)

	if upgradable_cards.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "当前指令库已全部完成重构升级！"
		empty_lbl.add_theme_font_size_override("font_size", 15)
		grid.add_child(empty_lbl)
	else:
		for c: CardData in upgradable_cards:
			var captured_card: CardData = c
			var is_active: bool = state.is_card_active(c.uid)
			var cw := CardWidget.new()
			cw.setup(captured_card, Vector2(156.0, 218.0), true)
			cw.set_dimmed(not is_active)
			cw.set_quick_action_mode("NONE")
			cw.card_clicked.connect(func(_clicked: CardData) -> void:
				captured_card.upgrade()
				_close()
			)
			var status_txt: String = "◆ 已编入出战 · 点击重构+" if is_active else "◇ 指令库备用 · 点击重构+"
			cw.card_hovered.connect(func(hovered_card: CardData, w: Control) -> void:
				_show_card_hover_preview(hovered_card, w, status_txt)
			)
			cw.card_unhovered.connect(func(_unhovered_card: CardData, w: Control) -> void:
				_hide_card_hover_preview(w)
			)
			grid.add_child(cw)

	var leave_btn := _make_action_button("离开休整舱", Color(0.18, 0.21, 0.28))
	leave_btn.pressed.connect(_close)
	_footer_box.add_child(leave_btn)


# 5. 维护终端（商店）：8 指令展位（新版 CardWidget 资产）+ 2 常驻/超频电源 + 最多 2 核心芯片（单店限购 1）+ 无限递增重扫扇区（25→40→55...）
func show_shop(state: RunState) -> void:
	_run_state = state
	_set_presentation_mode(false)
	_shop_refresh_cost = SHOP_REFRESH_BASE_COST
	_shop_core_relics = state.get_shop_core_relic_offers(2)
	_shop_core_relic_bought_id = ""
	_roll_shop_refreshable_stock()
	visible = true
	_render_shop_content("")


func _roll_shop_refreshable_stock() -> void:
	_shop_cards = ContentDB.get_random_reward_cards(8, "SHOP", _run_state.get_owned_unique_card_ids())
	_shop_bought_flags = []
	for _i: int in range(_shop_cards.size()):
		_shop_bought_flags.append(false)

	_shop_regular_relics = ContentDB.get_shop_regular_relic_offers(_run_state.get_owned_relic_ids(), 2)
	_shop_regular_bought_flags = []
	for _j: int in range(_shop_regular_relics.size()):
		_shop_regular_bought_flags.append(false)


func refresh_shop() -> bool:
	if _run_state == null or _run_state.gold < _shop_refresh_cost:
		return false
	var spent: int = _shop_refresh_cost
	_run_state.gold -= spent
	_shop_refresh_cost += SHOP_REFRESH_COST_STEP
	_roll_shop_refreshable_stock()
	_render_shop_content("已消耗 %d 算力重扫扇区（刷新 8 条指令 + 2 枚常驻/超频模块）！下次重扫需 %d 算力。" % [spent, _shop_refresh_cost])
	return true


func _render_shop_content(feedback_msg: String) -> void:
	_clear_sections()
	_title_label.text = "◆ —— 维护终端 · 扇区指令与硬件补给 —— ◆"
	_subtitle_label.text = "当前算力：%d ｜ 终端无删牌，可随时回舱网【指令缓存集】自由编辑兼容 20 / 精简 15 牌库与插拔核心芯片！" % _run_state.gold
	_feedback_label.text = feedback_msg

	# 顶部重扫工具栏
	var refresh_bar := HBoxContainer.new()
	refresh_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	refresh_bar.add_theme_constant_override("separation", 18)
	_content_box.add_child(refresh_bar)

	var gold_pill := Label.new()
	gold_pill.text = "◆ 可用算力：%d" % _run_state.gold
	gold_pill.add_theme_font_size_override("font_size", 15)
	gold_pill.add_theme_color_override("font_color", Color(0.98, 0.84, 0.42))
	refresh_bar.add_child(gold_pill)

	var refresh_btn := _make_action_button(
		"↻ 重扫扇区（%d 算力 · 下次 +%d）" % [_shop_refresh_cost, SHOP_REFRESH_COST_STEP],
		Color(0.14, 0.34, 0.52)
	)
	refresh_btn.name = "ShopRefreshButton"
	refresh_btn.custom_minimum_size = Vector2(300.0, 38.0)
	refresh_btn.add_theme_font_size_override("font_size", 13)
	refresh_btn.disabled = _run_state.gold < _shop_refresh_cost
	refresh_btn.pressed.connect(func() -> void: refresh_shop())
	refresh_bar.add_child(refresh_btn)

	# 双模块专柜（左：核心插槽芯片单店限购 1；右：常驻/违禁超频电源 2 枚）
	var relics_hbox := HBoxContainer.new()
	relics_hbox.add_theme_constant_override("separation", 12)
	_content_box.add_child(relics_hbox)

	# 左专柜：核心插槽模块
	var core_box := _make_banner(Color(0.08, 0.10, 0.16, 0.94), Color(0.42, 0.72, 0.92, 0.48))
	core_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	relics_hbox.add_child(core_box)

	var core_v := VBoxContainer.new()
	core_v.add_theme_constant_override("separation", 6)
	core_box.add_child(core_v)

	var core_hdr := Label.new()
	core_hdr.text = "◆ 核心插槽模块（单次接入限购 1 枚 · %d 算力）" % SHOP_CORE_RELIC_PRICE
	core_hdr.add_theme_font_size_override("font_size", 13)
	core_hdr.add_theme_color_override("font_color", Color(0.58, 0.90, 0.98))
	core_v.add_child(core_hdr)

	if _shop_core_relics.is_empty():
		var done_lbl := Label.new()
		done_lbl.text = "◆ 已集齐全部 4 枚核心插槽模块！"
		done_lbl.add_theme_font_size_override("font_size", 13)
		done_lbl.add_theme_color_override("font_color", Color(0.46, 0.94, 0.74))
		core_v.add_child(done_lbl)
	else:
		var core_row := HBoxContainer.new()
		core_row.add_theme_constant_override("separation", 8)
		core_v.add_child(core_row)
		var any_core_bought: bool = not _shop_core_relic_bought_id.is_empty()
		for relic: Dictionary in _shop_core_relics:
			var r_id: String = str(relic.get("id", ""))
			var r_name: String = str(relic.get("name", "核心芯片"))
			var elem: int = int(relic.get("element", GameEnums.Element.NONE))
			var elem_col: Color = GameEnums.element_color(elem)
			var is_this_bought: bool = (r_id == _shop_core_relic_bought_id)
			var locked_by_limit: bool = any_core_bought and not is_this_bought
			var can_buy: bool = (not any_core_bought) and (_run_state.gold >= SHOP_CORE_RELIC_PRICE)

			var rp := _make_banner(
				Color(0.10, 0.13, 0.19, 0.95) if not locked_by_limit else Color(0.07, 0.08, 0.11, 0.85),
				Color(elem_col.r, elem_col.g, elem_col.b, 0.75) if not locked_by_limit else Color(0.28, 0.30, 0.36, 0.40)
			)
			rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rp.custom_minimum_size = Vector2(236.0, 128.0)

			var rv := VBoxContainer.new()
			rv.add_theme_constant_override("separation", 4)
			rp.add_child(rv)

			var head_row := HBoxContainer.new()
			head_row.add_theme_constant_override("separation", 6)
			rv.add_child(head_row)

			var r_tex: Texture2D = AssetRegistry.get_relic_icon(r_id)
			if r_tex != null:
				head_row.add_child(_make_icon_rect(r_tex, Vector2(34.0, 34.0)))

			var r_head := Label.new()
			r_head.text = r_name
			r_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			r_head.add_theme_font_size_override("font_size", 14)
			r_head.add_theme_color_override("font_color", Color(0.98, 0.90, 0.56) if not locked_by_limit else Color(0.52, 0.56, 0.62))
			head_row.add_child(r_head)

			var r_desc := Label.new()
			r_desc.text = str(relic.get("description", ""))
			r_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
			r_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			r_desc.add_theme_font_size_override("font_size", 11)
			r_desc.add_theme_color_override("font_color", Color(0.84, 0.88, 0.95) if not locked_by_limit else Color(0.50, 0.54, 0.60))
			rv.add_child(r_desc)

			var btn_txt: String = "购入（%d 算力）" % SHOP_CORE_RELIC_PRICE
			if is_this_bought:
				btn_txt = "◆ 已购入"
			elif locked_by_limit:
				btn_txt = "本店限购 1 枚"
			elif _run_state.gold < SHOP_CORE_RELIC_PRICE:
				btn_txt = "算力不足 (%d)" % SHOP_CORE_RELIC_PRICE

			var captured_relic: Dictionary = relic.duplicate(true)
			var buy_r_btn := _make_action_button(btn_txt, elem_col.darkened(0.32))
			buy_r_btn.custom_minimum_size = Vector2(0.0, 28.0)
			buy_r_btn.add_theme_font_size_override("font_size", 11)
			buy_r_btn.disabled = not can_buy
			buy_r_btn.pressed.connect(func() -> void:
				if not _shop_core_relic_bought_id.is_empty() or _run_state.gold < SHOP_CORE_RELIC_PRICE:
					return
				_run_state.gold -= SHOP_CORE_RELIC_PRICE
				_run_state.add_relic(captured_relic)
				_shop_core_relic_bought_id = str(captured_relic.get("id", ""))
				_render_shop_content("已购入核心模块【%s】！回舱网【指令缓存集】可切换插入；本终端核心限购 1 枚已锁定。" % str(captured_relic.get("name", "")))
			)
			rv.add_child(buy_r_btn)
			core_row.add_child(rp)

	# 右专柜：常驻模块 / 违禁超频电源（2 枚，随重扫刷新）
	var reg_box := _make_banner(Color(0.09, 0.09, 0.14, 0.94), Color(0.84, 0.62, 0.36, 0.48))
	reg_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	relics_hbox.add_child(reg_box)

	var reg_v := VBoxContainer.new()
	reg_v.add_theme_constant_override("separation", 6)
	reg_box.add_child(reg_v)

	var reg_hdr := Label.new()
	reg_hdr.text = "◆ 常驻模块 / 违禁超频电源（随重扫刷新 · 常驻 %d / 超频 %d 算力）" % [SHOP_REGULAR_RELIC_PRICE, SHOP_ENERGY_RELIC_PRICE]
	reg_hdr.add_theme_font_size_override("font_size", 13)
	reg_hdr.add_theme_color_override("font_color", Color(0.98, 0.84, 0.48))
	reg_v.add_child(reg_hdr)

	if _shop_regular_relics.is_empty():
		var empty_reg := Label.new()
		empty_reg.text = "已收集全部常驻模块与违禁超频电源！"
		empty_reg.add_theme_font_size_override("font_size", 13)
		reg_v.add_child(empty_reg)
	else:
		var reg_row := HBoxContainer.new()
		reg_row.add_theme_constant_override("separation", 8)
		reg_v.add_child(reg_row)

		for i: int in range(_shop_regular_relics.size()):
			var relic: Dictionary = _shop_regular_relics[i]
			var r_id: String = str(relic.get("id", ""))
			var is_energy: bool = bool(relic.get("is_energy_relic", false))
			var price: int = SHOP_ENERGY_RELIC_PRICE if is_energy else SHOP_REGULAR_RELIC_PRICE
			var bought: bool = _shop_regular_bought_flags[i]
			var can_buy: bool = (not bought) and (_run_state.gold >= price)

			var rp := _make_banner(
				Color(0.16, 0.10, 0.16, 0.95) if is_energy else Color(0.10, 0.12, 0.17, 0.95),
				Color(0.96, 0.50, 0.30, 0.82) if is_energy else Color(0.50, 0.66, 0.82, 0.50)
			)
			rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rp.custom_minimum_size = Vector2(236.0, 128.0)

			var rv := VBoxContainer.new()
			rv.add_theme_constant_override("separation", 3)
			rp.add_child(rv)

			var head_row := HBoxContainer.new()
			head_row.add_theme_constant_override("separation", 6)
			rv.add_child(head_row)

			var r_tex: Texture2D = AssetRegistry.get_relic_icon(r_id)
			if r_tex != null:
				head_row.add_child(_make_icon_rect(r_tex, Vector2(34.0, 34.0)))

			var r_head := Label.new()
			r_head.text = ("%s %s" % ["⚡[超频]" if is_energy else "◆", str(relic.get("name", "模块"))])
			r_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			r_head.add_theme_font_size_override("font_size", 13)
			r_head.add_theme_color_override("font_color", Color(1.0, 0.78, 0.38) if is_energy else Color(0.90, 0.94, 0.98))
			head_row.add_child(r_head)

			if is_energy:
				var warn_lbl := Label.new()
				warn_lbl.text = "⚠ 互斥单槽：装新超频电源将丢弃旧电源"
				warn_lbl.add_theme_font_size_override("font_size", 10)
				warn_lbl.add_theme_color_override("font_color", Color(1.0, 0.54, 0.46))
				rv.add_child(warn_lbl)

			var r_desc := Label.new()
			r_desc.text = str(relic.get("description", ""))
			r_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
			r_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			r_desc.add_theme_font_size_override("font_size", 11)
			r_desc.add_theme_color_override("font_color", Color(0.84, 0.88, 0.95))
			rv.add_child(r_desc)

			var btn_txt: String = "◆ 已购入" if bought else (("购入（%d 算力）" % price) if can_buy else ("算力不足 (%d)" % price))
			var captured_idx: int = i
			var captured_price: int = price
			var captured_relic: Dictionary = relic.duplicate(true)
			var buy_btn := _make_action_button(btn_txt, Color(0.50, 0.24, 0.14) if is_energy else Color(0.18, 0.34, 0.46))
			buy_btn.custom_minimum_size = Vector2(0.0, 28.0)
			buy_btn.add_theme_font_size_override("font_size", 11)
			buy_btn.disabled = not can_buy
			buy_btn.pressed.connect(func() -> void:
				if _shop_regular_bought_flags[captured_idx] or _run_state.gold < captured_price:
					return
				_run_state.gold -= captured_price
				_shop_regular_bought_flags[captured_idx] = true
				_run_state.add_relic(captured_relic)
				var extra_note: String = "（旧超频电源已自动卸载并撤销副作用）" if bool(captured_relic.get("is_energy_relic", false)) else ""
				_render_shop_content("已购入模块【%s】%s！" % [str(captured_relic.get("name", "")), extra_note])
			)
			rv.add_child(buy_btn)
			reg_row.add_child(rp)

	# 8 条精选指令展位（4 × 2 网格，全部使用新版 CardWidget 资产）
	var buy_lbl := Label.new()
	buy_lbl.text = "◆ 精选协议指令（共 %d 条 · 每条 %d 算力 · 悬停预览升级+效果 · 已自动过滤已拥有【独有协议】）：" % [_shop_cards.size(), SHOP_BUY_PRICE]
	buy_lbl.add_theme_font_size_override("font_size", 13)
	buy_lbl.add_theme_color_override("font_color", Color(0.98, 0.86, 0.44))
	_content_box.add_child(buy_lbl)

	var cards_center := CenterContainer.new()
	cards_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_child(cards_center)

	var cards_grid := GridContainer.new()
	cards_grid.columns = 4
	cards_grid.add_theme_constant_override("h_separation", 22)
	cards_grid.add_theme_constant_override("v_separation", 14)
	cards_center.add_child(cards_grid)

	for i: int in range(_shop_cards.size()):
		var card: CardData = _shop_cards[i]
		var bought: bool = _shop_bought_flags[i]
		var can_buy: bool = (not bought) and (_run_state.gold >= SHOP_BUY_PRICE)
		var captured_i: int = i
		var elem_col: Color = GameEnums.element_color(card.element)

		var slot_v := VBoxContainer.new()
		slot_v.alignment = BoxContainer.ALIGNMENT_CENTER
		slot_v.add_theme_constant_override("separation", 6)
		cards_grid.add_child(slot_v)

		var on_buy: Callable = func() -> void:
			if _shop_bought_flags[captured_i] or _run_state.gold < SHOP_BUY_PRICE:
				return
			_run_state.gold -= SHOP_BUY_PRICE
			_shop_bought_flags[captured_i] = true
			_run_state.add_card(_shop_cards[captured_i].duplicate_card())
			_render_shop_content("已购入指令【%s】并写入指令库（出战 %d/%d）！" % [
				_shop_cards[captured_i].card_name,
				_run_state.get_active_deck().size(),
				_run_state.get_effective_deck_limit(),
			])

		var cw := CardWidget.new()
		cw.setup(card, Vector2(160.0, 224.0), true)
		cw.set_dimmed(bought or not can_buy)
		cw.set_quick_action_mode("NONE")
		cw.card_clicked.connect(func(_c: CardData) -> void:
			if can_buy:
				on_buy.call()
		)
		var shop_badge: String = "已售罄" if bought else ("价格 %d 算力" % SHOP_BUY_PRICE)
		cw.card_hovered.connect(func(hovered_card: CardData, w: Control) -> void:
			_show_card_hover_preview(hovered_card, w, shop_badge)
		)
		cw.card_unhovered.connect(func(_unhovered_card: CardData, w: Control) -> void:
			_hide_card_hover_preview(w)
		)
		slot_v.add_child(cw)

		var btn_text: String = "已售罄" if bought else ("购入（%d 算力）" % SHOP_BUY_PRICE)
		var buy_card_btn := _make_action_button(btn_text, elem_col.darkened(0.32))
		buy_card_btn.custom_minimum_size = Vector2(160.0, 30.0)
		buy_card_btn.add_theme_font_size_override("font_size", 12)
		buy_card_btn.disabled = not can_buy
		buy_card_btn.pressed.connect(on_buy)
		slot_v.add_child(buy_card_btn)

	var leave_btn := _make_action_button("断开维护终端，返回舱网", Color(0.18, 0.24, 0.34))
	leave_btn.pressed.connect(_close)
	_footer_box.add_child(leave_btn)


# 6. 补给箱：预览模块 + 【拿取此模块】与【跳过 / 不拿】双按钮
func show_treasure(state: RunState) -> void:
	_run_state = state
	_set_presentation_mode(false)
	_clear_sections()
	visible = true

	_title_label.text = "◆ —— 发现密封补给箱 —— ◆"
	_pending_treasure_relic = ContentDB.get_random_relic(state.get_owned_relic_ids())

	if _pending_treasure_relic.is_empty():
		var bonus_gold: int = 60
		state.gold += bonus_gold
		_subtitle_label.text = "你已收集全部常驻与超频模块！箱内剩余电池转化为 +%d 算力（当前算力：%d）。" % [bonus_gold, state.gold]
		var ok_btn := _make_action_button("回收算力，返回舱网", Color(0.16, 0.38, 0.52))
		ok_btn.pressed.connect(_close)
		_footer_box.add_child(ok_btn)
		return

	var r_id: String = str(_pending_treasure_relic.get("id", ""))
	var is_energy: bool = bool(_pending_treasure_relic.get("is_energy_relic", false))
	_subtitle_label.text = "补给箱内检出以下硬件模块，可自由选择【拿取】或【跳过 / 不拿】！"

	var banner := _make_banner(
		Color(0.18, 0.10, 0.18, 0.96) if is_energy else Color(0.09, 0.14, 0.22, 0.96),
		Color(0.98, 0.54, 0.30, 0.85) if is_energy else Color(0.46, 0.84, 0.96, 0.72)
	)
	banner.custom_minimum_size = Vector2(650.0, 276.0)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 10)
	banner.add_child(v)

	var kind_lbl := Label.new()
	kind_lbl.text = "⚡ 违禁超频电源（互斥单槽 · 含负面代价）" if is_energy else "◆ 常驻辅助模块"
	kind_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kind_lbl.add_theme_font_size_override("font_size", 13)
	kind_lbl.add_theme_color_override("font_color", Color(1.0, 0.64, 0.38) if is_energy else Color(0.55, 0.90, 0.98))
	v.add_child(kind_lbl)

	var icon_tex: Texture2D = AssetRegistry.get_relic_icon(r_id)
	if icon_tex != null:
		v.add_child(_make_icon_rect(icon_tex, Vector2(88.0, 88.0)))

	var name_lbl := Label.new()
	name_lbl.text = str(_pending_treasure_relic.get("name", "未知模块"))
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 22)
	name_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.44))
	v.add_child(name_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = str(_pending_treasure_relic.get("description", ""))
	desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override("font_size", 15)
	desc_lbl.add_theme_color_override("font_color", Color(0.90, 0.95, 1.0))
	v.add_child(desc_lbl)

	if is_energy:
		var old_energy: Dictionary = state.get_equipped_energy_relic()
		var warn_txt: String = "⚠ 提示：违禁超频电源附带负面代价！如不想承受代价可点击下方【跳过 / 不拿】。"
		if not old_energy.is_empty():
			warn_txt = "⚠ 互斥警告：你当前装备着【%s】，拿取此电源将自动卸载旧电源并撤销其副作用！" % str(old_energy.get("name", ""))
		var warn_lbl := Label.new()
		warn_lbl.text = warn_txt
		warn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		warn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		warn_lbl.add_theme_font_size_override("font_size", 12)
		warn_lbl.add_theme_color_override("font_color", Color(1.0, 0.56, 0.48))
		v.add_child(warn_lbl)

	var center_box := CenterContainer.new()
	center_box.add_child(banner)
	_content_box.add_child(center_box)

	var take_btn := _make_action_button("◆ 拿取此模块", Color(0.14, 0.44, 0.34))
	take_btn.name = "TreasureTakeButton"
	take_btn.custom_minimum_size = Vector2(220.0, 44.0)
	take_btn.pressed.connect(func() -> void:
		if not _pending_treasure_relic.is_empty():
			_run_state.add_relic(_pending_treasure_relic)
			_pending_treasure_relic = {}
		_close()
	)
	_footer_box.add_child(take_btn)

	var skip_btn := _make_action_button("跳过 / 不拿", Color(0.24, 0.22, 0.30))
	skip_btn.name = "TreasureSkipButton"
	skip_btn.custom_minimum_size = Vector2(200.0, 44.0)
	skip_btn.pressed.connect(func() -> void:
		_pending_treasure_relic = {}
		_close()
	)
	_footer_box.add_child(skip_btn)


# 7. 胜负结算界面
func show_run_result(victory: bool, state: RunState, visited_count: int) -> void:
	_run_state = state
	_set_presentation_mode(false)
	_clear_sections()
	visible = true

	if victory:
		_title_label.text = "◆ —— 扇区接管完成 · 层主芙洛拉已停机 —— ◆"
		_title_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.38))
		_subtitle_label.text = "第 37 号与旧式护卫机 K-00 突破了仿真生态温室！通往下一层无菌医疗舱的隔离门已解锁。"
	else:
		_title_label.text = "◆ —— 连接中断 · 护卫机 K-00 停机 —— ◆"
		_title_label.add_theme_color_override("font_color", Color(1.0, 0.46, 0.50))
		_subtitle_label.text = "可尝试在维护终端重扫补齐独有引擎协议、精简 15 条指令集，或先破坏区域控制设施削弱芙洛拉！"

	var summary := _make_banner(Color(0.09, 0.11, 0.16, 0.95), Color(0.46, 0.58, 0.74, 0.48))
	var s_lbl := Label.new()
	s_lbl.text = (
		"本轮航程日志：\n"
		+ "• 气密舱网探索数：%d 舱\n"
		+ "• 破坏区域控制设施：%d 座\n"
		+ "• 剩余机骸耐久：%d / %d\n"
		+ "• 出战缓存集 / 指令库：%d 条（上限 %d） / %d 条已破解\n"
		+ "• 持有模块与芯片：%d 枚\n"
		+ "• 剩余算力：%d"
	) % [
		visited_count,
		state.boss_weakened_count,
		state.player_hp,
		state.player_max_hp,
		state.get_active_deck().size(),
		state.get_effective_deck_limit(),
		state.collection.size(),
		state.relics.size(),
		state.gold,
	]
	s_lbl.add_theme_font_size_override("font_size", 16)
	s_lbl.add_theme_color_override("font_color", Color(0.90, 0.94, 0.98))
	summary.add_child(s_lbl)
	_content_box.add_child(summary)

	var restart_btn := _make_action_button("◆ 重新开始新航程", Color(0.14, 0.44, 0.34))
	restart_btn.custom_minimum_size = Vector2(260.0, 48.0)
	restart_btn.add_theme_font_size_override("font_size", 16)
	restart_btn.pressed.connect(func() -> void:
		hide_card_preview()
		visible = false
		restart_requested.emit()
	)
	_footer_box.add_child(restart_btn)


func _close() -> void:
	hide_card_preview()
	visible = false
	overlay_closed.emit()


func _make_banner(bg_col: Color, border_col: Color) -> PanelContainer:
	var p := PanelContainer.new()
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
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	p.add_theme_stylebox_override("panel", sb)
	return p


func _make_action_button(text: String, bg_col: Color) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(180.0, 40.0)
	btn.add_theme_font_size_override("font_size", 13)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state_name: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := StyleBoxFlat.new()
		if state_name == "hover":
			sb.bg_color = bg_col.lightened(0.14)
		elif state_name == "pressed":
			sb.bg_color = bg_col.darkened(0.12)
		elif state_name == "disabled":
			sb.bg_color = Color(0.10, 0.12, 0.16, 0.78)
		else:
			sb.bg_color = bg_col
		sb.border_color = bg_col.lightened(0.38) if state_name != "disabled" else Color(0.28, 0.32, 0.40, 0.45)
		sb.border_width_left = 1
		sb.border_width_right = 1
		sb.border_width_top = 1
		sb.border_width_bottom = 1
		sb.corner_radius_top_left = 4
		sb.corner_radius_top_right = 4
		sb.corner_radius_bottom_left = 4
		sb.corner_radius_bottom_right = 4
		btn.add_theme_stylebox_override(state_name, sb)
	btn.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.50, 0.54, 0.62))
	return btn
