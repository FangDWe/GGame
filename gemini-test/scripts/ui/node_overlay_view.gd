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

var _run_state: RunState = null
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


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.03, 0.05, 0.84)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var dialog := PanelContainer.new()
	dialog.custom_minimum_size = Vector2(1140.0, 656.0)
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
	dialog.add_theme_stylebox_override("panel", sb)
	center.add_child(dialog)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 8)
	dialog.add_child(root_vbox)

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


func _clear_sections() -> void:
	for child: Node in _content_box.get_children():
		child.queue_free()
	for child: Node in _footer_box.get_children():
		child.queue_free()
	_feedback_label.text = ""
	_feedback_label.add_theme_color_override("font_color", Color(0.42, 0.92, 0.80))
	_title_label.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))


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


# 2. 指令缓存集整备（兼容 20 / 精简 15）+ 核心插槽模块单装备切换
func show_deck_editor(state: RunState) -> void:
	_run_state = state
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
		"当前模式：【%s（上限 %d）】 ｜ 出战指令：%d / %d ｜ 已破解指令库：%d 条（至少出战 %d 条）"
		+ " ｜ 每回合能源：%d · 读取：%d"
	) % [
		"兼容模式" if is_large else "精简模式",
		eff_limit,
		active_count,
		eff_limit,
		_run_state.collection.size(),
		min_size,
		_run_state.get_effective_max_energy(),
		_run_state.get_effective_turn_draw(),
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
		energy_lbl.text = "违禁超频电源：无"
		energy_lbl.add_theme_color_override("font_color", Color(0.60, 0.66, 0.76))
	else:
		energy_lbl.text = "⚡ 超频电源：%s（%s）" % [str(energy_relic.get("name", "")), str(energy_relic.get("description", ""))]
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
			slot_panel.custom_minimum_size = Vector2(252.0, 74.0)
			var sh := HBoxContainer.new()
			sh.add_theme_constant_override("separation", 8)
			slot_panel.add_child(sh)

			var icon_tex: Texture2D = AssetRegistry.get_relic_icon(rid)
			if icon_tex != null:
				sh.add_child(_make_icon_rect(icon_tex, Vector2(46.0, 46.0)))

			var sv := VBoxContainer.new()
			sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sv.add_theme_constant_override("separation", 3)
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
				sw_btn.custom_minimum_size = Vector2(76.0, 30.0)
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
	large_btn.custom_minimum_size = Vector2(284.0, 40.0)
	large_btn.pressed.connect(func() -> void:
		_run_state.set_deck_size_mode(RunState.DECK_SIZE_LARGE)
		_render_deck_editor("已切换为【兼容 %d 条】指令缓存集！" % _run_state.get_effective_deck_limit())
	)
	mode_row.add_child(large_btn)

	var small_btn := _make_action_button(
		"◆ 精简缓存集（%d 条上限）%s" % [small_cap, " · 当前" if not is_large else ""],
		Color(0.46, 0.26, 0.14) if not is_large else Color(0.14, 0.16, 0.22)
	)
	small_btn.custom_minimum_size = Vector2(284.0, 40.0)
	small_btn.pressed.connect(func() -> void:
		_run_state.set_deck_size_mode(RunState.DECK_SIZE_SMALL)
		_render_deck_editor("已切换为【精简 %d 条】指令缓存集，超出部分已退回指令库备用！" % _run_state.get_effective_deck_limit())
	)
	mode_row.add_child(small_btn)

	# 已破解指令库网格（4 列）
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_content_box.add_child(grid)

	for card: CardData in _run_state.collection:
		var is_active: bool = _run_state.is_card_active(card.uid)
		var elem_col: Color = GameEnums.element_color(card.element)
		var border_col: Color = Color(0.32, 0.90, 0.76, 0.78) if is_active else Color(0.34, 0.38, 0.48, 0.38)
		var bg_col: Color = Color(0.09, 0.14, 0.16, 0.94) if is_active else Color(0.07, 0.08, 0.12, 0.88)
		var item_panel := _make_banner(bg_col, border_col)
		item_panel.custom_minimum_size = Vector2(256.0, 144.0)

		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		item_panel.add_child(v)

		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(0.0, 3.0)
		bar.color = elem_col
		v.add_child(bar)

		var top_row := HBoxContainer.new()
		v.add_child(top_row)

		var title_lbl := Label.new()
		title_lbl.text = "%s (%d能)" % [card.card_name, card.cost]
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.add_theme_font_size_override("font_size", 13)
		title_lbl.add_theme_color_override("font_color", Color.WHITE if is_active else Color(0.66, 0.70, 0.78))
		top_row.add_child(title_lbl)

		var state_lbl := Label.new()
		state_lbl.text = "◆出战" if is_active else "◇备用"
		state_lbl.add_theme_font_size_override("font_size", 11)
		state_lbl.add_theme_color_override("font_color", Color(0.36, 0.94, 0.78) if is_active else Color(0.54, 0.58, 0.66))
		top_row.add_child(state_lbl)

		var badge_str: String = _build_card_badges_text(card)
		if not badge_str.is_empty():
			var b_lbl := Label.new()
			b_lbl.text = badge_str
			b_lbl.add_theme_font_size_override("font_size", 10)
			b_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.42) if (card.is_unique or card.is_engine_card) else Color(0.54, 0.90, 0.98))
			v.add_child(b_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = card.description
		desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", 11)
		desc_lbl.add_theme_color_override("font_color", Color(0.82, 0.86, 0.94) if is_active else Color(0.54, 0.58, 0.66))
		v.add_child(desc_lbl)

		var captured_uid: int = card.uid
		var captured_name: String = card.card_name
		var was_active: bool = is_active
		var toggle_btn := _make_action_button(
			"移回指令库" if is_active else "载入缓存集",
			Color(0.28, 0.16, 0.18) if is_active else Color(0.12, 0.34, 0.28)
		)
		toggle_btn.custom_minimum_size = Vector2(0.0, 26.0)
		toggle_btn.add_theme_font_size_override("font_size", 11)
		toggle_btn.pressed.connect(func() -> void:
			var ok: bool = _run_state.toggle_card_in_deck(captured_uid)
			if ok:
				var action_str: String = "已将【%s】移回指令库备用" if was_active else "已将【%s】载入出战缓存集"
				_render_deck_editor(action_str % captured_name)
			else:
				if not was_active:
					_render_deck_editor("⚠ 已达当前缓存上限（%d 条），请先移出 1 条指令或切换兼容模式！" % _run_state.get_effective_deck_limit())
				else:
					_render_deck_editor("⚠ 出战缓存集至少需保留 1 条指令。")
		)
		v.add_child(toggle_btn)

		grid.add_child(item_panel)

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


# 3. 战斗胜利战利品三选一
func show_combat_reward(state: RunState, reward_cards: Array[CardData], gold_gained: int, is_elite_weaken: bool) -> void:
	_run_state = state
	_clear_sections()
	visible = true

	_title_label.text = "◆ —— 遭遇清除 · 指令提取（3 选 1） —— ◆"
	var drop_tip: String = "（区域设施破坏奖励：属性专属引擎协议概率大幅提升，已过滤已拥有【独有协议】）" if is_elite_weaken else "（已过滤已拥有的【独有协议】）"
	_subtitle_label.text = "回收算力 +%d（当前算力：%d）。选择 1 条指令写入指令库（未满上限自动载入缓存集）%s" % [
		gold_gained,
		state.gold,
		drop_tip,
	]

	if is_elite_weaken:
		var weaken_panel := _make_banner(Color(0.24, 0.10, 0.28, 0.94), Color(0.88, 0.56, 0.98, 0.85))
		var w_lbl := Label.new()
		w_lbl.text = "◆ 区域控制设施已破坏！层主·芙洛拉最大耐久与攻击永久下降，修剪蜂变弱且解除【备份重启】！（累计破坏 %d 座）" % state.boss_weakened_count
		w_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		w_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		w_lbl.add_theme_font_size_override("font_size", 14)
		w_lbl.add_theme_color_override("font_color", Color(0.98, 0.92, 0.80))
		weaken_panel.add_child(w_lbl)
		_content_box.add_child(weaken_panel)

	var cards_row := HBoxContainer.new()
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_row.add_theme_constant_override("separation", 18)
	_content_box.add_child(cards_row)

	for card: CardData in reward_cards:
		var c_ref: CardData = card
		var card_widget := _make_card_choice_panel(c_ref, "写入指令库", func() -> void:
			_run_state.add_card(c_ref.duplicate_card())
			_close()
		)
		cards_row.add_child(card_widget)

	var skip_btn := _make_action_button("跳过提取，返回舱网", Color(0.18, 0.21, 0.28))
	skip_btn.pressed.connect(_close)
	_footer_box.add_child(skip_btn)


# 4. 休整舱
func show_rest(state: RunState) -> void:
	_run_state = state
	_clear_sections()
	visible = true

	_title_label.text = "◆ —— 生态休整舱 · 机骸维护 —— ◆"
	_subtitle_label.text = "当前耐久 %d / %d。可为护卫机 K-00 执行应急自修，或超频重构指令库中的 1 条未升级指令。" % [state.player_hp, state.player_max_hp]

	var top_actions := HBoxContainer.new()
	top_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	top_actions.add_theme_constant_override("separation", 20)
	_content_box.add_child(top_actions)

	var heal_target: int = mini(state.player_max_hp, state.player_hp + REST_HEAL_AMOUNT)
	var heal_btn := _make_action_button("◆ 舱体修复 +%d 耐久（%d → %d）" % [REST_HEAL_AMOUNT, state.player_hp, heal_target], Color(0.12, 0.36, 0.26))
	heal_btn.custom_minimum_size = Vector2(320.0, 50.0)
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
	rand_upg_btn.custom_minimum_size = Vector2(280.0, 50.0)
	rand_upg_btn.disabled = upgradable_cards.is_empty()
	rand_upg_btn.pressed.connect(func() -> void:
		if not upgradable_cards.is_empty():
			var picked_card: CardData = upgradable_cards[randi() % upgradable_cards.size()]
			picked_card.upgrade()
		_close()
	)
	top_actions.add_child(rand_upg_btn)

	var list_title := Label.new()
	list_title.text = "或自选以下 1 条未升级指令进行重构升级（点击即升级并返回舱网）："
	list_title.add_theme_font_size_override("font_size", 13)
	list_title.add_theme_color_override("font_color", Color(0.76, 0.82, 0.92))
	_content_box.add_child(list_title)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_content_box.add_child(grid)

	if upgradable_cards.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "当前指令库已全部完成重构升级！"
		empty_lbl.add_theme_font_size_override("font_size", 15)
		grid.add_child(empty_lbl)
	else:
		for c: CardData in upgradable_cards:
			var captured_card: CardData = c
			var active_mark: String = "[出战]" if state.is_card_active(c.uid) else "[备用]"
			var btn := _make_action_button("%s %s (%d能·%s)\n%s" % [active_mark, c.card_name, c.cost, GameEnums.element_short_name(c.element), c.description], Color(0.14, 0.18, 0.26))
			btn.custom_minimum_size = Vector2(342.0, 72.0)
			btn.add_theme_font_size_override("font_size", 12)
			btn.pressed.connect(func() -> void:
				captured_card.upgrade()
				_close()
			)
			grid.add_child(btn)

	var leave_btn := _make_action_button("离开休整舱", Color(0.18, 0.21, 0.28))
	leave_btn.pressed.connect(_close)
	_footer_box.add_child(leave_btn)


# 5. 维护终端（商店）：8 指令展位 + 2 常驻/超频电源 + 最多 2 核心芯片（单店限购 1）+ 无限递增重扫扇区（25→40→55...）
func show_shop(state: RunState) -> void:
	_run_state = state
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

	# 8 条精选指令展位（4 × 2 网格）
	var buy_lbl := Label.new()
	buy_lbl.text = "◆ 精选协议指令（共 %d 条 · 每条 %d 算力 · 已自动过滤已拥有【独有协议】）：" % [_shop_cards.size(), SHOP_BUY_PRICE]
	buy_lbl.add_theme_font_size_override("font_size", 13)
	buy_lbl.add_theme_color_override("font_color", Color(0.98, 0.86, 0.44))
	_content_box.add_child(buy_lbl)

	var cards_grid := GridContainer.new()
	cards_grid.columns = 4
	cards_grid.add_theme_constant_override("h_separation", 10)
	cards_grid.add_theme_constant_override("v_separation", 10)
	_content_box.add_child(cards_grid)

	for i: int in range(_shop_cards.size()):
		var card: CardData = _shop_cards[i]
		var bought: bool = _shop_bought_flags[i]
		var can_buy: bool = (not bought) and (_run_state.gold >= SHOP_BUY_PRICE)
		var captured_i: int = i
		var btn_text: String = "已售罄" if bought else ("购入（%d 算力）" % SHOP_BUY_PRICE)
		var w := _make_card_choice_panel(card, btn_text, func() -> void:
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
		, not can_buy, 256.0, 204.0)
		cards_grid.add_child(w)

	var leave_btn := _make_action_button("断开维护终端，返回舱网", Color(0.18, 0.24, 0.34))
	leave_btn.pressed.connect(_close)
	_footer_box.add_child(leave_btn)


# 6. 补给箱：预览模块 + 【拿取此模块】与【跳过 / 不拿】双按钮
func show_treasure(state: RunState) -> void:
	_run_state = state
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
		visible = false
		restart_requested.emit()
	)
	_footer_box.add_child(restart_btn)


