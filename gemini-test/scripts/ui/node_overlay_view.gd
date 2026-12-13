class_name NodeOverlayView
extends Control

signal overlay_closed()
signal restart_requested()

const SHOP_BUY_PRICE: int = 40
const SHOP_CORE_RELIC_PRICE: int = 65
const REST_HEAL_AMOUNT: int = 18

var _run_state: RunState = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _content_box: VBoxContainer = null
var _footer_box: HBoxContainer = null
var _feedback_label: Label = null

var _shop_cards: Array[CardData] = []
var _shop_bought_flags: Array[bool] = []
var _shop_core_relics: Array[Dictionary] = []
var _shop_core_relic_bought_id: String = ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.03, 0.04, 0.08, 0.86)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var dialog := PanelContainer.new()
	dialog.custom_minimum_size = Vector2(1040.0, 610.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.12, 0.19, 0.98)
	sb.border_color = Color(0.45, 0.62, 0.86)
	sb.border_width_left = 3
	sb.border_width_right = 3
	sb.border_width_top = 3
	sb.border_width_bottom = 3
	sb.corner_radius_top_left = 14
	sb.corner_radius_top_right = 14
	sb.corner_radius_bottom_left = 14
	sb.corner_radius_bottom_right = 14
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	dialog.add_theme_stylebox_override("panel", sb)
	center.add_child(dialog)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 10)
	dialog.add_child(root_vbox)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 25)
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62))
	root_vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.add_theme_font_size_override("font_size", 14)
	_subtitle_label.add_theme_color_override("font_color", Color(0.84, 0.90, 0.98))
	root_vbox.add_child(_subtitle_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(scroll)

	_content_box = VBoxContainer.new()
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_box.add_theme_constant_override("separation", 12)
	scroll.add_child(_content_box)

	_feedback_label = Label.new()
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_label.add_theme_font_size_override("font_size", 14)
	_feedback_label.add_theme_color_override("font_color", Color(0.45, 0.96, 0.72))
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
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62))


