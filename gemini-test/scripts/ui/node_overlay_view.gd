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

# 商店状态（公开变量便于自动化验收检查）
var _shop_cards: Array[CardData] = []
var _shop_bought_flags: Array[bool] = []
var _shop_regular_relics: Array[Dictionary] = []
var _shop_regular_bought_flags: Array[bool] = []
var _shop_core_relics: Array[Dictionary] = []
var _shop_core_relic_bought_id: String = ""
var _shop_refresh_cost: int = SHOP_REFRESH_BASE_COST

# 宝箱待选遗物（支持跳过/不拿）
var _pending_treasure_relic: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.03, 0.04, 0.08, 0.88)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var dialog := PanelContainer.new()
	dialog.custom_minimum_size = Vector2(1140.0, 660.0)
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
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	dialog.add_theme_stylebox_override("panel", sb)
	center.add_child(dialog)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 8)
	dialog.add_child(root_vbox)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 24)
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62))
	root_vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_label.add_theme_font_size_override("font_size", 13)
	_subtitle_label.add_theme_color_override("font_color", Color(0.84, 0.90, 0.98))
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
	_feedback_label.add_theme_color_override("font_color", Color(0.45, 0.96, 0.72))
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62))


# 1. 开局 4 选 1 属性核心遗物
func show_starting_relic_select(state: RunState) -> void:
	_run_state = state
	_clear_sections()
	visible = true

	_title_label.text = "✨ 选择起始属性核心遗物（4 选 1）"
	_subtitle_label.text = "选定你的初始流派核心并默认装备！后续可在商店收集更多核心遗物，并于大地图【牌库与核心】整备界面自由切换单装备生效。"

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
		card.custom_minimum_size = Vector2(246.0, 340.0)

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
		var pick_btn := _make_action_button("选择并装备此核心", elem_col.darkened(0.22))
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


