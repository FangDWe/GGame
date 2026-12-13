class_name NodeOverlayView
extends Control

signal overlay_closed()
signal restart_requested()

const SHOP_BUY_PRICE: int = 40
const SHOP_REMOVE_PRICE: int = 50
const REST_HEAL_AMOUNT: int = 18

var _run_state: RunState = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _content_box: VBoxContainer = null
var _footer_box: HBoxContainer = null
var _feedback_label: Label = null

var _shop_cards: Array[CardData] = []
var _shop_bought_flags: Array[bool] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.03, 0.04, 0.08, 0.84)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var dialog := PanelContainer.new()
	dialog.custom_minimum_size = Vector2(920.0, 560.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.13, 0.20, 0.98)
	sb.border_color = Color(0.45, 0.62, 0.86)
	sb.border_width_left = 3
	sb.border_width_right = 3
	sb.border_width_top = 3
	sb.border_width_bottom = 3
	sb.corner_radius_top_left = 14
	sb.corner_radius_top_right = 14
	sb.corner_radius_bottom_left = 14
	sb.corner_radius_bottom_right = 14
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	dialog.add_theme_stylebox_override("panel", sb)
	center.add_child(dialog)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 12)
	dialog.add_child(root_vbox)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 26)
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62))
	root_vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.add_theme_font_size_override("font_size", 15)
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


func show_combat_reward(state: RunState, reward_cards: Array[CardData], gold_gained: int, is_elite_weaken: bool) -> void:
	_run_state = state
	_clear_sections()
	visible = true

	_title_label.text = "⚔ 战斗胜利！战利品三选一"
	_subtitle_label.text = "获得金币 +%d（当前金币：%d）。选择 1 张卡牌加入你的卡组，或跳过。" % [gold_gained, state.gold]

	if is_elite_weaken:
		var weaken_panel := _make_banner(Color(0.36, 0.14, 0.42), Color(0.96, 0.62, 1.0))
		var w_lbl := Label.new()
		w_lbl.text = "⚡ 削弱精英已击破！Boss 最大生命与攻击永久下降，且 Boss 战腐化事件已解除！（累计削弱 %d 次）" % state.boss_weakened_count
		w_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		w_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		w_lbl.add_theme_font_size_override("font_size", 16)
		w_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.76))
		weaken_panel.add_child(w_lbl)
		_content_box.add_child(weaken_panel)

	var cards_row := HBoxContainer.new()
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_row.add_theme_constant_override("separation", 18)
	_content_box.add_child(cards_row)

	for card: CardData in reward_cards:
		var c_ref: CardData = card
		var card_widget := _make_card_choice_panel(c_ref, "加入卡组", func() -> void:
			_run_state.add_card(c_ref.duplicate_card())
			_close()
		)
		cards_row.add_child(card_widget)

	var skip_btn := _make_action_button("跳过抓牌，返回地图", Color(0.26, 0.29, 0.38))
	skip_btn.pressed.connect(_close)
	_footer_box.add_child(skip_btn)