# 1. 开局 4 选 1 属性核心遗物
func show_starting_relic_select(state: RunState) -> void:
	_run_state = state
	_clear_sections()
	visible = true

	_title_label.text = "✨ 选择起始属性核心遗物（4 选 1）"
	_subtitle_label.text = "选定你的初始流派核心后进入网状一笔画地图！其余未选的核心遗物将在商店中以「2 选 1 轮换」形式出现。"

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	_content_box.add_child(row)

	var core_relics: Array[Dictionary] = ContentDB.get_core_relics()
	for relic: Dictionary in core_relics:
		var r_id: String = str(relic.get("id", ""))
		var elem: int = int(relic.get("element", GameEnums.Element.NONE))
		var elem_col: Color = GameEnums.element_color(elem)
		var card := _make_banner(Color(0.14, 0.17, 0.25), elem_col)
		card.custom_minimum_size = Vector2(226.0, 320.0)

		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 10)
		card.add_child(v)

		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(0.0, 12.0)
		bar.color = elem_col
		v.add_child(bar)

		var tag_lbl := Label.new()
		tag_lbl.text = "%s属性核心 · %s" % [GameEnums.element_name(elem), _core_relic_archetype_tip(r_id)]
		tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag_lbl.add_theme_font_size_override("font_size", 13)
		tag_lbl.add_theme_color_override("font_color", elem_col.lightened(0.30))
		v.add_child(tag_lbl)

		var name_lbl := Label.new()
		name_lbl.text = str(relic.get("name", "核心遗物"))
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 21)
		name_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.68))
		v.add_child(name_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = str(relic.get("description", ""))
		desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", 15)
		desc_lbl.add_theme_color_override("font_color", Color(0.90, 0.94, 1.0))
		v.add_child(desc_lbl)

		var captured_id: String = r_id
		var pick_btn := _make_action_button("选择此核心遗物", elem_col.darkened(0.22))
		pick_btn.custom_minimum_size = Vector2(180.0, 48.0)
		pick_btn.pressed.connect(func() -> void:
			_run_state.choose_starting_relic(captured_id)
			_close()
		)
		v.add_child(pick_btn)

		row.add_child(card)


func _core_relic_archetype_tip(relic_id: String) -> String:
	match relic_id:
		"core_water":
			return "控场冻结流"
		"core_fire":
			return "持续灼烧流"
		"core_wood":
			return "剧毒核爆流"
		"core_physical":
			return "多段流血连击流"
		_:
			return "流派核心"


# 2. 自由编辑大小牌库（大牌库 20 张 / 小牌库 15 张）
func show_deck_editor(state: RunState) -> void:
	_run_state = state
	visible = true
	_render_deck_editor("")


func _render_deck_editor(feedback_msg: String) -> void:
	_clear_sections()
	var active_count: int = _run_state.get_active_deck().size()
	var min_size: int = _run_state.get_min_active_deck_size()
	var is_large: bool = (_run_state.deck_size_mode == RunState.DECK_SIZE_LARGE)

	_title_label.text = "🃏 自由编辑出战牌库（20 张大牌库 / 15 张小牌库）"
	_subtitle_label.text = (
		"当前规格：【%s（上限 %d 张）】 ｜ 已编入出战：%d / %d ｜ 收藏池总数：%d 张（至少出战 %d 张）\n"
		+ "提示：大小牌库无额外数值补偿；大牌库适合前期过渡容错，构筑成型后可切为 15 张小牌库提纯循环！"
	) % [
		"大牌库" if is_large else "小牌库",
		_run_state.deck_size_mode,
		active_count,
		_run_state.deck_size_mode,
		_run_state.collection.size(),
		min_size,
	]
	_feedback_label.text = feedback_msg

	# 规格切换栏
	var mode_row := HBoxContainer.new()
	mode_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mode_row.add_theme_constant_override("separation", 18)
	_content_box.add_child(mode_row)

	var large_btn := _make_action_button(
		"📦 大牌库（20 张上限）%s" % (" [当前]" if is_large else ""),
		Color(0.18, 0.48, 0.68) if is_large else Color(0.22, 0.25, 0.34)
	)
	large_btn.custom_minimum_size = Vector2(260.0, 46.0)
	large_btn.pressed.connect(func() -> void:
		_run_state.set_deck_size_mode(RunState.DECK_SIZE_LARGE)
		_render_deck_editor("已切换为【20 张大牌库】模式，可点击下方收藏卡牌自由编入！")
	)
	mode_row.add_child(large_btn)

	var small_btn := _make_action_button(
		"⚡ 小牌库（15 张上限）%s" % (" [当前]" if not is_large else ""),
		Color(0.62, 0.36, 0.14) if not is_large else Color(0.22, 0.25, 0.34)
	)
	small_btn.custom_minimum_size = Vector2(260.0, 46.0)
	small_btn.pressed.connect(func() -> void:
		_run_state.set_deck_size_mode(RunState.DECK_SIZE_SMALL)
		_render_deck_editor("已切换为【15 张小牌库】模式，超出上限的卡牌已退回收藏备用！")
	)
	mode_row.add_child(small_btn)

	# 收藏池卡牌网格（点击即可移入/移出出战牌库）
	var grid := HFlowContainer.new()
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_content_box.add_child(grid)

	for card: CardData in _run_state.collection:
		var is_active: bool = _run_state.is_card_active(card.uid)
		var elem_col: Color = GameEnums.element_color(card.element)
		var border_col: Color = Color(0.26, 0.96, 0.68) if is_active else Color(0.32, 0.35, 0.44)
		var bg_col: Color = Color(0.14, 0.22, 0.22) if is_active else Color(0.11, 0.12, 0.17)
		var item_panel := _make_banner(bg_col, border_col)
		item_panel.custom_minimum_size = Vector2(226.0, 142.0)

		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		item_panel.add_child(v)

		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(0.0, 7.0)
		bar.color = elem_col
		v.add_child(bar)

		var top_row := HBoxContainer.new()
		v.add_child(top_row)

		var title_lbl := Label.new()
		title_lbl.text = "%s (%d费)" % [card.card_name, card.cost]
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.add_theme_font_size_override("font_size", 14)
		title_lbl.add_theme_color_override("font_color", Color.WHITE if is_active else Color(0.70, 0.74, 0.82))
		top_row.add_child(title_lbl)

		var state_lbl := Label.new()
		state_lbl.text = "✅出战" if is_active else "⬜备用"
		state_lbl.add_theme_font_size_override("font_size", 12)
		state_lbl.add_theme_color_override("font_color", Color(0.36, 0.98, 0.74) if is_active else Color(0.58, 0.62, 0.70))
		top_row.add_child(state_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = card.description
		desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", 11)
		desc_lbl.add_theme_color_override("font_color", Color(0.84, 0.88, 0.96) if is_active else Color(0.58, 0.62, 0.70))
		v.add_child(desc_lbl)

		var captured_uid: int = card.uid
		var captured_name: String = card.card_name
		var was_active: bool = is_active
		var toggle_btn := _make_action_button(
			"移出出战" if is_active else "编入出战",
			Color(0.36, 0.22, 0.22) if is_active else Color(0.16, 0.44, 0.34)
		)
		toggle_btn.custom_minimum_size = Vector2(0.0, 28.0)
		toggle_btn.add_theme_font_size_override("font_size", 12)
		toggle_btn.pressed.connect(func() -> void:
			var ok: bool = _run_state.toggle_card_in_deck(captured_uid)
			if ok:
				var action_str: String = "已将【%s】移回收藏备用" if was_active else "已将【%s】编入出战牌库"
				_render_deck_editor(action_str % captured_name)
			else:
				if not was_active:
					_render_deck_editor("⚠ 已达当前牌库上限（%d 张），请先移出 1 张牌或切换 20 张大牌库！" % _run_state.deck_size_mode)
				else:
					_render_deck_editor("⚠ 牌库至少需保留 1 张卡牌。")
		)
		v.add_child(toggle_btn)

		grid.add_child(item_panel)

	var can_confirm: bool = _run_state.can_confirm_deck()
	if not can_confirm:
		_feedback_label.text = "⚠ 当前仅编入 %d 张，请至少编入 %d 张出战卡牌后再确认返回！" % [active_count, min_size]
		_feedback_label.add_theme_color_override("font_color", Color(1.0, 0.56, 0.48))
	else:
		_feedback_label.add_theme_color_override("font_color", Color(0.45, 0.96, 0.72))

	var confirm_btn := _make_action_button("确认牌库，返回地图", Color(0.18, 0.54, 0.38))
	confirm_btn.custom_minimum_size = Vector2(240.0, 46.0)
	confirm_btn.disabled = not can_confirm
	confirm_btn.pressed.connect(_close)
	_footer_box.add_child(confirm_btn)


# 3. 战斗胜利三选一抓牌
func show_combat_reward(state: RunState, reward_cards: Array[CardData], gold_gained: int, is_elite_weaken: bool) -> void:
	_run_state = state
	_clear_sections()
	visible = true

	_title_label.text = "⚔ 战斗胜利！战利品三选一"
	var drop_tip: String = "（削弱精英掉落：属性专属过牌/能力引擎卡概率大幅提升！）" if is_elite_weaken else ""
	_subtitle_label.text = "获得金币 +%d（当前金币：%d）。选择 1 张卡牌收入收藏池（未满上限自动出战）%s" % [
		gold_gained,
		state.gold,
		drop_tip,
	]

	if is_elite_weaken:
		var weaken_panel := _make_banner(Color(0.36, 0.14, 0.42), Color(0.96, 0.62, 1.0))
		var w_lbl := Label.new()
		w_lbl.text = "⚡ 削弱精英已击破！Boss 最大生命与攻击永久下降，且 Boss 战腐化事件已解除！（累计削弱 %d 次）" % state.boss_weakened_count
		w_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		w_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		w_lbl.add_theme_font_size_override("font_size", 15)
		w_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.76))
		weaken_panel.add_child(w_lbl)
		_content_box.add_child(weaken_panel)

	var cards_row := HBoxContainer.new()
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_row.add_theme_constant_override("separation", 18)
	_content_box.add_child(cards_row)

	for card: CardData in reward_cards:
		var c_ref: CardData = card
		var card_widget := _make_card_choice_panel(c_ref, "加入收藏/牌库", func() -> void:
			_run_state.add_card(c_ref.duplicate_card())
			_close()
		)
		cards_row.add_child(card_widget)

	var skip_btn := _make_action_button("跳过抓牌，返回地图", Color(0.26, 0.29, 0.38))
	skip_btn.pressed.connect(_close)
	_footer_box.add_child(skip_btn)