# 2. 自由编辑大小牌库 + 出战属性核心遗物单装备切换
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

	_title_label.text = "🃏 牌库与核心整备（大牌库 %d / 小牌库 %d · 核心单装备）" % [large_cap, small_cap]
	_subtitle_label.text = (
		"当前规格：【%s（上限 %d 张）】 ｜ 已编入出战：%d / %d ｜ 收藏池总数：%d 张（至少出战 %d 张）"
		+ " ｜ 每回合能量：%d · 抽牌：%d"
	) % [
		"大牌库" if is_large else "小牌库",
		eff_limit,
		active_count,
		eff_limit,
		_run_state.collection.size(),
		min_size,
		_run_state.get_effective_max_energy(),
		_run_state.get_effective_turn_draw(),
	]
	_feedback_label.text = feedback_msg

	# 顶部区块：出战属性核心遗物切换栏（多收集 · 进战单装备）
	var core_section := _make_banner(Color(0.13, 0.16, 0.24), Color(0.42, 0.72, 0.96))
	_content_box.add_child(core_section)

	var core_vbox := VBoxContainer.new()
	core_vbox.add_theme_constant_override("separation", 6)
	core_section.add_child(core_vbox)

	var core_head := HBoxContainer.new()
	core_vbox.add_child(core_head)

	var core_title := Label.new()
	core_title.text = "💎 出战属性核心遗物切换（可多收集，进入战斗仅当前装备的 1 个生效）："
	core_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	core_title.add_theme_font_size_override("font_size", 14)
	core_title.add_theme_color_override("font_color", Color(0.62, 0.94, 1.0))
	core_head.add_child(core_title)

	var energy_relic: Dictionary = _run_state.get_equipped_energy_relic()
	var energy_lbl := Label.new()
	if energy_relic.is_empty():
		energy_lbl.text = "⚡ 当前能量遗物：无"
		energy_lbl.add_theme_color_override("font_color", Color(0.66, 0.72, 0.82))
	else:
		energy_lbl.text = "⚡ 当前能量遗物：%s（%s）" % [str(energy_relic.get("name", "")), str(energy_relic.get("description", ""))]
		energy_lbl.add_theme_color_override("font_color", Color(1.0, 0.80, 0.36))
	energy_lbl.add_theme_font_size_override("font_size", 12)
	core_head.add_child(energy_lbl)

	var core_row := HBoxContainer.new()
	core_row.add_theme_constant_override("separation", 10)
	core_vbox.add_child(core_row)

	var owned_cores: Array[Dictionary] = _run_state.get_owned_core_relics()
	if owned_cores.is_empty():
		var no_core := Label.new()
		no_core.text = "尚未拥有属性核心遗物。"
		core_row.add_child(no_core)
	else:
		for relic: Dictionary in owned_cores:
			var rid: String = str(relic.get("id", ""))
			var rname: String = str(relic.get("name", ""))
			var rdesc: String = str(relic.get("description", ""))
			var elem: int = int(relic.get("element", GameEnums.Element.NONE))
			var elem_col: Color = GameEnums.element_color(elem)
			var is_equipped: bool = (rid == _run_state.equipped_core_relic_id)

			var captured_rid: String = rid
			var captured_name: String = rname
			var btn := _make_action_button(
				"%s %s\n%s" % ["✅ [已装备]" if is_equipped else "切换装备", rname, rdesc],
				elem_col.darkened(0.18) if is_equipped else Color(0.18, 0.21, 0.29)
			)
			btn.custom_minimum_size = Vector2(246.0, 58.0)
			btn.add_theme_font_size_override("font_size", 12)
			btn.disabled = is_equipped
			btn.pressed.connect(func() -> void:
				if _run_state.equip_core_relic(captured_rid):
					_render_deck_editor("已切换当前出战属性核心为：【%s】！" % captured_name)
			)
			core_row.add_child(btn)

	# 规格切换栏
	var mode_row := HBoxContainer.new()
	mode_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mode_row.add_theme_constant_override("separation", 18)
	_content_box.add_child(mode_row)

	var large_btn := _make_action_button(
		"📦 大牌库（%d 张上限）%s" % [large_cap, " [当前]" if is_large else ""],
		Color(0.18, 0.48, 0.68) if is_large else Color(0.22, 0.25, 0.34)
	)
	large_btn.custom_minimum_size = Vector2(280.0, 42.0)
	large_btn.pressed.connect(func() -> void:
		_run_state.set_deck_size_mode(RunState.DECK_SIZE_LARGE)
		_render_deck_editor("已切换为【%d 张大牌库】模式，可点击下方收藏卡牌自由编入！" % _run_state.get_effective_deck_limit())
	)
	mode_row.add_child(large_btn)

	var small_btn := _make_action_button(
		"⚡ 小牌库（%d 张上限）%s" % [small_cap, " [当前]" if not is_large else ""],
		Color(0.62, 0.36, 0.14) if not is_large else Color(0.22, 0.25, 0.34)
	)
	small_btn.custom_minimum_size = Vector2(280.0, 42.0)
	small_btn.pressed.connect(func() -> void:
		_run_state.set_deck_size_mode(RunState.DECK_SIZE_SMALL)
		_render_deck_editor("已切换为【%d 张小牌库】模式，超出上限的卡牌已退回收藏备用！" % _run_state.get_effective_deck_limit())
	)
	mode_row.add_child(small_btn)

	# 收藏池卡牌网格（4 列整齐排列）
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_content_box.add_child(grid)

	for card: CardData in _run_state.collection:
		var is_active: bool = _run_state.is_card_active(card.uid)
		var elem_col: Color = GameEnums.element_color(card.element)
		var border_col: Color = Color(0.26, 0.96, 0.68) if is_active else Color(0.32, 0.35, 0.44)
		var bg_col: Color = Color(0.14, 0.22, 0.22) if is_active else Color(0.11, 0.12, 0.17)
		var item_panel := _make_banner(bg_col, border_col)
		item_panel.custom_minimum_size = Vector2(256.0, 146.0)

		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		item_panel.add_child(v)

		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(0.0, 6.0)
		bar.color = elem_col
		v.add_child(bar)

		var top_row := HBoxContainer.new()
		v.add_child(top_row)

		var title_lbl := Label.new()
		title_lbl.text = "%s (%d费)" % [card.card_name, card.cost]
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.add_theme_font_size_override("font_size", 13)
		title_lbl.add_theme_color_override("font_color", Color.WHITE if is_active else Color(0.70, 0.74, 0.82))
		top_row.add_child(title_lbl)

		var state_lbl := Label.new()
		state_lbl.text = "✅出战" if is_active else "⬜备用"
		state_lbl.add_theme_font_size_override("font_size", 12)
		state_lbl.add_theme_color_override("font_color", Color(0.36, 0.98, 0.74) if is_active else Color(0.58, 0.62, 0.70))
		top_row.add_child(state_lbl)

		var badge_str: String = _build_card_badges_text(card)
		if not badge_str.is_empty():
			var b_lbl := Label.new()
			b_lbl.text = badge_str
			b_lbl.add_theme_font_size_override("font_size", 10)
			b_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.36) if (card.is_unique or card.is_engine_card) else Color(0.56, 0.92, 1.0))
			v.add_child(b_lbl)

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
		toggle_btn.custom_minimum_size = Vector2(0.0, 26.0)
		toggle_btn.add_theme_font_size_override("font_size", 12)
		toggle_btn.pressed.connect(func() -> void:
			var ok: bool = _run_state.toggle_card_in_deck(captured_uid)
			if ok:
				var action_str: String = "已将【%s】移回收藏备用" if was_active else "已将【%s】编入出战牌库"
				_render_deck_editor(action_str % captured_name)
			else:
				if not was_active:
					_render_deck_editor("⚠ 已达当前牌库上限（%d 张），请先移出 1 张牌或切换大牌库！" % _run_state.get_effective_deck_limit())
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

	var confirm_btn := _make_action_button("确认整备，返回地图", Color(0.18, 0.54, 0.38))
	confirm_btn.custom_minimum_size = Vector2(240.0, 44.0)
	confirm_btn.disabled = not can_confirm
	confirm_btn.pressed.connect(_close)
	_footer_box.add_child(confirm_btn)


# 3. 战斗胜利三选一抓牌
func show_combat_reward(state: RunState, reward_cards: Array[CardData], gold_gained: int, is_elite_weaken: bool) -> void:
	_run_state = state
	_clear_sections()
	visible = true

	_title_label.text = "⚔ 战斗胜利！战利品三选一"
	var drop_tip: String = "（削弱精英掉落：属性专属引擎卡概率大幅提升，已自动过滤已拥有的【唯一】卡！）" if is_elite_weaken else "（已自动过滤已拥有的【唯一】卡）"
	_subtitle_label.text = "获得金币 +%d（当前金币：%d）。选择 1 张卡牌收入收藏池（未满上限自动出战）%s" % [
		gold_gained,
		state.gold,
		drop_tip,
	]

	if is_elite_weaken:
		var weaken_panel := _make_banner(Color(0.36, 0.14, 0.42), Color(0.96, 0.62, 1.0))
		var w_lbl := Label.new()
		w_lbl.text = "⚡ 削弱精英已击破！Boss 最大生命与攻击永久下降，召唤随从变弱且解除腐化事件！（累计削弱 %d 次）" % state.boss_weakened_count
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
	heal_btn.custom_minimum_size = Vector2(320.0, 52.0)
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
	rand_upg_btn.custom_minimum_size = Vector2(280.0, 52.0)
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

	var grid := GridContainer.new()
	grid.columns = 3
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
			btn.custom_minimum_size = Vector2(342.0, 74.0)
			btn.add_theme_font_size_override("font_size", 12)
			btn.pressed.connect(func() -> void:
				captured_card.upgrade()
				_close()
			)
			grid.add_child(btn)

	var leave_btn := _make_action_button("直接离开", Color(0.26, 0.29, 0.38))
	leave_btn.pressed.connect(_close)
	_footer_box.add_child(leave_btn)


# 5. 商店 v3.0：8 张卡牌（4×2）+ 2 个普通/能量遗物 + 最多 2 个核心遗物（单店限购 1）+ 无限递增刷新（25→40→55...）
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
	_render_shop_content("已花费 %d 金币刷新商店（重抽 8 张卡牌 + 2 个普通/能量遗物）！下次刷新需 %d 金币。" % [spent, _shop_refresh_cost])
	return true


func _render_shop_content(feedback_msg: String) -> void:
	_clear_sections()
	_title_label.text = "🪙 黑市商店（8 展位卡牌 · 双遗物专柜 · 无限递增刷新）"
	_subtitle_label.text = "当前金币：%d ｜ 商店无删牌，可随时回地图【牌库与核心】自由切换 20/15 牌库与出战核心！" % _run_state.gold
	_feedback_label.text = feedback_msg

	# 顶部刷新工具栏
	var refresh_bar := HBoxContainer.new()
	refresh_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	refresh_bar.add_theme_constant_override("separation", 18)
	_content_box.add_child(refresh_bar)

	var gold_pill := Label.new()
	gold_pill.text = "💰 当前持有金币：%d" % _run_state.gold
	gold_pill.add_theme_font_size_override("font_size", 16)
	gold_pill.add_theme_color_override("font_color", Color(1.0, 0.86, 0.34))
	refresh_bar.add_child(gold_pill)

	var refresh_btn := _make_action_button(
		"🔄 刷新商店（%d 金币 · 下次 +%d）" % [_shop_refresh_cost, SHOP_REFRESH_COST_STEP],
		Color(0.18, 0.44, 0.68)
	)
	refresh_btn.name = "ShopRefreshButton"
	refresh_btn.custom_minimum_size = Vector2(300.0, 40.0)
	refresh_btn.add_theme_font_size_override("font_size", 14)
	refresh_btn.disabled = _run_state.gold < _shop_refresh_cost
	refresh_btn.pressed.connect(func() -> void: refresh_shop())
	refresh_bar.add_child(refresh_btn)

	# 遗物双专柜（左：属性核心遗物单店限购 1；右：普通/能量遗物 2 个）
	var relics_hbox := HBoxContainer.new()
	relics_hbox.add_theme_constant_override("separation", 14)
	_content_box.add_child(relics_hbox)

	# 左专柜：属性核心遗物
	var core_box := _make_banner(Color(0.12, 0.15, 0.22), Color(0.42, 0.72, 0.96))
	core_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	relics_hbox.add_child(core_box)

	var core_v := VBoxContainer.new()
	core_v.add_theme_constant_override("separation", 6)
	core_box.add_child(core_v)

	var core_hdr := Label.new()
	core_hdr.text = "💎 属性核心遗物（单店限购 1 个 · %d 金币）" % SHOP_CORE_RELIC_PRICE
	core_hdr.add_theme_font_size_override("font_size", 14)
	core_hdr.add_theme_color_override("font_color", Color(0.60, 0.94, 1.0))
	core_v.add_child(core_hdr)

	if _shop_core_relics.is_empty():
		var done_lbl := Label.new()
		done_lbl.text = "🏆 已集齐全部 4 种属性核心遗物！"
		done_lbl.add_theme_font_size_override("font_size", 14)
		done_lbl.add_theme_color_override("font_color", Color(0.55, 0.96, 0.72))
		core_v.add_child(done_lbl)
	else:
		var core_row := HBoxContainer.new()
		core_row.add_theme_constant_override("separation", 8)
		core_v.add_child(core_row)
		var any_core_bought: bool = not _shop_core_relic_bought_id.is_empty()
		for relic: Dictionary in _shop_core_relics:
			var r_id: String = str(relic.get("id", ""))
			var r_name: String = str(relic.get("name", "核心遗物"))
			var elem: int = int(relic.get("element", GameEnums.Element.NONE))
			var elem_col: Color = GameEnums.element_color(elem)
			var is_this_bought: bool = (r_id == _shop_core_relic_bought_id)
			var locked_by_limit: bool = any_core_bought and not is_this_bought
			var can_buy: bool = (not any_core_bought) and (_run_state.gold >= SHOP_CORE_RELIC_PRICE)

			var rp := _make_banner(
				Color(0.15, 0.19, 0.27) if not locked_by_limit else Color(0.11, 0.12, 0.16),
				elem_col if not locked_by_limit else Color(0.32, 0.34, 0.40)
			)
			rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rp.custom_minimum_size = Vector2(236.0, 122.0)

			var rv := VBoxContainer.new()
			rv.add_theme_constant_override("separation", 4)
			rp.add_child(rv)

			var r_head := Label.new()
			r_head.text = "✨ %s" % r_name
			r_head.add_theme_font_size_override("font_size", 15)
			r_head.add_theme_color_override("font_color", Color(1.0, 0.90, 0.45) if not locked_by_limit else Color(0.58, 0.62, 0.68))
			rv.add_child(r_head)

			var r_desc := Label.new()
			r_desc.text = str(relic.get("description", ""))
			r_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
			r_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			r_desc.add_theme_font_size_override("font_size", 11)
			r_desc.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98) if not locked_by_limit else Color(0.55, 0.58, 0.64))
			rv.add_child(r_desc)

			var btn_txt: String = "购买（%d 金币）" % SHOP_CORE_RELIC_PRICE
			if is_this_bought:
				btn_txt = "✅ 已购买"
			elif locked_by_limit:
				btn_txt = "🔒 本店限购 1 个"
			elif _run_state.gold < SHOP_CORE_RELIC_PRICE:
				btn_txt = "金币不足 (%d)" % SHOP_CORE_RELIC_PRICE

			var captured_relic: Dictionary = relic.duplicate(true)
			var buy_r_btn := _make_action_button(btn_txt, elem_col.darkened(0.24))
			buy_r_btn.custom_minimum_size = Vector2(0.0, 30.0)
			buy_r_btn.add_theme_font_size_override("font_size", 12)
			buy_r_btn.disabled = not can_buy
			buy_r_btn.pressed.connect(func() -> void:
				if not _shop_core_relic_bought_id.is_empty() or _run_state.gold < SHOP_CORE_RELIC_PRICE:
					return
				_run_state.gold -= SHOP_CORE_RELIC_PRICE
				_run_state.add_relic(captured_relic)
				_shop_core_relic_bought_id = str(captured_relic.get("id", ""))
				_render_shop_content("已购买核心遗物【%s】！回地图【牌库与核心】可切换装备；本店核心限购 1 个已锁定。" % str(captured_relic.get("name", "")))
			)
			rv.add_child(buy_r_btn)
			core_row.add_child(rp)

	# 右专柜：普通 / 能量遗物（2 个，可随商店刷新）
	var reg_box := _make_banner(Color(0.14, 0.13, 0.21), Color(0.86, 0.62, 0.34))
	reg_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	relics_hbox.add_child(reg_box)

	var reg_v := VBoxContainer.new()
	reg_v.add_theme_constant_override("separation", 6)
	reg_box.add_child(reg_v)

	var reg_hdr := Label.new()
	reg_hdr.text = "🎁 普通 / 能量遗物专柜（随刷新重抽 · 常规 %d / 能量 %d 金币）" % [SHOP_REGULAR_RELIC_PRICE, SHOP_ENERGY_RELIC_PRICE]
	reg_hdr.add_theme_font_size_override("font_size", 14)
	reg_hdr.add_theme_color_override("font_color", Color(1.0, 0.84, 0.46))
	reg_v.add_child(reg_hdr)

	if _shop_regular_relics.is_empty():
		var empty_reg := Label.new()
		empty_reg.text = "已收集全部普通与能量遗物！"
		empty_reg.add_theme_font_size_override("font_size", 14)
		reg_v.add_child(empty_reg)
	else:
		var reg_row := HBoxContainer.new()
		reg_row.add_theme_constant_override("separation", 8)
		reg_v.add_child(reg_row)

		for i: int in range(_shop_regular_relics.size()):
			var relic: Dictionary = _shop_regular_relics[i]
			var is_energy: bool = bool(relic.get("is_energy_relic", false))
			var price: int = SHOP_ENERGY_RELIC_PRICE if is_energy else SHOP_REGULAR_RELIC_PRICE
			var bought: bool = _shop_regular_bought_flags[i]
			var can_buy: bool = (not bought) and (_run_state.gold >= price)

			var rp := _make_banner(
				Color(0.24, 0.14, 0.24) if is_energy else Color(0.15, 0.18, 0.24),
				Color(1.0, 0.54, 0.28) if is_energy else Color(0.55, 0.72, 0.88)
			)
			rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rp.custom_minimum_size = Vector2(236.0, 122.0)

			var rv := VBoxContainer.new()
			rv.add_theme_constant_override("separation", 3)
			rp.add_child(rv)

			var r_head := Label.new()
			r_head.text = ("%s %s" % ["⚡[能量遗物]" if is_energy else "🎁", str(relic.get("name", "遗物"))])
			r_head.add_theme_font_size_override("font_size", 14)
			r_head.add_theme_color_override("font_color", Color(1.0, 0.78, 0.34) if is_energy else Color(0.92, 0.96, 1.0))
			rv.add_child(r_head)

			if is_energy:
				var warn_lbl := Label.new()
				warn_lbl.text = "⚠ 互斥替换：买新能量遗物将丢弃上一个"
				warn_lbl.add_theme_font_size_override("font_size", 10)
				warn_lbl.add_theme_color_override("font_color", Color(1.0, 0.56, 0.46))
				rv.add_child(warn_lbl)

			var r_desc := Label.new()
			r_desc.text = str(relic.get("description", ""))
			r_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
			r_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			r_desc.add_theme_font_size_override("font_size", 11)
			r_desc.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96))
			rv.add_child(r_desc)

			var btn_txt: String = "✅ 已购买" if bought else (("购买（%d 金币）" % price) if can_buy else ("金币不足 (%d)" % price))
			var captured_idx: int = i
			var captured_price: int = price
			var captured_relic: Dictionary = relic.duplicate(true)
			var buy_btn := _make_action_button(btn_txt, Color(0.62, 0.30, 0.16) if is_energy else Color(0.22, 0.42, 0.56))
			buy_btn.custom_minimum_size = Vector2(0.0, 30.0)
			buy_btn.add_theme_font_size_override("font_size", 12)
			buy_btn.disabled = not can_buy
			buy_btn.pressed.connect(func() -> void:
				if _shop_regular_bought_flags[captured_idx] or _run_state.gold < captured_price:
					return
				_run_state.gold -= captured_price
				_shop_regular_bought_flags[captured_idx] = true
				_run_state.add_relic(captured_relic)
				var extra_note: String = "（旧能量遗物已自动替换并撤销副作用）" if bool(captured_relic.get("is_energy_relic", false)) else ""
				_render_shop_content("已购买遗物【%s】%s！" % [str(captured_relic.get("name", "")), extra_note])
			)
			rv.add_child(buy_btn)
			reg_row.add_child(rp)

	# 8 张精选卡牌区（4 × 2 网格，确保每张卡完整不裁切）
	var buy_lbl := Label.new()
	buy_lbl.text = "🃏 精选卡牌展位（共 %d 张 · 每张 %d 金币 · 已过滤已拥有【唯一】卡）：" % [_shop_cards.size(), SHOP_BUY_PRICE]
	buy_lbl.add_theme_font_size_override("font_size", 14)
	buy_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.38))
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
				_run_state.get_effective_deck_limit(),
			])
		, not can_buy, 256.0, 206.0)
		cards_grid.add_child(w)

	var leave_btn := _make_action_button("离开商店，返回地图", Color(0.24, 0.34, 0.48))
	leave_btn.pressed.connect(_close)
	_footer_box.add_child(leave_btn)