func show_rest(state: RunState) -> void:
	_run_state = state
	_clear_sections()
	visible = true

	_title_label.text = "🔥 休息处"
	_subtitle_label.text = "当前血量 %d / %d。你可以选择回血休整，或升级卡组中的 1 张卡牌。" % [state.player_hp, state.player_max_hp]

	var top_actions := HBoxContainer.new()
	top_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	top_actions.add_theme_constant_override("separation", 20)
	_content_box.add_child(top_actions)

	var heal_target: int = mini(state.player_max_hp, state.player_hp + REST_HEAL_AMOUNT)
	var heal_btn := _make_action_button("❤ 营地回血 +%d HP（%d → %d）" % [REST_HEAL_AMOUNT, state.player_hp, heal_target], Color(0.16, 0.46, 0.28))
	heal_btn.custom_minimum_size = Vector2(320.0, 56.0)
	heal_btn.pressed.connect(func() -> void:
		_run_state.heal(REST_HEAL_AMOUNT)
		_close()
	)
	top_actions.add_child(heal_btn)

	var upgradable_indices: Array[int] = []
	for i: int in range(state.deck.size()):
		if not state.deck[i].upgraded:
			upgradable_indices.append(i)

	var rand_upg_btn := _make_action_button("⚒ 随机升级 1 张未升级卡牌", Color(0.46, 0.34, 0.14))
	rand_upg_btn.custom_minimum_size = Vector2(280.0, 56.0)
	rand_upg_btn.disabled = upgradable_indices.is_empty()
	rand_upg_btn.pressed.connect(func() -> void:
		if not upgradable_indices.is_empty():
			var pick: int = upgradable_indices[randi() % upgradable_indices.size()]
			_run_state.deck[pick].upgrade()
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

	if upgradable_indices.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "当前卡组已全部升级！"
		empty_lbl.add_theme_font_size_override("font_size", 15)
		grid.add_child(empty_lbl)
	else:
		for idx: int in upgradable_indices:
			var c: CardData = state.deck[idx]
			var captured_idx: int = idx
			var btn := _make_action_button("%s (%d费·%s)\n%s" % [c.card_name, c.cost, GameEnums.element_name(c.element), c.description], Color(0.20, 0.24, 0.34))
			btn.custom_minimum_size = Vector2(265.0, 74.0)
			btn.add_theme_font_size_override("font_size", 12)
			btn.pressed.connect(func() -> void:
				_run_state.deck[captured_idx].upgrade()
				_close()
			)
			grid.add_child(btn)

	var leave_btn := _make_action_button("直接离开", Color(0.26, 0.29, 0.38))
	leave_btn.pressed.connect(_close)
	_footer_box.add_child(leave_btn)


func show_shop(state: RunState) -> void:
	_run_state = state
	_shop_cards = ContentDB.get_random_reward_cards(3)
	_shop_bought_flags = [false, false, false]
	visible = true
	_render_shop_content("")


func _render_shop_content(feedback_msg: String) -> void:
	_clear_sections()
	_title_label.text = "🪙 黑市商店"
	_subtitle_label.text = "当前金币：%d ｜ 花费 %d 金币买牌，或花费 %d 金币精简删除 1 张卡组中的卡牌。" % [
		_run_state.gold,
		SHOP_BUY_PRICE,
		SHOP_REMOVE_PRICE,
	]
	_feedback_label.text = feedback_msg

	# 买牌区
	var buy_header := HBoxContainer.new()
	buy_header.add_theme_constant_override("separation", 14)
	_content_box.add_child(buy_header)

	var buy_lbl := Label.new()
	buy_lbl.text = "上架卡牌（每张 %d 金币）：" % SHOP_BUY_PRICE
	buy_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy_lbl.add_theme_font_size_override("font_size", 15)
	buy_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.38))
	buy_header.add_child(buy_lbl)

	var random_buy_btn := _make_action_button("🎲 花 %d 金币买随机卡" % SHOP_BUY_PRICE, Color(0.46, 0.34, 0.14))
	random_buy_btn.disabled = _run_state.gold < SHOP_BUY_PRICE
	random_buy_btn.pressed.connect(func() -> void:
		if _run_state.gold < SHOP_BUY_PRICE:
			return
		var rand_cards: Array[CardData] = ContentDB.get_random_reward_cards(1)
		if rand_cards.is_empty():
			return
		_run_state.gold -= SHOP_BUY_PRICE
		var picked: CardData = rand_cards[0].duplicate_card()
		_run_state.add_card(picked)
		_render_shop_content("已花费 %d 金币购买随机卡：【%s】！" % [SHOP_BUY_PRICE, picked.card_name])
	)
	buy_header.add_child(random_buy_btn)

	var cards_row := HBoxContainer.new()
	cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cards_row.add_theme_constant_override("separation", 16)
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
			_render_shop_content("已购买【%s】并加入卡组！" % _shop_cards[captured_i].card_name)
		, not can_buy)
		cards_row.add_child(w)

	# 删牌区
	var sep := HSeparator.new()
	_content_box.add_child(sep)

	var rem_lbl := Label.new()
	rem_lbl.text = "删牌服务（每次 %d 金币，点击下方卡牌立刻移除，当前卡组共 %d 张）：" % [SHOP_REMOVE_PRICE, _run_state.deck.size()]
	rem_lbl.add_theme_font_size_override("font_size", 15)
	rem_lbl.add_theme_color_override("font_color", Color(1.0, 0.56, 0.58))
	_content_box.add_child(rem_lbl)

	var deck_flow := HFlowContainer.new()
	deck_flow.add_theme_constant_override("h_separation", 8)
	deck_flow.add_theme_constant_override("v_separation", 8)
	_content_box.add_child(deck_flow)

	var can_remove: bool = (_run_state.gold >= SHOP_REMOVE_PRICE and _run_state.deck.size() > 1)
	for i: int in range(_run_state.deck.size()):
		var c: CardData = _run_state.deck[i]
		var captured_idx: int = i
		var del_btn := _make_action_button("✕ %s (%d费)" % [c.card_name, c.cost], Color(0.36, 0.16, 0.20))
		del_btn.custom_minimum_size = Vector2(158.0, 36.0)
		del_btn.add_theme_font_size_override("font_size", 12)
		del_btn.disabled = not can_remove
		del_btn.pressed.connect(func() -> void:
			if _run_state.gold < SHOP_REMOVE_PRICE or _run_state.deck.size() <= 1:
				return
			var removed_name: String = _run_state.deck[captured_idx].card_name
			_run_state.gold -= SHOP_REMOVE_PRICE
			_run_state.remove_card_at(captured_idx)
			_render_shop_content("已花费 %d 金币删除卡牌：【%s】！" % [SHOP_REMOVE_PRICE, removed_name])
		)
		deck_flow.add_child(del_btn)

	var leave_btn := _make_action_button("离开商店，返回地图", Color(0.24, 0.34, 0.48))
	leave_btn.pressed.connect(_close)
	_footer_box.add_child(leave_btn)