# 4. 休息处
func show_rest(state: RunState) -> void:
	_run_state = state
	_clear_sections()
	visible = true

	_title_label.text = "🔥 休息处"
	_subtitle_label.text = "当前血量 %d / %d。你可以选择回血休整，或升级收藏池中的 1 张卡牌。" % [state.player_hp, state.player_max_hp]

	var top_actions := HBoxContainer.new()
	top_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	top_actions.add_theme_constant_override("separation", 20)
	_content_box.add_child(top_actions)

	var heal_target: int = mini(state.player_max_hp, state.player_hp + REST_HEAL_AMOUNT)
	var heal_btn := _make_action_button("❤ 营地回血 +%d HP（%d → %d）" % [REST_HEAL_AMOUNT, state.player_hp, heal_target], Color(0.16, 0.46, 0.28))
	heal_btn.custom_minimum_size = Vector2(320.0, 54.0)
	heal_btn.pressed.connect(func() -> void:
		_run_state.heal(REST_HEAL_AMOUNT)
		_close()
	)
	top_actions.add_child(heal_btn)

	var upgradable_cards: Array[CardData] = []
	for c: CardData in state.collection:
		if not c.upgraded:
			upgradable_cards.append(c)

	var rand_upg_btn := _make_action_button("⚒ 随机升级 1 张未升级卡牌", Color(0.46, 0.34, 0.14))
	rand_upg_btn.custom_minimum_size = Vector2(280.0, 54.0)
	rand_upg_btn.disabled = upgradable_cards.is_empty()
	rand_upg_btn.pressed.connect(func() -> void:
		if not upgradable_cards.is_empty():
			var picked_card: CardData = upgradable_cards[randi() % upgradable_cards.size()]
			picked_card.upgrade()
		_close()
	)
	top_actions.add_child(rand_upg_btn)

	var list_title := Label.new()
	list_title.text = "或自选以下 1 张未升级卡牌进行锻造升级（点击即升级并返回地图）："
	list_title.add_theme_font_size_override("font_size", 14)
	list_title.add_theme_color_override("font_color", Color(0.80, 0.86, 0.96))
	_content_box.add_child(list_title)

	var grid := HFlowContainer.new()
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_content_box.add_child(grid)

	if upgradable_cards.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "当前收藏池已全部升级！"
		empty_lbl.add_theme_font_size_override("font_size", 15)
		grid.add_child(empty_lbl)
	else:
		for c: CardData in upgradable_cards:
			var captured_card: CardData = c
			var active_mark: String = "[出战]" if state.is_card_active(c.uid) else "[备用]"
			var btn := _make_action_button("%s %s (%d费·%s)\n%s" % [active_mark, c.card_name, c.cost, GameEnums.element_name(c.element), c.description], Color(0.20, 0.24, 0.34))
			btn.custom_minimum_size = Vector2(290.0, 76.0)
			btn.add_theme_font_size_override("font_size", 12)
			btn.pressed.connect(func() -> void:
				captured_card.upgrade()
				_close()
			)
			grid.add_child(btn)

	var leave_btn := _make_action_button("直接离开", Color(0.26, 0.29, 0.38))
	leave_btn.pressed.connect(_close)
	_footer_box.add_child(leave_btn)