func _close() -> void:
	visible = false
	overlay_closed.emit()


func _build_card_badges_text(card: CardData) -> String:
	var badges: Array[String] = []
	if card.is_unique:
		badges.append("[独有协议]")
	if card.is_opener:
		badges.append("[优先加载]")
	if card.is_engine_card:
		badges.append("[★%s]" % GameEnums.engine_name(card.engine_id))
	if card.hit_count > 1:
		badges.append("[×%d段]" % card.hit_count)
	if card.element_gauge_add > 0 and (card.element == GameEnums.Element.WATER or card.element == GameEnums.Element.FIRE):
		badges.append("[+%d%s]" % [card.element_gauge_add, GameEnums.element_short_name(card.element)])
	if card.poison_scale_per_stack > 0:
		badges.append("[错乱×%d]" % card.poison_scale_per_stack)
	if card.burn_scale_damage > 0 or card.burn_scale_block > 0:
		badges.append("[熔毁伤+盾]")
	if card.double_burn_and_fire_turn:
		badges.append("[过载×2]")
	if card.double_next_attack:
		badges.append("[下次攻×2]")
	if card.flat_damage_reduction_turn > 0:
		badges.append("[受击-%d]" % card.flat_damage_reduction_turn)
	if card.refund_on_bleed:
		badges.append("[裂解退能]")
	return " ".join(badges)