# 6. 宝箱 v3.0：预览遗物 + 【拿取此遗物】与【跳过 / 不拿】双按钮
func show_treasure(state: RunState) -> void:
	_run_state = state
	_clear_sections()
	visible = true

	_title_label.text = "💎 发现古老宝箱！"
	_pending_treasure_relic = ContentDB.get_random_relic(state.get_owned_relic_ids())

	if _pending_treasure_relic.is_empty():
		var bonus_gold: int = 60
		state.gold += bonus_gold
		_subtitle_label.text = "你已收集全部宝箱遗物！宝箱化作 +%d 金币（当前金币：%d）。" % [bonus_gold, state.gold]
		var ok_btn := _make_action_button("收下金币，返回地图", Color(0.18, 0.48, 0.66))
		ok_btn.pressed.connect(_close)
		_footer_box.add_child(ok_btn)
		return

	var is_energy: bool = bool(_pending_treasure_relic.get("is_energy_relic", false))
	_subtitle_label.text = "宝箱中发现以下遗物，你可以自由选择【拿取】或【跳过 / 不拿】！"

	var banner := _make_banner(
		Color(0.26, 0.14, 0.24) if is_energy else Color(0.14, 0.26, 0.42),
		Color(1.0, 0.58, 0.28) if is_energy else Color(0.42, 0.88, 1.0)
	)
	banner.custom_minimum_size = Vector2(640.0, 220.0)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 10)
	banner.add_child(v)

	var kind_lbl := Label.new()
	kind_lbl.text = "⚡ 能量代价遗物（互斥替换）" if is_energy else "✨ 全局被动遗物"
	kind_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kind_lbl.add_theme_font_size_override("font_size", 14)
	kind_lbl.add_theme_color_override("font_color", Color(1.0, 0.64, 0.36) if is_energy else Color(0.55, 0.92, 1.0))
	v.add_child(kind_lbl)

	var name_lbl := Label.new()
	name_lbl.text = "✨ %s" % str(_pending_treasure_relic.get("name", "神秘遗物"))
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 24)
	name_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.36))
	v.add_child(name_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = str(_pending_treasure_relic.get("description", ""))
	desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override("font_size", 16)
	desc_lbl.add_theme_color_override("font_color", Color(0.90, 0.96, 1.0))
	v.add_child(desc_lbl)

	if is_energy:
		var old_energy: Dictionary = state.get_equipped_energy_relic()
		var warn_txt: String = "⚠ 提示：能量遗物附带负面代价！如不想承受代价可点击下方【跳过 / 不拿】。"
		if not old_energy.is_empty():
			warn_txt = "⚠ 互斥警告：你当前持有能量遗物【%s】，拿取此遗物将自动丢弃旧遗物并撤销其副作用！" % str(old_energy.get("name", ""))
		var warn_lbl := Label.new()
		warn_lbl.text = warn_txt
		warn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		warn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		warn_lbl.add_theme_font_size_override("font_size", 13)
		warn_lbl.add_theme_color_override("font_color", Color(1.0, 0.56, 0.48))
		v.add_child(warn_lbl)

	var center_box := CenterContainer.new()
	center_box.add_child(banner)
	_content_box.add_child(center_box)

	var take_btn := _make_action_button("✨ 拿取此遗物", Color(0.18, 0.52, 0.36))
	take_btn.name = "TreasureTakeButton"
	take_btn.custom_minimum_size = Vector2(220.0, 48.0)
	take_btn.pressed.connect(func() -> void:
		if not _pending_treasure_relic.is_empty():
			_run_state.add_relic(_pending_treasure_relic)
			_pending_treasure_relic = {}
		_close()
	)
	_footer_box.add_child(take_btn)

	var skip_btn := _make_action_button("🚫 跳过 / 不拿", Color(0.32, 0.28, 0.36))
	skip_btn.name = "TreasureSkipButton"
	skip_btn.custom_minimum_size = Vector2(200.0, 48.0)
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
		_title_label.text = "🏆 胜利通关！你击败了关底 Boss！"
		_title_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.30))
		_subtitle_label.text = "恭喜完成本次网状一笔画远征！"
	else:
		_title_label.text = "💀 探索失败！你在战斗中倒下了"
		_title_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.46))
		_subtitle_label.text = "可尝试逛商店刷新补齐唯一引擎卡与遗物、切小牌库提纯，或先击杀【削弱精英】！"

	var summary := _make_banner(Color(0.14, 0.17, 0.25), Color(0.42, 0.52, 0.72))
	var s_lbl := Label.new()
	s_lbl.text = (
		"本局结算数据：\n"
		+ "• 一笔画经过节点数：%d\n"
		+ "• 击破削弱精英次数：%d 次\n"
		+ "• 剩余生命值：%d / %d\n"
		+ "• 出战牌库 / 收藏池：%d 张（上限 %d） / %d 张收藏\n"
		+ "• 持有遗物数量：%d 个\n"
		+ "• 剩余金币：%d"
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


func _build_card_badges_text(card: CardData) -> String:
	var badges: Array[String] = []
	if card.is_unique:
		badges.append("[唯一]")
	if card.is_opener:
		badges.append("[先机]")
	if card.is_engine_card:
		badges.append("[★%s]" % GameEnums.engine_name(card.engine_id))
	if card.hit_count > 1:
		badges.append("[×%d段]" % card.hit_count)
	if card.element_gauge_add > 0 and (card.element == GameEnums.Element.WATER or card.element == GameEnums.Element.FIRE):
		badges.append("[+%d%s]" % [card.element_gauge_add, GameEnums.element_name(card.element)])
	if card.poison_scale_per_stack > 0:
		badges.append("[毒×%d]" % card.poison_scale_per_stack)
	if card.burn_scale_damage > 0 or card.burn_scale_block > 0:
		badges.append("[燃伤+燃甲]")
	if card.double_burn_and_fire_turn:
		badges.append("[火燃×2]")
	if card.double_next_attack:
		badges.append("[下次攻×2]")
	if card.flat_damage_reduction_turn > 0:
		badges.append("[受击-%d]" % card.flat_damage_reduction_turn)
	if card.refund_on_bleed:
		badges.append("[流血退费]")
	return " ".join(badges)


func _make_card_choice_panel(
	card: CardData,
	button_text: String,
	on_click: Callable,
	is_disabled: bool = false,
	card_w: float = 250.0,
	card_h: float = 250.0
) -> Control:
	var elem_col: Color = GameEnums.element_color(card.element)
	var border_col: Color = Color(1.0, 0.84, 0.28) if (card.is_engine_card or card.is_unique) else elem_col
	var bg_col: Color = Color(0.20, 0.17, 0.14) if (card.is_engine_card or card.is_unique) else Color(0.15, 0.18, 0.26)
	var panel := _make_banner(bg_col, border_col)
	panel.custom_minimum_size = Vector2(card_w, card_h)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(vbox)

	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(0.0, 8.0)
	bar.color = elem_col
	vbox.add_child(bar)

	var meta := Label.new()
	meta.text = "%d费 · %s · %s" % [card.cost, GameEnums.element_name(card.element), GameEnums.card_type_name(card.card_type)]
	meta.add_theme_font_size_override("font_size", 11)
	meta.add_theme_color_override("font_color", elem_col.lightened(0.28))
	vbox.add_child(meta)

	var title := Label.new()
	title.text = card.card_name
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(1.0, 0.92, 0.54) if (card.is_engine_card or card.is_unique) else Color.WHITE)
	vbox.add_child(title)

	var badge_str: String = _build_card_badges_text(card)
	if not badge_str.is_empty():
		var badge_lbl := Label.new()
		badge_lbl.text = badge_str
		badge_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		badge_lbl.add_theme_font_size_override("font_size", 10)
		badge_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.36) if (card.is_engine_card or card.is_unique) else Color(0.56, 0.92, 1.0))
		vbox.add_child(badge_lbl)

	var desc := Label.new()
	desc.text = card.description
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 11)
	desc.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96))
	vbox.add_child(desc)

	var btn := _make_action_button(button_text, elem_col.darkened(0.25))
	btn.custom_minimum_size = Vector2(0.0, 32.0)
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
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	p.add_theme_stylebox_override("panel", sb)
	return p


func _make_action_button(text: String, bg_col: Color) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(180.0, 42.0)
	btn.add_theme_font_size_override("font_size", 14)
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
