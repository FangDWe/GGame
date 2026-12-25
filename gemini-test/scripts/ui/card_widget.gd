class_name CardWidget
extends Control

signal card_clicked(card: CardData)
signal quick_action_clicked(card: CardData)
signal card_hovered(card: CardData, widget: Control)
signal card_unhovered(card: CardData, widget: Control)

const DEFAULT_CARD_SIZE := Vector2(160.0, 224.0)
const DIMMED_MODULATE := Color(0.50, 0.52, 0.58, 0.86)
const ACTIVE_MODULATE := Color(1.0, 1.0, 1.0, 1.0)

var card_data: CardData = null
var card_size: Vector2 = DEFAULT_CARD_SIZE

var _dimmed: bool = false
var _quick_action_mode: String = "NONE" # "NONE" | "REMOVE" | "ADD"
var _interactive: bool = true
var _is_hovered: bool = false
var _surface_hovered: bool = false
var _action_hovered: bool = false
var _built: bool = false

var _active_glow: Panel = null
var _hit_button: Button = null
var _quick_action_btn: Button = null
var _hover_tween: Tween = null


func _ready() -> void:
	if not _built:
		_rebuild()


func setup(card: CardData, p_size: Vector2 = DEFAULT_CARD_SIZE, p_interactive: bool = true) -> void:
	card_data = card
	card_size = p_size
	_interactive = p_interactive
	custom_minimum_size = card_size
	size = card_size
	pivot_offset = card_size * 0.5
	_rebuild()


func set_card_size(p_size: Vector2) -> void:
	card_size = p_size
	custom_minimum_size = card_size
	size = card_size
	pivot_offset = card_size * 0.5
	if _built:
		_rebuild()


func set_dimmed(dimmed: bool) -> void:
	_dimmed = dimmed
	_apply_visual_state()


func is_dimmed() -> bool:
	return _dimmed


func set_quick_action_mode(mode: String) -> void:
	var normalized: String = mode.to_upper()
	if normalized != "REMOVE" and normalized != "ADD":
		normalized = "NONE"
	_quick_action_mode = normalized
	_update_quick_action_button()


func get_quick_action_mode() -> String:
	return _quick_action_mode


func get_quick_action_button() -> Button:
	return _quick_action_btn


func is_card_hovered() -> bool:
	return _is_hovered


func set_hovered(hovered: bool) -> void:
	if not _interactive:
		return
	_surface_hovered = hovered
	if not hovered:
		_action_hovered = false
	_refresh_hover_state()