# 5. 商店（v2.0：无删牌；售卖 4 张精选卡牌 + 最多 2 种未拥有属性核心遗物，单店限购 1 个）
func show_shop(state: RunState) -> void:
	_run_state = state
	_shop_cards = ContentDB.get_random_reward_cards(4, "SHOP")
	_shop_bought_flags = [false, false, false, false]
	_shop_core_relics = state.get_shop_core_relic_offers(2)
	_shop_core_relic_bought_id = ""
	visible = true
	_render_shop_content("")


func _render_shop_content(feedback_msg: String) -> void:
	_clear_sections()
	_title_label.text = "🪙 黑市商店（属性核心遗物轮换 + 精选卡池）"
	_subtitle_label.text = "当前金币：%d ｜ 商店已取消删牌，请前往大地图【编辑牌库】自由切换 20/15 牌库！" % _run_state.gold
	_feedback_label.text = feedback_msg

	# 核心遗物专柜（单店限购 1 个）
	var relic_title := Label.new()
	relic_title.text = "💎 属性核心遗物专柜（每次进店从剩余未拥有核心中展示最多 2 种，本店限购 1 个 · %d 金币）：" % SHOP_CORE_RELIC_PRICE
	relic_title.add_theme_font_size_override("font_size", 15)
	relic_title.add_theme_color_override("font_color", Color(0.60, 0.94, 1.0))
	_content_box.add_child(relic_title)

	if _shop_core_relics.is_empty():
		var all_owned_banner := _make_banner(Color(0.16, 0.28, 0.20), Color(0.42, 0.94, 0.64))
		var lbl := Label.new()
		lbl.text = "🏆 已集齐全部 4 种属性核心遗物！商店不再刷出核心遗物。"
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 15)
		lbl.add_theme_color_override("font_color", Color(0.92, 1.0, 0.88))
		all_owned_banner.add_child(lbl)
		_content_box.add_child(all_owned_banner)
	else:
		var relic_row := HBoxContainer.new()
		relic_row.alignment = BoxContainer.ALIGNMENT_CENTER
		relic_row.add_theme_constant_override("separation", 18)
		_content_box.add_child(relic_row)

		var any_bought: bool = not _shop_core_relic_bought_id.is_empty()
		for relic: Dictionary in _shop_core_relics:
			var r_id: String = str(relic.get("id", ""))
			var r_name: String = str(relic.get("name", "核心遗物"))
			var elem: int = int(relic.get("element", GameEnums.Element.NONE))
			var elem_col: Color = GameEnums.element_color(elem)
			var is_this_bought: bool = (r_id == _shop_core_relic_bought_id)
			var locked_by_limit: bool = any_bought and not is_this_bought
			var can_buy: bool = (not any_bought) and (_run_state.gold >= SHOP_CORE_RELIC_PRICE)

			var r_panel := _make_banner(
				Color(0.15, 0.19, 0.27) if not locked_by_limit else Color(0.11, 0.12, 0.16),
				elem_col if not locked_by_limit else Color(0.32, 0.34, 0.40)
			)
			r_panel.custom_minimum_size = Vector2(430.0, 126.0)

			var rv := VBoxContainer.new()
			rv.add_theme_constant_override("separation", 5)
			r_panel.add_child(rv)

			var r_head := Label.new()
			r_head.text = "✨ %s（%s核心）" % [r_name, GameEnums.element_name(elem)]
			r_head.add_theme_font_size_override("font_size", 17)
			r_head.add_theme_color_override("font_color", Color(1.0, 0.90, 0.45) if not locked_by_limit else Color(0.58, 0.62, 0.68))
			rv.add_child(r_head)

			var r_desc := Label.new()
			r_desc.text = str(relic.get("description", ""))
			r_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
			r_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			r_desc.add_theme_font_size_override("font_size", 13)
			r_desc.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98) if not locked_by_limit else Color(0.55, 0.58, 0.64))
			rv.add_child(r_desc)

			var btn_txt: String = "购买核心遗物（%d 金币）" % SHOP_CORE_RELIC_PRICE
			if is_this_bought:
				btn_txt = "✅ 已购买"
			elif locked_by_limit:
				btn_txt = "🔒 本店限购 1 个"
			elif _run_state.gold < SHOP_CORE_RELIC_PRICE:
				btn_txt = "金币不足（需 %d 金币）" % SHOP_CORE_RELIC_PRICE

			var captured_relic: Dictionary = relic.duplicate(true)
			var buy_r_btn := _make_action_button(btn_txt, elem_col.darkened(0.24))
			buy_r_btn.custom_minimum_size = Vector2(0.0, 34.0)
			buy_r_btn.add_theme_font_size_override("font_size", 13)
			buy_r_btn.disabled = not can_buy
			buy_r_btn.pressed.connect(func() -> void:
				if not _shop_core_relic_bought_id.is_empty() or _run_state.gold < SHOP_CORE_RELIC_PRICE:
					return
				_run_state.gold -= SHOP_CORE_RELIC_PRICE
				_run_state.add_relic(captured_relic)
				_shop_core_relic_bought_id = str(captured_relic.get("id", ""))
				_render_shop_content("已购买核心遗物【%s】！本店核心遗物限购 1 个已锁定。" % str(captured_relic.get("name", "")))
			)
			rv.add_child(buy_r_btn)
			relic_row.add_child(r_panel)

	var sep := HSeparator.new()
	_content_box.add_child(sep)

	# 4 张精选卡牌区
	var buy_lbl := Label.new()
	buy_lbl.text = "🃏 精选卡牌（每张 %d 金币 · 属性专属过牌/能力引擎卡概率大幅提升！）：" % SHOP_BUY_PRICE
	buy_lbl.add_theme_font_size_override("font_size", 15)
	buy_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.38))
	_content_box.add_child(buy_lbl)

	var cards_row := HBoxContainer.new()
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_row.add_theme_constant_override("separation", 12)
	_content_box.add_child(cards_row)

	for i: int in range(_shop_cards.size()):
		var card: CardData = _shop_cards[i]
		var bought: bool = _shop_bought_flags[i]
		var can_buy: bool = (not bought) and (_run_state.gold >= SHOP_BUY_PRICE)
		var captured_i: int = i
		var btn_text: String = "已售出" if bought else ("购买（%d 金币）" % SHOP_BUY_PRICE)
		var w := _make_card_choice_panel(card, btn_text, func() -> void:
			if _shop_bought_flags[captured_i] or _run_state.gold < SHOP_BUY_PRICE:
				return
			_run_state.gold -= SHOP_BUY_PRICE
			_shop_bought_flags[captured_i] = true
			_run_state.add_card(_shop_cards[captured_i].duplicate_card())
			_render_shop_content("已购买【%s】并加入收藏池（出战 %d/%d）！" % [
				_shop_cards[captured_i].card_name,
				_run_state.get_active_deck().size(),
				_run_state.deck_size_mode,
			])
		, not can_buy, 224.0, 232.0)
		cards_row.add_child(w)

	var leave_btn := _make_action_button("离开商店，返回地图", Color(0.24, 0.34, 0.48))
	leave_btn.pressed.connect(_close)
	_footer_box.add_child(leave_btn)