func _make_card_choice_panel(
	card: CardData,
	button_text: String,
	on_click: Callable,
	is_disabled: bool = false,
	card_w: float = 250.0,
	card_h: float = 248.0
) -> Control:
	var elem_col: Color = GameEnums.element_color(card.element)
	var border_col: Color = Color(0.98, 0.84, 0.36, 0.88) if (card.is_engine_card or card.is_unique) else Color(elem_col.r, elem_col.g, elem_col.b, 0.65)
	var bg_col: Color = Color(0.14, 0.12, 0.10, 0.96) if (card.is_engine_card or card.is_unique) else Color(0.09, 0.11, 0.16, 0.95)
	var panel := _make_banner(bg_col, border_col)
	panel.custom_minimum_size = Vector2(card_w, card_h)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(vbox)

	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(0.0, 3.0)
	bar.color = elem_col
	vbox.add_child(bar)

	var meta := Label.new()
	meta.text = "%d能 · %s · %s" % [card.cost, GameEnums.element_short_name(card.element), GameEnums.card_type_name(card.card_type)]
	meta.add_theme_font_size_override("font_size", 11)
	meta.add_theme_color_override("font_color", elem_col.lightened(0.28))
	vbox.add_child(meta)

	var title := Label.new()
	title.text = card.card_name
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(1.0, 0.92, 0.56) if (card.is_engine_card or card.is_unique) else Color.WHITE)
	vbox.add_child(title)

	var badge_str: String = _build_card_badges_text(card)
	if not badge_str.is_empty():
		var badge_lbl := Label.new()
		badge_lbl.text = badge_str
		badge_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		badge_lbl.add_theme_font_size_override("font_size", 10)
		badge_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.38) if (card.is_engine_card or card.is_unique) else Color(0.54, 0.92, 0.98))
		vbox.add_child(badge_lbl)

	var desc := Label.new()
	desc.text = card.description
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 11)
	desc.add_theme_color_override("font_color", Color(0.84, 0.89, 0.96))
	vbox.add_child(desc)

	var btn := _make_action_button(button_text, elem_col.darkened(0.32))
	btn.custom_minimum_size = Vector2(0.0, 30.0)
	btn.add_theme_font_size_override("font_size", 12)
	btn.disabled = is_disabled
	btn.pressed.connect(on_click)
	vbox.add_child(btn)

	return panel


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