func _rebuild() -> void:
	_built = true
	for child: Node in get_children():
		child.queue_free()

	_active_glow = null
	_hit_button = null
	_quick_action_btn = null
	_is_hovered = false
	_surface_hovered = false
	_action_hovered = false

	custom_minimum_size = card_size
	size = card_size
	pivot_offset = card_size * 0.5
	clip_contents = false
	mouse_filter = Control.MOUSE_FILTER_PASS if _interactive else Control.MOUSE_FILTER_IGNORE

	if card_data == null:
		return

	var w: float = card_size.x
	var h: float = card_size.y
	var elem_col: Color = GameEnums.element_color(card_data.element)

	# 1. 柔和微亮外描边（已编入高亮 / 悬停时显现）
	_active_glow = Panel.new()
	_active_glow.name = "ActiveGlow"
	_active_glow.position = Vector2(-2.0, -2.0)
	_active_glow.size = Vector2(w + 4.0, h + 4.0)
	_active_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var glow_sb := StyleBoxFlat.new()
	glow_sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	glow_sb.border_color = Color(elem_col.r, elem_col.g, elem_col.b, 0.58) if not (card_data.is_unique or card_data.is_engine_card) else Color(0.98, 0.86, 0.44, 0.72)
	glow_sb.border_width_left = 2
	glow_sb.border_width_right = 2
	glow_sb.border_width_top = 2
	glow_sb.border_width_bottom = 2
	glow_sb.corner_radius_top_left = 8
	glow_sb.corner_radius_top_right = 8
	glow_sb.corner_radius_bottom_left = 8
	glow_sb.corner_radius_bottom_right = 8
	_active_glow.add_theme_stylebox_override("panel", glow_sb)
	add_child(_active_glow)

	# 2. 卡面交互底容器（严格 clip_contents = true，绝不溢出卡框）
	_hit_button = Button.new()
	_hit_button.name = "CardSurfaceButton"
	_hit_button.flat = true
	_hit_button.position = Vector2.ZERO
	_hit_button.size = card_size
	_hit_button.custom_minimum_size = card_size
	_hit_button.clip_contents = true
	_hit_button.disabled = not _interactive
	_hit_button.mouse_filter = Control.MOUSE_FILTER_STOP if _interactive else Control.MOUSE_FILTER_IGNORE
	_hit_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _interactive else Control.CURSOR_ARROW

	var empty_sb := StyleBoxEmpty.new()
	for st: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		_hit_button.add_theme_stylebox_override(st, empty_sb)
	add_child(_hit_button)

	# 2.1 上半画区属性底色（衬托 card_frame.png 透明窗）
	var art_bg := ColorRect.new()
	art_bg.name = "ArtBackground"
	art_bg.position = Vector2(w * 0.120, h * 0.095)
	art_bg.size = Vector2(w * 0.760, h * 0.402)
	art_bg.color = Color(
		elem_col.r * 0.26 + 0.06,
		elem_col.g * 0.26 + 0.07,
		elem_col.b * 0.26 + 0.11,
		0.95
	)
	art_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_button.add_child(art_bg)

	# 画区内顶部微光条，增强属性辨识度
	var art_accent := ColorRect.new()
	art_accent.position = Vector2(w * 0.120, h * 0.095)
	art_accent.size = Vector2(w * 0.760, maxf(2.0, h * 0.014))
	art_accent.color = Color(elem_col.r, elem_col.g, elem_col.b, 0.85)
	art_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_button.add_child(art_accent)

	# 2.2 真实卡牌画框（card_frame.png：必须先设 EXPAND_IGNORE_SIZE 再赋值 texture，防止按原图 1:1 撑大）
	var frame_rect := TextureRect.new()
	frame_rect.name = "CardFrameTexture"
	frame_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame_rect.stretch_mode = TextureRect.STRETCH_SCALE
	frame_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame_rect.texture = AssetRegistry.get_card_ui_texture("card_frame")
	frame_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_button.add_child(frame_rect)

	# 2.3 左上角能量晶核徽章（card_cost_badge.svg）+ 费用数字
	var badge_sz: float = clampf(w * 0.215, 28.0, 44.0)
	var cost_holder := Control.new()
	cost_holder.name = "CostBadgeHolder"
	cost_holder.position = Vector2(w * 0.048, h * 0.036)
	cost_holder.size = Vector2(badge_sz, badge_sz)
	cost_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_button.add_child(cost_holder)

	var cost_tex: Texture2D = AssetRegistry.get_card_ui_texture("card_cost_badge")
	if cost_tex != null:
		var cost_bg := TextureRect.new()
		cost_bg.name = "CostBadgeTexture"
		cost_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cost_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cost_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cost_bg.texture = cost_tex
		cost_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost_holder.add_child(cost_bg)

	var cost_lbl := Label.new()
	cost_lbl.name = "CostLabel"
	cost_lbl.text = "%d" % card_data.cost
	cost_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cost_lbl.add_theme_font_size_override("font_size", 14 if w < 190.0 else 16)
	cost_lbl.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))
	cost_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.09, 0.16, 0.92))
	cost_lbl.add_theme_constant_override("outline_size", 3)
	cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_holder.add_child(cost_lbl)

	# 2.4 上半画区内容：属性协议标识 + 类型 + SVG 词条标牌 + 机制标签
	var upper_clip := Control.new()
	upper_clip.name = "UpperArtClip"
	upper_clip.position = Vector2(w * 0.145, h * 0.125)
	upper_clip.size = Vector2(w * 0.710, h * 0.355)
	upper_clip.clip_contents = true
	upper_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_button.add_child(upper_clip)

	var upper_v := VBoxContainer.new()
	upper_v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	upper_v.alignment = BoxContainer.ALIGNMENT_CENTER
	upper_v.add_theme_constant_override("separation", 3)
	upper_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	upper_clip.add_child(upper_v)

	var elem_lbl := Label.new()
	elem_lbl.text = "◆ %s" % GameEnums.element_name(card_data.element)
	elem_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	elem_lbl.add_theme_font_size_override("font_size", 11)
	elem_lbl.add_theme_color_override("font_color", elem_col.lightened(0.32))
	elem_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	upper_v.add_child(elem_lbl)

	var type_lbl := Label.new()
	var type_suffix: String = " · 已重构+" if card_data.upgraded else ""
	type_lbl.text = "%s%s" % [GameEnums.card_type_name(card_data.card_type), type_suffix]
	type_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	type_lbl.add_theme_font_size_override("font_size", 9)
	type_lbl.add_theme_color_override("font_color", Color(0.46, 0.98, 0.74) if card_data.upgraded else Color(0.76, 0.84, 0.94))
	type_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	upper_v.add_child(type_lbl)

	if card_data.is_opener or card_data.is_unique:
		var svg_tags_row := HBoxContainer.new()
		svg_tags_row.alignment = BoxContainer.ALIGNMENT_CENTER
		svg_tags_row.add_theme_constant_override("separation", 4)
		svg_tags_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		upper_v.add_child(svg_tags_row)

		var tag_w: float = clampf(w * 0.28, 40.0, 58.0)
		var tag_h: float = clampf(h * 0.075, 15.0, 21.0)
		if card_data.is_opener:
			var op_tex: Texture2D = AssetRegistry.get_card_ui_texture("tag_opener")
			if op_tex != null:
				var op_tr := TextureRect.new()
				op_tr.name = "TagOpener"
				op_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				op_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				op_tr.custom_minimum_size = Vector2(tag_w, tag_h)
				op_tr.texture = op_tex
				op_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
				svg_tags_row.add_child(op_tr)
		if card_data.is_unique:
			var uq_tex: Texture2D = AssetRegistry.get_card_ui_texture("tag_unique")
			if uq_tex != null:
				var uq_tr := TextureRect.new()
				uq_tr.name = "TagUnique"
				uq_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				uq_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				uq_tr.custom_minimum_size = Vector2(tag_w, tag_h)
				uq_tr.texture = uq_tex
				uq_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
				svg_tags_row.add_child(uq_tr)

	var short_tags: String = _build_short_tags(card_data)
	if not short_tags.is_empty():
		var tag_lbl := Label.new()
		tag_lbl.text = short_tags
		tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag_lbl.clip_text = true
		tag_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tag_lbl.add_theme_font_size_override("font_size", 9)
		tag_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.44))
		tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		upper_v.add_child(tag_lbl)

	# 2.5 中部奶油色卡名横条（严格 clip_contents = true，字体克制不随尺寸失控）
	var name_clip := Control.new()
	name_clip.name = "CardNameClip"
	name_clip.position = Vector2(w * 0.132, h * 0.526)
	name_clip.size = Vector2(w * 0.736, h * 0.090)
	name_clip.clip_contents = true
	name_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_button.add_child(name_clip)

	var name_lbl := Label.new()
	name_lbl.name = "CardNameLabel"
	name_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_size_override("font_size", 11 if w < 210.0 else 12)
	name_lbl.add_theme_color_override("font_color", Color(0.06, 0.34, 0.22) if card_data.upgraded else Color(0.10, 0.12, 0.17))
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.text = card_data.card_name
	name_clip.add_child(name_lbl)

	# 2.6 下半暗蓝描述区（严格 clip_contents = true + AUTOWRAP_ARBITRARY，字号 9~11px 清晰舒展）
	var desc_clip := Control.new()
	desc_clip.name = "CardDescClip"
	desc_clip.position = Vector2(w * 0.142, h * 0.630)
	desc_clip.size = Vector2(w * 0.716, h * 0.285)
	desc_clip.clip_contents = true
	desc_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_button.add_child(desc_clip)

	var desc_lbl := Label.new()
	desc_lbl.name = "CardDescLabel"
	desc_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	desc_lbl.clip_text = true
	desc_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var desc_font_sz: int = 9 if w < 150.0 else (10 if w < 200.0 else 11)
	desc_lbl.add_theme_font_size_override("font_size", desc_font_sz)
	desc_lbl.add_theme_color_override("font_color", Color(0.90, 0.95, 1.0))
	desc_lbl.add_theme_constant_override("line_spacing", 1)
	desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc_lbl.text = card_data.description
	desc_clip.add_child(desc_lbl)

	# 3. 右上角快捷操作角标按钮（× / +，默认隐藏，悬停浮现）
	_quick_action_btn = Button.new()
	_quick_action_btn.name = "QuickActionButton"
	var qa_sz: float = 28.0
	_quick_action_btn.position = Vector2(w - qa_sz - 2.0, 2.0)
	_quick_action_btn.size = Vector2(qa_sz, qa_sz)
	_quick_action_btn.custom_minimum_size = Vector2(qa_sz, qa_sz)
	_quick_action_btn.z_index = 12
	_quick_action_btn.visible = false
	_quick_action_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_quick_action_btn.add_theme_color_override("font_color", Color.WHITE)
	_quick_action_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_quick_action_btn.add_theme_color_override("font_pressed_color", Color(0.90, 0.95, 1.0))
	add_child(_quick_action_btn)

	if _interactive:
		_hit_button.pressed.connect(func() -> void:
			if card_data != null:
				card_clicked.emit(card_data)
		)
		_hit_button.mouse_entered.connect(func() -> void:
			_surface_hovered = true
			_refresh_hover_state()
		)
		_hit_button.mouse_exited.connect(func() -> void:
			_surface_hovered = false
			_refresh_hover_state()
		)
		_quick_action_btn.pressed.connect(func() -> void:
			if card_data != null:
				quick_action_clicked.emit(card_data)
		)
		_quick_action_btn.mouse_entered.connect(func() -> void:
			_action_hovered = true
			_refresh_hover_state()
		)
		_quick_action_btn.mouse_exited.connect(func() -> void:
			_action_hovered = false
			_refresh_hover_state()
		)

	_update_quick_action_button()
	_apply_visual_state()