# 6. 宝箱
func show_treasure(state: RunState) -> void:
	_run_state = state
	_clear_sections()
	visible = true

	_title_label.text = "💎 发现古老宝箱！"
	var relic: Dictionary = ContentDB.get_random_relic(state.get_owned_relic_ids())

	if relic.is_empty():
		var bonus_gold: int = 60
		state.gold += bonus_gold
		_subtitle_label.text = "你已收集全部宝箱遗物！宝箱化作 +%d 金币（当前金币：%d）。" % [bonus_gold, state.gold]
	else:
		state.add_relic(relic)
		_subtitle_label.text = "获得全局被动遗物，立即生效于后续所有战斗！"

		var banner := _make_banner(Color(0.14, 0.26, 0.42), Color(0.42, 0.88, 1.0))
		banner.custom_minimum_size = Vector2(560.0, 150.0)
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 10)
		banner.add_child(v)

		var name_lbl := Label.new()
		name_lbl.text = "✨ %s" % str(relic.get("name", "神秘遗物"))
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 24)
		name_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.36))
		v.add_child(name_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = str(relic.get("description", ""))
		desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", 16)
		desc_lbl.add_theme_color_override("font_color", Color(0.90, 0.96, 1.0))
		v.add_child(desc_lbl)

		var center_box := CenterContainer.new()
		center_box.add_child(banner)
		_content_box.add_child(center_box)

	var ok_btn := _make_action_button("收下宝藏，返回地图", Color(0.18, 0.48, 0.66))
	ok_btn.pressed.connect(_close)
	_footer_box.add_child(ok_btn)


# 7. 胜负结算界面
func show_run_result(victory: bool, state: RunState, visited_count: int) -> void:
	_run_state = state
	_clear_sections()
	visible = true

	if victory:
		_title_label.text = "🏆 胜利通关！你击败了关底 Boss！"
		_title_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.30))
		_subtitle_label.text = "恭喜完成本次网状一笔画远征！"
	else:
		_title_label.text = "💀 探索失败！你在战斗中倒下了"
		_title_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.46))
		_subtitle_label.text = "可尝试逛商店补齐属性核心与引擎卡、切 15 张小牌库提纯，或先击杀【削弱精英】！"

	var summary := _make_banner(Color(0.14, 0.17, 0.25), Color(0.42, 0.52, 0.72))
	var s_lbl := Label.new()
	s_lbl.text = (
		"本局结算数据：\n"
		+ "• 一笔画经过节点数：%d\n"
		+ "• 击破削弱精英次数：%d 次\n"
		+ "• 剩余生命值：%d / %d\n"
		+ "• 出战牌库 / 收藏池：%d 张（%d档） / %d 张收藏\n"
		+ "• 持有遗物数量：%d 个\n"
		+ "• 剩余金币：%d"
	) % [
		visited_count,
		state.boss_weakened_count,
		state.player_hp,
		state.player_max_hp,
		state.get_active_deck().size(),
		state.deck_size_mode,
		state.collection.size(),
		state.relics.size(),
		state.gold,
	]
	s_lbl.add_theme_font_size_override("font_size", 17)
	s_lbl.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	summary.add_child(s_lbl)
	_content_box.add_child(summary)

	var restart_btn := _make_action_button("🔄 重新开始新局", Color(0.18, 0.56, 0.36))
	restart_btn.custom_minimum_size = Vector2(260.0, 54.0)
	restart_btn.add_theme_font_size_override("font_size", 18)
	restart_btn.pressed.connect(func() -> void:
		visible = false
		restart_requested.emit()
	)
	_footer_box.add_child(restart_btn)