func show_treasure(state: RunState) -> void:
	_run_state = state
	_clear_sections()
	visible = true

	_title_label.text = "💎 发现古老宝箱！"
	var relic: Dictionary = ContentDB.get_random_relic(state.get_owned_relic_ids())

	if relic.is_empty():
		var bonus_gold: int = 60
		state.gold += bonus_gold
		_subtitle_label.text = "你已收集全部遗物！宝箱化作 +%d 金币（当前金币：%d）。" % [bonus_gold, state.gold]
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
		_subtitle_label.text = "可尝试绕路商店/篝火发育，或先击杀【削弱精英】再挑战 Boss！"

	var summary := _make_banner(Color(0.14, 0.17, 0.25), Color(0.42, 0.52, 0.72))
	var s_lbl := Label.new()
	s_lbl.text = (
		"本局结算数据：\n"
		+ "• 一笔画经过节点数：%d\n"
		+ "• 击破削弱精英次数：%d 次\n"
		+ "• 剩余生命值：%d / %d\n"
		+ "• 最终卡组规模：%d 张\n"
		+ "• 持有遗物数量：%d 个\n"
		+ "• 剩余金币：%d"
	) % [
		visited_count,
		state.boss_weakened_count,
		state.player_hp,
		state.player_max_hp,
		state.deck.size(),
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


func _make_card_choice_panel(card: CardData, button_text: String, on_click: Callable, is_disabled: bool = false) -> Control:
	var elem_col: Color = GameEnums.element_color(card.element)
	var panel := _make_banner(Color(0.15, 0.18, 0.26), elem_col)
	panel.custom_minimum_size = Vector2(236.0, 240.0)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(0.0, 10.0)
	bar.color = elem_col
	vbox.add_child(bar)

	var meta := Label.new()
	meta.text = "%d费 · %s · %s" % [card.cost, GameEnums.element_name(card.element), GameEnums.card_type_name(card.card_type)]
	meta.add_theme_font_size_override("font_size", 13)
	meta.add_theme_color_override("font_color", elem_col.lightened(0.28))
	vbox.add_child(meta)

	var title := Label.new()
	title.text = card.card_name
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(title)

	var desc := Label.new()
	desc.text = card.description
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 13)
	desc.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96))
	vbox.add_child(desc)

	var btn := _make_action_button(button_text, elem_col.darkened(0.25))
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
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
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