func _refresh_hover_state() -> void:
	var next_hovered: bool = _surface_hovered or _action_hovered
	if next_hovered == _is_hovered:
		return
	_is_hovered = next_hovered
	_update_quick_action_button()
	_apply_visual_state()
	if card_data != null:
		if _is_hovered:
			card_hovered.emit(card_data, self)
		else:
			card_unhovered.emit(card_data, self)


func _update_quick_action_button() -> void:
	if _quick_action_btn == null:
		return
	if _quick_action_mode == "NONE" or not _interactive:
		_quick_action_btn.visible = false
		return

	var is_remove: bool = (_quick_action_mode == "REMOVE")
	_quick_action_btn.text = "×" if is_remove else "+"
	_quick_action_btn.add_theme_font_size_override("font_size", 16 if is_remove else 17)
	_quick_action_btn.tooltip_text = "移出出战缓存集" if is_remove else "编入出战缓存集"

	var base_bg: Color = Color(0.76, 0.16, 0.22, 0.96) if is_remove else Color(0.10, 0.62, 0.48, 0.96)
	var border_col: Color = Color(1.0, 0.66, 0.56, 0.96) if is_remove else Color(0.52, 1.0, 0.86, 0.96)
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		if st == "hover":
			sb.bg_color = base_bg.lightened(0.18)
		elif st == "pressed":
			sb.bg_color = base_bg.darkened(0.15)
		else:
			sb.bg_color = base_bg
		sb.border_color = border_col
		sb.border_width_left = 2
		sb.border_width_right = 2
		sb.border_width_top = 2
		sb.border_width_bottom = 2
		sb.corner_radius_top_left = 14
		sb.corner_radius_top_right = 14
		sb.corner_radius_bottom_left = 14
		sb.corner_radius_bottom_right = 14
		_quick_action_btn.add_theme_stylebox_override(st, sb)

	_quick_action_btn.visible = _is_hovered