func _close() -> void:
	visible = false
	overlay_closed.emit()


func _make_card_choice_panel(
	card: CardData,
	button_text: String,
	on_click: Callable,
	is_disabled: bool = false,
	card_w: float = 250.0,
	card_h: float = 255.0
) -> Control:
	var elem_col: Color = GameEnums.element_color(card.element)
	var border_col: Color = Color(1.0, 0.84, 0.28) if card.is_engine_card else elem_col
	var bg_col: Color = Color(0.20, 0.17, 0.14) if card.is_engine_card else Color(0.15, 0.18, 0.26)
	var panel := _make_banner(bg_col, border_col)
	panel.custom_minimum_size = Vector2(card_w, card_h)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	panel.add_child(vbox)

	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(0.0, 9.0)
	bar.color = elem_col
	vbox.add_child(bar)

	var meta := Label.new()
	meta.text = "%d费 · %s · %s" % [card.cost, GameEnums.element_name(card.element), GameEnums.card_type_name(card.card_type)]
	meta.add_theme_font_size_override("font_size", 12)
	meta.add_theme_color_override("font_color", elem_col.lightened(0.28))
	vbox.add_child(meta)

	var title := Label.new()
	title.text = card.card_name
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(1.0, 0.92, 0.54) if card.is_engine_card else Color.WHITE)
	vbox.add_child(title)

	var badges: Array[String] = []
	if card.is_engine_card:
		badges.append("[★专属引擎·%s]" % GameEnums.engine_name(card.engine_id))
	if card.hit_count > 1:
		badges.append("[×%d段连击]" % card.hit_count)
	if card.element_gauge_add > 0 and (card.element == GameEnums.Element.WATER or card.element == GameEnums.Element.FIRE):
		badges.append("[+%d%s计数]" % [card.element_gauge_add, GameEnums.element_name(card.element)])
	if card.poison_scale_per_stack > 0:
		badges.append("[毒层×%d核爆]" % card.poison_scale_per_stack)
	if not badges.is_empty():
		var badge_lbl := Label.new()
		badge_lbl.text = " ".join(badges)
		badge_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		badge_lbl.add_theme_font_size_override("font_size", 11)
		badge_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.36) if card.is_engine_card else Color(0.56, 0.92, 1.0))
		vbox.add_child(badge_lbl)

	var desc := Label.new()
	desc.text = card.description
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96))
	vbox.add_child(desc)

	var btn := _make_action_button(button_text, elem_col.darkened(0.25))
	btn.custom_minimum_size = Vector2(0.0, 36.0)
	btn.add_theme_font_size_override("font_size", 13)
	btn.disabled = is_disabled
	btn.pressed.connect(on_click)
	vbox.add_child(btn)

	return panel


func _make_banner(bg_col: Color, border_col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", sb)
	return p


func _make_action_button(text: String, bg_col: Color) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(180.0, 44.0)
	btn.add_theme_font_size_override("font_size", 15)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state_name: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := StyleBoxFlat.new()
		if state_name == "hover":
			sb.bg_color = bg_col.lightened(0.14)
		elif state_name == "pressed":
			sb.bg_color = bg_col.darkened(0.12)
		elif state_name == "disabled":
			sb.bg_color = Color(0.18, 0.19, 0.24)
		else:
			sb.bg_color = bg_col
		sb.border_color = bg_col.lightened(0.35) if state_name != "disabled" else Color(0.30, 0.32, 0.38)
		sb.border_width_left = 2
		sb.border_width_right = 2
		sb.border_width_top = 2
		sb.border_width_bottom = 2
		sb.corner_radius_top_left = 8
		sb.corner_radius_top_right = 8
		sb.corner_radius_bottom_left = 8
		sb.corner_radius_bottom_right = 8
		btn.add_theme_stylebox_override(state_name, sb)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color(0.55, 0.58, 0.64))
	return btn