func _apply_visual_state() -> void:
	if _dimmed:
		modulate = Color(0.78, 0.82, 0.90, 0.96) if _is_hovered else DIMMED_MODULATE
	else:
		modulate = Color(1.08, 1.08, 1.12, 1.0) if _is_hovered else ACTIVE_MODULATE

	if _active_glow != null:
		_active_glow.visible = (not _dimmed) or _is_hovered

	if _interactive and is_inside_tree():
		if _hover_tween != null and _hover_tween.is_valid():
			_hover_tween.kill()
		var target_scale: Vector2 = Vector2(1.04, 1.04) if _is_hovered else Vector2.ONE
		z_index = 6 if _is_hovered else 0
		_hover_tween = create_tween()
		_hover_tween.tween_property(self, "scale", target_scale, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _build_short_tags(card: CardData) -> String:
	var tags: Array[String] = []
	if card.is_engine_card:
		tags.append("★常驻协议")
	if card.hit_count > 1:
		tags.append("×%d段" % card.hit_count)
	if card.element_gauge_add > 0 and (card.element == GameEnums.Element.WATER or card.element == GameEnums.Element.FIRE):
		tags.append("+%d%s" % [card.element_gauge_add, GameEnums.element_short_name(card.element)])
	if card.poison_scale_per_stack > 0:
		tags.append("错乱×%d" % card.poison_scale_per_stack)
	if card.burn_scale_damage > 0 or card.burn_scale_block > 0:
		tags.append("熔毁联动")
	if card.refund_on_bleed:
		tags.append("裂解退能")
	if card.double_burn_and_fire_turn:
		tags.append("过载×2")
	if card.double_next_attack:
		tags.append("下次攻×2")
	if card.flat_damage_reduction_turn > 0:
		tags.append("受击-%d" % card.flat_damage_reduction_turn)
	return " ".join(tags)


static func build_detail_with_upgrade(card: CardData) -> Dictionary:
	if card == null:
		return {
			"name": "",
			"cost": 0,
			"element_name": "",
			"type_name": "",
			"base_desc": "",
			"is_upgraded": false,
			"upgraded_name": "",
			"upgraded_cost": 0,
			"upgraded_desc": "",
			"diff_summary": "",
			"preview_card": null,
		}

	var upg: CardData = card.duplicate_card()
	if not upg.upgraded:
		upg.upgrade()

	var diffs: Array[String] = []
	if card.upgraded:
		diffs.append("当前已为重构升级（+）形态")
	else:
		if upg.cost != card.cost:
			diffs.append("耗能 %d → %d" % [card.cost, upg.cost])
		if upg.damage != card.damage:
			diffs.append("伤害 %d → %d" % [card.damage, upg.damage])
		if upg.hit_count != card.hit_count:
			diffs.append("段数 %d → %d" % [card.hit_count, upg.hit_count])
		if upg.block != card.block:
			diffs.append("护盾 %d → %d" % [card.block, upg.block])
		if upg.element_gauge_add != card.element_gauge_add:
			diffs.append("属性计数 +%d → +%d" % [card.element_gauge_add, upg.element_gauge_add])
		if upg.status_stacks != card.status_stacks:
			diffs.append("状态层数 %d → %d" % [card.status_stacks, upg.status_stacks])
		if upg.poison_scale_per_stack != card.poison_scale_per_stack:
			diffs.append("错乱增伤 +%d → +%d" % [card.poison_scale_per_stack, upg.poison_scale_per_stack])
		if upg.synergy_bonus_damage != card.synergy_bonus_damage:
			diffs.append("联动增伤 +%d → +%d" % [card.synergy_bonus_damage, upg.synergy_bonus_damage])
		if upg.draw_count != card.draw_count:
			diffs.append("抽牌 %d → %d" % [card.draw_count, upg.draw_count])
		if upg.energy_gain != card.energy_gain:
			diffs.append("回能 %d → %d" % [card.energy_gain, upg.energy_gain])
		if upg.flat_damage_reduction_turn != card.flat_damage_reduction_turn:
			diffs.append("受击减伤 %d → %d" % [card.flat_damage_reduction_turn, upg.flat_damage_reduction_turn])
		if diffs.is_empty():
			diffs.append("效果强化")

	return {
		"name": card.card_name,
		"cost": card.cost,
		"element_name": GameEnums.element_name(card.element),
		"type_name": GameEnums.card_type_name(card.card_type),
		"base_desc": card.description,
		"is_upgraded": card.upgraded,
		"upgraded_name": upg.card_name,
		"upgraded_cost": upg.cost,
		"upgraded_desc": upg.description,
		"diff_summary": " ｜ ".join(diffs),
		"preview_card": upg,
	}
