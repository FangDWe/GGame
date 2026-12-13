extends SceneTree

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _started: bool = false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run_all_tests()
	return true


func _run_all_tests() -> void:
	seed(20261213)
	print("============================================================")
	print("  Godot 4.7 2D 肉鸽卡牌灰盒原型 v3.0 —— 全量自动化验收测试")
	print("============================================================")

	_test_unique_filtering_and_opener_draw()
	_test_core_relic_single_equip_and_energy_relics()
	_test_card_pool_pruning_water_gauge_and_all_v3_new_cards()
	_test_no_enemy_cc_and_boss_summon()
	_test_mesh_map_corruption_delay_and_deck_modes()
	_test_all_eight_engines_and_ultimate_corruption_regression()
	_test_v3_action_events_and_vfx_layer()
	_test_main_scene_v3_shop_treasure_deck_editor_flow()

	print("============================================================")
	print("验收汇总：通过 %d 项，失败 %d 项" % [_passed, _failed])
	if _failed > 0:
		for f: String in _failures:
			printerr("  [FAIL] %s" % f)
		quit(1)
	else:
		print("ALL V3.0 TESTS PASSED!")
		quit(0)


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s" % msg)
	else:
		_failed += 1
		_failures.append(msg)
		printerr("  [FAIL] %s" % msg)


func _make_custom_enemy(
	p_id: String,
	p_name: String,
	p_hp: int,
	p_intents: Array[Dictionary],
	p_is_zombie: bool = false,
	p_is_boss: bool = false
) -> EnemyData:
	var e := EnemyData.new()
	e.id = p_id
	e.enemy_name = p_name
	e.max_hp = p_hp
	e.is_zombie = p_is_zombie
	e.is_boss = p_is_boss
	e.intents = p_intents
	return e


func _make_intent(
	p_type: int,
	p_value: int,
	p_status: int = -1,
	p_stacks: int = 0,
	p_label: String = "行动"
) -> Dictionary:
	return {
		"type": p_type,
		"value": p_value,
		"status": p_status,
		"stacks": p_stacks,
		"label": p_label,
	}


func _card(card_id: String) -> CardData:
	var c: CardData = ContentDB.get_card_by_id(card_id)
	if c != null:
		return c
	for sc: CardData in ContentDB.create_starter_deck():
		if sc.id == card_id:
			return sc.duplicate_card()
	for pc: CardData in ContentDB.get_reward_card_pool():
		if pc.id == card_id:
			return pc.duplicate_card()
	return null


func _engine_card(engine_id: String) -> CardData:
	return ContentDB.get_engine_card_by_id(engine_id)


func _energy_relic(relic_id: String) -> Dictionary:
	for r: Dictionary in ContentDB.get_energy_relics():
		if str(r.get("id", "")) == relic_id:
			return r.duplicate(true)
	return {}


func _has_event_type(events: Array[Dictionary], evt_type: String) -> bool:
	for e: Dictionary in events:
		if str(e.get("type", "")) == evt_type:
			return true
	return false


func _find_buttons_containing(root_node: Node, keyword: String) -> Array[Button]:
	var found: Array[Button] = []
	_collect_buttons_recursive(root_node, keyword, found)
	return found


func _collect_buttons_recursive(node: Node, keyword: String, out: Array[Button]) -> void:
	if node is Button:
		var btn: Button = node as Button
		if not btn.is_queued_for_deletion() and btn.text.contains(keyword):
			out.append(btn)
	for child: Node in node.get_children():
		_collect_buttons_recursive(child, keyword, out)


# ============================================================
# 1. 【唯一】过滤 & 【先机】开局前 10 张必出
# ============================================================
func _test_unique_filtering_and_opener_draw() -> void:
	print("\n[1] 测试【唯一】过滤与【先机】开局前 10 张抽牌排序...")
	var engines: Array[CardData] = ContentDB.get_engine_card_pool()
	_assert(engines.size() == 8, "存在 8 张属性专属引擎卡")
	for ec: CardData in engines:
		_assert(ec.is_unique and ec.is_opener, "引擎卡【%s】同时标记 is_unique=true 与 is_opener=true" % ec.card_name)

	var gd: CardData = _card("generic_draw")
	var ge: CardData = _card("generic_energy")
	_assert(gd != null and gd.is_unique and ge != null and ge.is_unique and ge.exhaust,
		"通用唯一卡【战术补给】与【魔力涌动】正确标记 is_unique（及消耗）")

	# 拥有全部 10 张【唯一】卡后，在 NORMAL/ELITE/SHOP 采样 150 次绝不重复刷出
	var rs := RunState.new()
	rs.init_starter_collection(ContentDB.create_starter_deck())
	for ec2: CardData in engines:
		rs.add_card(ec2)
	rs.add_card(gd)
	rs.add_card(ge)
	var owned_uniques: Array[String] = rs.get_owned_unique_card_ids()
	_assert(owned_uniques.size() == 10, "RunState.get_owned_unique_card_ids() 精确追踪全部 10 张唯一卡")

	var leaked_unique: bool = false
	for _i: int in range(50):
		for src: String in ["NORMAL", "ELITE", "SHOP"]:
			var cnt: int = 8 if src == "SHOP" else 3
			var offers: Array[CardData] = ContentDB.get_random_reward_cards(cnt, src, owned_uniques)
			for oc: CardData in offers:
				if owned_uniques.has(oc.id):
					leaked_unique = true
	_assert(not leaked_unique, "150 次普通/精英/商店抽卡采样中 0 次重复刷出已拥有的【唯一】卡")

	# 【先机】开局抽牌排序：分别在 15 张与 20 张牌库中放 3 张先机卡，连续 30 次洗牌 100% 落在前 10 张内
	for deck_target: int in [15, 20]:
		var rs_op := RunState.new()
		rs_op.init_starter_collection(ContentDB.create_starter_deck())
		rs_op.set_deck_size_mode(deck_target)
		# 放入 3 张先机卡
		var op_ids: Array[String] = ["engine_water_power", "engine_fire_draw", "engine_wood_power"]
		for oid: String in op_ids:
			rs_op.add_card(_card(oid))
		if deck_target == 15:
			# 替换 3 张基础牌进激活牌库，确保 3 张先机卡都在 15 张激活牌库里
			for k: int in range(3):
				rs_op.toggle_card_in_deck(rs_op.active_card_uids[0])
			for c: CardData in rs_op.collection:
				if op_ids.has(c.id) and not rs_op.is_card_active(c.uid):
					rs_op.toggle_card_in_deck(c.uid)
		else:
			# 补满 20 张
			while rs_op.get_active_deck().size() < 20:
				rs_op.add_card(_card("quick_strike"))
		_assert(rs_op.get_active_deck().size() == deck_target, "构造 %d 张含 3 张先机卡的测试牌库" % deck_target)

		var all_in_top10: bool = true
		var dummy := _make_custom_enemy("op_d", "先机靶", 50, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0)])
		for _trial: int in range(30):
			var eng := CombatEngine.new()
			eng.start_battle(rs_op, {"enemies": [dummy], "event": GameEnums.BattleEvent.NONE, "title": "先机测试"})
			# 开局已抽 5 张到 hand，再从 draw_pile 末尾弹出 5 张即构成前 10 张
			var top10_ids: Array[String] = []
			for hc: CardData in eng.hand:
				top10_ids.append(hc.id)
			var extra_need: int = mini(5, eng.draw_pile.size())
			for j: int in range(extra_need):
				top10_ids.append(eng.draw_pile[eng.draw_pile.size() - 1 - j].id)
			for oid2: String in op_ids:
				if not top10_ids.has(oid2):
					all_in_top10 = false
		_assert(all_in_top10, "%d 张牌库 30 次洗牌验证：全部 3 张【先机】卡 100%% 位于前 10 张抽牌内" % deck_target)


# ============================================================
# 2. 核心遗物多收集单装备 & 3 个互斥能量遗物
# ============================================================
func _test_core_relic_single_equip_and_energy_relics() -> void:
	print("\n[2] 测试核心遗物多收集单装备与 3 个互斥能量遗物...")
	var rs := RunState.new()
	rs.init_starter_collection(ContentDB.create_starter_deck())
	_assert(rs.choose_starting_relic("core_water") and rs.equipped_core_relic_id == "core_water",
		"开局选定水核遗物并自动装备")
	# 收集其余 3 个核心遗物
	rs.add_relic(ContentDB.get_core_relic_by_id("core_fire"))
	rs.add_relic(ContentDB.get_core_relic_by_id("core_wood"))
	rs.add_relic(ContentDB.get_core_relic_by_id("core_physical"))
	_assert(rs.get_owned_core_relics().size() == 4, "可同时收集全部 4 个属性核心遗物")

	# 仅装备水核时：水阈值=3、火阈值=4、木毒不+1、物理流血不+1
	var dummy := _make_custom_enemy("cr_d", "核心靶", 200, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0)])
	var eng_w := CombatEngine.new()
	eng_w.start_battle(rs, {"enemies": [dummy], "event": GameEnums.BattleEvent.NONE, "title": "水核单装备"})
	_assert(eng_w.get_water_threshold() == 3 and eng_w.get_fire_threshold() == 4,
		"装备水核时：水阈值=3、火阈值=4（未装备的火核不生效）")
	eng_w.hand = [_card("venom_thorn"), _card("artery_cut")]
	eng_w.energy = 3
	eng_w.play_card(0, 0)
	eng_w.play_card(0, 0)
	_assert(eng_w.enemies[0].get_status(GameEnums.Status.POISON) == 2 and eng_w.enemies[0].get_status(GameEnums.Status.BLEED) == 4,
		"装备水核时：未装备的木核/物理核不提供额外层数")

	# 战前切换装备火核 -> 水阈值=4、火阈值=3
	_assert(rs.equip_core_relic("core_fire") and rs.has_active_core_relic("core_fire") and not rs.has_active_core_relic("core_water"),
		"战前切换装备火核 core_fire 成功")
	var eng_f := CombatEngine.new()
	eng_f.start_battle(rs, {"enemies": [dummy], "event": GameEnums.BattleEvent.NONE, "title": "火核单装备"})
	_assert(eng_f.get_water_threshold() == 4 and eng_f.get_fire_threshold() == 3,
		"切换装备火核后：水阈值恢复 4、火阈值降为 3")

	# 切换木核 -> 毒+1，切换物理核 -> 流血+1
	rs.equip_core_relic("core_wood")
	var eng_wd := CombatEngine.new()
	eng_wd.start_battle(rs, {"enemies": [dummy], "event": GameEnums.BattleEvent.NONE, "title": "木核单装备"})
	eng_wd.hand = [_card("venom_thorn")]
	eng_wd.play_card(0, 0)
	_assert(eng_wd.enemies[0].get_status(GameEnums.Status.POISON) == 3, "装备木核后毒棘刺施加 3 层中毒（2+1）")

	rs.equip_core_relic("core_physical")
	var eng_ph := CombatEngine.new()
	eng_ph.start_battle(rs, {"enemies": [dummy], "event": GameEnums.BattleEvent.NONE, "title": "物理核单装备"})
	eng_ph.hand = [_card("artery_cut")]
	eng_ph.play_card(0, 0)
	_assert(eng_ph.enemies[0].get_status(GameEnums.Status.BLEED) == 5, "装备物理核后割脉猛击施加 5 层流血（4+1）")

	# 3 个互斥能量遗物全流程验证
	var rs_e := RunState.new()
	rs_e.init_starter_collection(ContentDB.create_starter_deck())
	var r_hp: Dictionary = _energy_relic("energy_hp_curse")
	var r_draw: Dictionary = _energy_relic("energy_draw_curse")
	var r_deck: Dictionary = _energy_relic("energy_deck_curse")
	_assert(not r_hp.is_empty() and not r_draw.is_empty() and not r_deck.is_empty(), "ContentDB 提供 3 个能量类遗物")

	# (1) 血契核心：+1 能量，血上限 60 -> 40
	rs_e.add_relic(r_hp)
	_assert(rs_e.get_effective_max_energy() == 4 and rs_e.player_max_hp == 40 and rs_e.player_hp == 40,
		"血契核心生效：最大能量 4、血量上限 60 -> 40")
	var eng_e1 := CombatEngine.new()
	eng_e1.start_battle(rs_e, {"enemies": [dummy], "event": GameEnums.BattleEvent.NONE, "title": "血契测试"})
	_assert(eng_e1.max_energy == 4 and eng_e1.energy == 4 and eng_e1.hand.size() == 5, "血契核心战斗内 4 能量抽 5 张")

	# (2) 替换为凝神核心：自动丢弃血契、归还血上限 40 -> 60，每回合抽牌 5 -> 4
	rs_e.add_relic(r_draw)
	_assert(not rs_e.has_relic("energy_hp_curse") and rs_e.has_relic("energy_draw_curse"),
		"获得第 2 个能量遗物【凝神核心】自动丢弃旧能量遗物【血契核心】")
	_assert(rs_e.player_max_hp == 60, "丢弃血契核心精准归还 +20 血量上限（40 -> 60）")
	_assert(rs_e.get_effective_max_energy() == 4 and rs_e.get_effective_turn_draw() == 4,
		"凝神核心生效：最大能量 4、每回合抽牌 5 -> 4")
	var eng_e2 := CombatEngine.new()
	eng_e2.start_battle(rs_e, {"enemies": [dummy], "event": GameEnums.BattleEvent.NONE, "title": "凝神测试"})
	_assert(eng_e2.max_energy == 4 and eng_e2.hand.size() == 4, "凝神核心战斗内 4 能量且开局抽 4 张手牌")

	# (3) 替换为扩容核心：自动丢弃凝神（恢复抽 5）、大/小牌库上限 20/15 -> 23/18
	rs_e.add_relic(r_deck)
	_assert(not rs_e.has_relic("energy_draw_curse") and rs_e.has_relic("energy_deck_curse"),
		"获得【扩容核心】自动丢弃【凝神核心】")
	_assert(rs_e.get_effective_turn_draw() == 5 and rs_e.get_effective_deck_limit() == 23,
		"扩容核心生效：恢复每回合抽 5，大牌库上限 20 -> 23")
	for _x: int in range(10):
		rs_e.add_card(_card("quick_strike"))
	_assert(rs_e.get_active_deck().size() == 23, "扩容核心大牌库可编入 23 张出战牌")
	rs_e.set_deck_size_mode(RunState.DECK_SIZE_SMALL)
	_assert(rs_e.get_effective_deck_limit() == 18 and rs_e.get_active_deck().size() == 18,
		"扩容核心小牌库上限 15 -> 18 且自动裁至 18 张")

	# (4) 再次换回血契核心：丢弃扩容核心恢复小牌库上限 15（自动截断 18 -> 15）
	rs_e.add_relic(r_hp)
	_assert(rs_e.get_effective_deck_limit() == 15 and rs_e.get_active_deck().size() == 15 and rs_e.player_max_hp == 40,
		"换回血契核心后丢弃扩容核心，牌库上限恢复 15（18->15）且血上限 60->40")


# ============================================================
# 3. 卡池精简、水计数统一 +1、全部 10 张新卡与 2 张改动卡实测
# ============================================================
func _test_card_pool_pruning_water_gauge_and_all_v3_new_cards() -> void:
	print("\n[3] 测试 v3.0 卡池精简、水计数 +1 与全部新卡/改卡机制...")
	var removed_ids: Array[String] = [
		"tidal_pulse", "flare_bolt", "blight_fang", "cataclysm_bloom",
		"blood_execute", "serrated_twin", "blade_flurry", "psyche_bolt",
	]
	var reward_pool: Array[CardData] = ContentDB.get_reward_card_pool()
	var pool_ids: Array[String] = []
	for pc: CardData in reward_pool:
		pool_ids.append(pc.id)
	for rid: String in removed_ids:
		_assert(not pool_ids.has(rid), "旧卡 %s 已从奖励池精准移除" % rid)

	# 验证所有水属性攻击牌 element_gauge_add == 1
	var all_cards: Array[CardData] = ContentDB.create_starter_deck()
	for rc: CardData in reward_pool:
		all_cards.append(rc)
	var water_atk_ok: bool = true
	var water_atk_count: int = 0
	for c: CardData in all_cards:
		if c.element == GameEnums.Element.WATER and c.damage > 0:
			water_atk_count += 1
			if c.element_gauge_add != 1:
				water_atk_ok = false
	_assert(water_atk_count >= 4 and water_atk_ok, "全部水系攻击牌（%d 张）水计数统一为 +1" % water_atk_count)

	var rs := RunState.new()
	rs.init_starter_collection(ContentDB.create_starter_deck())

	# 3.1 【连斩】combo_slash：3x3 -> 升级 3x4，每段吃流血加伤
	var cs: CardData = _card("combo_slash")
	_assert(cs != null and cs.damage == 3 and cs.hit_count == 3 and cs.is_basic_attack, "【连斩】基础为 3×3 基础攻击")
	var cs_up: CardData = cs.duplicate_card()
	cs_up.upgrade()
	_assert(cs_up.damage == 3 and cs_up.hit_count == 4, "【连斩+】升级为 3×4 四连击（单段伤保持 3）")

	var e_t := _make_custom_enemy("ct", "综合靶", 300, [_make_intent(GameEnums.EnemyIntentType.ATTACK, 20, -1, 0, "重斩 20")])
	var e_t2 := _make_custom_enemy("ct2", "副靶", 300, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0)])
	var eng := CombatEngine.new()
	eng.start_battle(rs, {"enemies": [e_t, e_t2], "event": GameEnums.BattleEvent.NONE, "title": "v3新卡实测"})

	eng.enemies[0].add_status(GameEnums.Status.BLEED, 2) # 每段 +4 -> 4段每段 7 伤 = 28
	eng.hand = [cs_up]
	eng.energy = 3
	var hp0: int = eng.enemies[0].hp
	eng.play_card(0, 0)
	_assert(eng.enemies[0].hp == hp0 - 28, "【连斩+】4 段连击每段独立享受 2 层流血增伤（(3+4)*4=28）")

	# 3.2 【枯萎裁决】wither_verdict 基础伤 7 + 毒层×2
	var wv: CardData = _card("wither_verdict")
	_assert(wv != null and wv.damage == 7 and wv.poison_scale_per_stack == 2, "【枯萎裁决】基础伤害已下调至 7（+毒层×2）")

	# 3.3 【寒波扩散】frost_ripple：命中冻结目标对全体存活敌 +1 水计数并发 water_splash
	eng.enemies[0].statuses.clear()
	eng.enemies[0].water_gauge = 0
	eng.enemies[1].water_gauge = 0
	eng.enemies[0].add_status(GameEnums.Status.FREEZE, 1)
	eng.clear_recent_events()
	eng.hand = [_card("frost_ripple")]
	eng.energy = 3
	eng.play_card(0, 0)
	_assert(eng.enemies[0].water_gauge == 2 and eng.enemies[1].water_gauge == 1,
		"【寒波扩散】命中冻结目标：主目标 +1+1=2 水计数，副目标溅射 +1 水计数")
	_assert(_has_event_type(eng.recent_events, "water_splash"), "【寒波扩散】发出 water_splash 动画事件")

	# 3.4 【燃魂盾击】ember_aegis_strike：1费 4 + 燃层伤 + 燃层甲 + 1 火计数
	eng.enemies[0].statuses.clear()
	eng.enemies[0].fire_gauge = 0
	eng.enemies[0].add_status(GameEnums.Status.BURN, 5)
	eng.player.block = 0
	eng.hand = [_card("ember_aegis_strike")]
	eng.energy = 3
	var hp_ea: int = eng.enemies[0].hp
	eng.play_card(0, 0)
	_assert(eng.enemies[0].hp == hp_ea - 9 and eng.player.block == 5 and eng.enemies[0].fire_gauge == 1,
		"【燃魂盾击】对 5 层燃烧敌造成 4+5=9 伤、获得 5 甲并 +1 火计数")

	# 3.5 【炽焰增幅】blaze_amplify：本回合火计数与燃烧施加均 ×2
	eng.clear_recent_events()
	eng.enemies[0].statuses.clear()
	eng.enemies[0].fire_gauge = 0
	eng.hand = [_card("blaze_amplify"), _card("ignite_oil"), _card("ember_dart")]
	eng.energy = 5
	eng.play_card(0, 0)
	_assert(eng.fire_double_this_turn and _has_event_type(eng.recent_events, "buff_self"),
		"【炽焰增幅】开启 fire_double_this_turn 并发射 buff_self 动画事件")
	eng.play_card(0, 0) # ignite_oil 原 +4 燃烧 -> ×2 = 8 燃烧
	_assert(eng.enemies[0].get_status(GameEnums.Status.BURN) == 8, "【炽焰增幅】使【泼油引燃】燃烧翻倍（4 -> 8）")
	eng.play_card(0, 0) # ember_dart 原 +2 火计数 -> ×2 = 4 满槽触发 2 层燃烧 -> 再受翻倍 = +4 燃烧 (8 -> 12)
	_assert(eng.enemies[0].get_status(GameEnums.Status.BURN) == 12,
		"【炽焰增幅】使【火星矢】火计数翻倍满 4 触发燃烧且触发燃烧亦翻倍（8 -> 12）")

	# 3.6 【树皮护佑】bark_ward：每次受击 -2（升级 -3），与中毒+木能乘算叠加后直扣
	eng.enemies[0].statuses.clear()
	eng.enemies[0].add_status(GameEnums.Status.POISON, 10) # -50% -> 20 * 0.5 = 10
	eng.active_engines["wood_power"] = true               # 再 ×0.5 -> 5
	eng.player.block = 0
	var bw: CardData = _card("bark_ward")
	var bw_up: CardData = bw.duplicate_card()
	bw_up.upgrade()
	_assert(bw.flat_damage_reduction_turn == 2 and bw_up.flat_damage_reduction_turn == 3,
		"【树皮护佑】默认每次受击 -2，升级 -3")
	eng.hand = [bw_up] # -3 -> 5 - 3 = 2 伤！
	eng.energy = 3
	var p_hp_bw: int = eng.player.hp
	eng.ult_charge = 0
	eng.end_player_turn() # 先把上一轮测试的 fire_double 清掉再下回合测
	eng.enemies[0].statuses.clear()
	eng.enemies[0].add_status(GameEnums.Status.POISON, 10)
	eng.enemies[0].intent_index = 0
	eng.enemies[0].refresh_current_intent()
	eng.player.block = 0
	eng.hand = [bw_up]
	eng.energy = 3
	eng.play_card(0, 0)
	_assert(eng.player_flat_dr == 3, "打出【树皮护佑+】使 player_flat_dr = 3")
	p_hp_bw = eng.player.hp
	eng.ult_charge = 0
	eng.end_player_turn()
	_assert(eng.player.hp == p_hp_bw - 2 and eng.player_flat_dr == 0,
		"【树皮护佑+】在中毒(-50%)×木能力(-50%)=5 伤后再减 3 伤，实扣 2 血且下回合清零")
	eng.active_engines.erase("wood_power")

	# 3.7 【嗜血突刺】blood_lunge：命中流血敌退还能量 + 1 层流血（不耗能不消耗）
	eng.enemies[0].statuses.clear()
	eng.enemies[0].add_status(GameEnums.Status.BLEED, 1)
	eng.hand = [_card("blood_lunge")]
	eng.energy = 3
	eng.play_card(0, 0)
	_assert(eng.energy == 3 and eng.enemies[0].get_status(GameEnums.Status.BLEED) == 2 and eng.exhaust_pile.is_empty(),
		"【嗜血突刺】命中流血敌不耗能（3->3）、额外 +1 流血（1->2）且不消耗")

	# 3.8 【战术补给】generic_draw（抽3/升4）、【魔力涌动】generic_energy（+2/升+3 消耗）、【迅捷一击】quick_strike（5伤抽1）
	var gd_up: CardData = _card("generic_draw")
	gd_up.upgrade()
	var ge_up: CardData = _card("generic_energy")
	ge_up.upgrade()
	_assert(gd_up.draw_count == 4 and ge_up.energy_gain == 3 and ge_up.exhaust,
		"【战术补给+】抽 4 张，【魔力涌动+】0 费 +3 能量并消耗")
	eng.hand = [_card("generic_energy"), _card("quick_strike")]
	eng.energy = 1
	var ex_before: int = eng.exhaust_pile.size()
	eng.play_card(0, 0)
	_assert(eng.energy == 3 and eng.exhaust_pile.size() == ex_before + 1, "【魔力涌动】0费 +2 能量并进入消耗堆")
	eng.play_card(0, 0) # quick_strike 1费 5伤抽1
	_assert(eng.energy == 2 and eng.hand.size() == 1, "【迅捷一击】造成伤害并抽 1 张卡")

	# 3.9 【破绽打击】expose_strike（易伤 +25%，2回合，升级8伤3回合）+ 【蓄力倍击】double_next_attack（含多段翻倍）
	var exp_c: CardData = _card("expose_strike")
	var exp_up: CardData = exp_c.duplicate_card()
	exp_up.upgrade()
	_assert(exp_c.damage == 5 and exp_c.status_stacks == 2 and exp_up.damage == 8 and exp_up.status_stacks == 3,
		"【破绽打击】5伤+2回合易伤，升级 8伤+3回合易伤")
	eng.enemies[0].statuses.clear()
	eng.hand = [exp_c, _card("double_next_attack"), _card("combo_slash")]
	eng.energy = 5
	eng.play_card(0, 0)
	_assert(eng.enemies[0].get_status(GameEnums.Status.VULNERABLE) == 2, "【破绽打击】施加 2 层易伤")
	eng.play_card(0, 0)
	_assert(eng.next_attack_double, "【蓄力倍击】开启 next_attack_double")
	# combo_slash 3x3，每段 3 * 1.25 = floor(3.75)=3 -> 蓄力 ×2 = 6？验证精确公式：先算易伤 floor(3*1.25)=3，再×2=6 -> 3段18伤；再用 8 伤卡验证易伤 8*1.25=10！
	var hp_pre_dbl: int = eng.enemies[0].hp
	eng.play_card(0, 0)
	_assert(eng.enemies[0].hp == hp_pre_dbl - 18 and not eng.next_attack_double,
		"【蓄力倍击】使 3 段【连斩】全部段数伤害翻倍（每段 6 伤共 18 伤）并消耗标记")

	# 单独用 8 伤攻击测试易伤 +25%（8 -> 10）与回合末易伤衰减（2 -> 1）
	var s8: CardData = _card("basic_strike")
	s8.damage = 8
	eng.hand = [s8]
	eng.energy = 3
	var hp_pre_vuln: int = eng.enemies[0].hp
	eng.play_card(0, 0)
	_assert(eng.enemies[0].hp == hp_pre_vuln - 10, "VULNERABLE 易伤使 8 点伤害提升 +25% 至 10 点")
	eng.end_player_turn()
	_assert(eng.enemies[0].get_status(GameEnums.Status.VULNERABLE) == 1, "VULNERABLE 易伤回合末衰减 1 层（2 -> 1）")


# ============================================================
# 4. 全部敌人无控制意图 & Boss 增强与 SUMMON 召唤小怪
# ============================================================
func _test_no_enemy_cc_and_boss_summon() -> void:
	print("\n[4] 测试全部敌人无控制意图与 Boss 召唤小怪（SUMMON）...")
	var cc_statuses: Array[int] = [
		GameEnums.Status.FREEZE,
		GameEnums.Status.SILENCE,
		GameEnums.Status.HALLUCINATION,
	]
	var checked_enemies: Array[EnemyData] = []
	for t: int in range(0, 4):
		var enc: Dictionary = ContentDB.create_normal_encounter(t, 3)
		for ed: Variant in (enc["enemies"] as Array):
			checked_enemies.append(ed as EnemyData)
	for ed_e: Variant in (ContentDB.create_elite_weaken_encounter()["enemies"] as Array):
		checked_enemies.append(ed_e as EnemyData)
	for w: int in [0, 1, 2]:
		for ed_b: Variant in (ContentDB.create_boss_encounter(w)["enemies"] as Array):
			checked_enemies.append(ed_b as EnemyData)
	checked_enemies.append(ContentDB.create_zombie_enemy())
	checked_enemies.append(ContentDB.create_boss_minion_enemy(0))
	checked_enemies.append(ContentDB.create_boss_minion_enemy(1))

	var found_cc: bool = false
	for ed_item: EnemyData in checked_enemies:
		for intent: Dictionary in ed_item.intents:
			var st: int = int(intent.get("status", -1))
			if cc_statuses.has(st):
				found_cc = true
				printerr("  [ERR] 敌人 %s 仍含控制意图 status=%d" % [ed_item.enemy_name, st])
	_assert(not found_cc and checked_enemies.size() >= 12,
		"全量 %d 个敌人模板（含普通/精英/Boss/僵尸/随从）0 个控制类意图" % checked_enemies.size())

	# Boss 数值与 SUMMON 意图实测
	var b0_enc: Dictionary = ContentDB.create_boss_encounter(0)
	var b1_enc: Dictionary = ContentDB.create_boss_encounter(1)
	var b2_enc: Dictionary = ContentDB.create_boss_encounter(2)
	var b0: EnemyData = (b0_enc["enemies"] as Array)[0] as EnemyData
	var b1: EnemyData = (b1_enc["enemies"] as Array)[0] as EnemyData
	var b2: EnemyData = (b2_enc["enemies"] as Array)[0] as EnemyData
	_assert(b0.max_hp == 125 and b1.max_hp == 100 and b2.max_hp == 75,
		"v3.0 Boss 血量增强与削弱阶梯正确（125 -> 100 -> 75）")

	var has_summon_intent: bool = false
	for bi: Dictionary in b1.intents:
		if int(bi.get("type", -1)) == GameEnums.EnemyIntentType.SUMMON:
			has_summon_intent = true
	_assert(has_summon_intent, "Boss 意图列表包含 EnemyIntentType.SUMMON 召唤随从")

	# 实测 Boss 执行 SUMMON 生成随从 + 发 enemy_summon 事件 + 满 3 人转 +10 护甲
	var rs := RunState.new()
	rs.init_starter_collection(ContentDB.create_starter_deck())
	rs.boss_weakened_count = 1
	var summoner := _make_custom_enemy("boss_s", "深渊腐化领主", 100, [
		_make_intent(GameEnums.EnemyIntentType.SUMMON, 0, -1, 0, "召唤深渊爪牙"),
	], false, true)
	var eng := CombatEngine.new()
	eng.start_battle(rs, {"enemies": [summoner], "event": GameEnums.BattleEvent.NONE, "title": "Boss召唤测试"})

	eng.clear_recent_events()
	eng.end_player_turn() # 第 1 次召唤 -> 2 名存活敌
	_assert(eng.get_alive_enemy_count() == 2 and eng.enemies[1].max_hp == 12,
		"Boss 执行 SUMMON 成功生成削弱版深渊爪牙（HP 12）")
	_assert(_has_event_type(eng.recent_events, "enemy_summon"), "Boss 召唤发出 enemy_summon 动画事件")

	eng.end_player_turn() # 第 2 次召唤 -> 3 名存活敌
	_assert(eng.get_alive_enemy_count() == 3, "Boss 第二次 SUMMON 场上达到 3 名敌人")

	eng.end_player_turn() # 场上已满 3 人 -> 不再无限召唤，转 Boss 自身 +10 护甲！
	_assert(eng.get_alive_enemy_count() == 3 and eng.enemies[0].block == 10,
		"场上满 3 名存活敌人时 Boss SUMMON 转为自身 +10 护甲防溢出")


# ============================================================
# 5. 网状一笔画地图、腐化后置与 20/15 牌库回归
# ============================================================
func _test_mesh_map_corruption_delay_and_deck_modes() -> void:
	print("\n[5] 回归测试网状地图、腐化后置与 20/15 牌库编组...")
	var m := MeshMap.new(5)
	_assert(m.nodes.size() == 12 and m.start_node_ids.size() == 3, "网状地图 12 节点 3 起点完整")
	_assert(m.move_to(0) and not m.can_move_to(0) and not m.can_challenge_boss(), "一笔画锁死起点不可回头")
	for _s: int in range(4):
		var avail: Array[int] = m.get_available_node_ids()
		m.move_to(avail[0])
	_assert(m.can_challenge_boss(), "走满 5 节点解锁【直接挑战 Boss】")
	_assert(int(ContentDB.create_normal_encounter(1, 0)["event"]) == GameEnums.BattleEvent.NONE,
		"visited=0 腐化后置生效（无腐化）")
	_assert(int(ContentDB.create_normal_encounter(1, 2)["event"]) == GameEnums.BattleEvent.CORRUPTION,
		"visited=2 正常触发腐化事件")


# ============================================================
# 6. 8 引擎卡核心回归 + 回合外大招 + 腐化事件回归
# ============================================================
func _test_all_eight_engines_and_ultimate_corruption_regression() -> void:
	print("\n[6] 回归测试 8 引擎卡、回合外大招与腐化复活...")
	var rs := RunState.new()
	rs.init_starter_collection(ContentDB.create_starter_deck())

	# 火过牌 + 火能力快速回归
	var ef := _make_custom_enemy("rf", "火靶", 100, [_make_intent(GameEnums.EnemyIntentType.ATTACK, 6, -1, 0, "砍 6")])
	var eng_f := CombatEngine.new()
	eng_f.start_battle(rs, {"enemies": [ef], "event": GameEnums.BattleEvent.NONE, "title": "火回归"})
	eng_f.hand = [_engine_card("fire_draw"), _engine_card("fire_power"), _card("ignite_oil")]
	eng_f.energy = 5
	eng_f.play_card(0, 0)
	eng_f.play_card(0, 0)
	var en_pre: int = eng_f.energy
	eng_f.play_card(0, 0) # 1费 -> fire_power 回 1 费
	_assert(eng_f.energy == en_pre, "fire_power 回归：附加燃烧回复 +1 能量")
	var hp_ef0: int = eng_f.enemies[0].hp
	eng_f.end_player_turn() # 4 燃烧 ×2 = 8 伤；fire_draw 抽 1 卡保留 + 4 甲
	_assert(eng_f.enemies[0].hp == hp_ef0 - 8 and eng_f.hand.size() == 6 and eng_f.player.block == 4,
		"fire_draw + fire_power 回归：燃烧×2、被燃烧敌攻击跨回合保手牌、燃烧伤转 ×0.5 护甲")

	# 水过牌 + 水能力快速回归（冻结扩散 + 转移 + 下回合含刚解冻抽×2）
	var ew1 := _make_custom_enemy("rw1", "水靶1", 10, [_make_intent(GameEnums.EnemyIntentType.ATTACK, 6, -1, 0, "砍 6")])
	var ew2 := _make_custom_enemy("rw2", "水靶2", 50, [_make_intent(GameEnums.EnemyIntentType.ATTACK, 6, -1, 0, "砍 6")])
	var eng_w := CombatEngine.new()
	eng_w.start_battle(rs, {"enemies": [ew1, ew2], "event": GameEnums.BattleEvent.NONE, "title": "水回归"})
	eng_w.hand = [_engine_card("water_draw"), _engine_card("water_power"), _card("glacial_seal")]
	eng_w.energy = 6
	eng_w.play_card(0, 0)
	eng_w.play_card(0, 0)
	eng_w.play_card(0, 0)
	_assert(eng_w.enemies[0].get_status(GameEnums.Status.FREEZE) == 1 and eng_w.enemies[1].water_gauge == 1,
		"water_power 回归：冻结扩散周围 +1 水计数")
	var killer: CardData = _card("basic_strike")
	killer.damage = 15
	eng_w.hand = [killer]
	eng_w.energy = 2
	eng_w.play_card(0, 0)
	_assert(eng_w.enemies[1].get_status(GameEnums.Status.FREEZE) == 1 and eng_w.hand.size() == 1 and eng_w.energy == 2,
		"water_power + water_draw 回归：冻结转移并触发抽 1 回 1 费")
	eng_w.end_player_turn()
	_assert(eng_w.hand.size() == 7, "water_draw 回归：刚解冻敌人计入下回合抽牌（5+2=7）")

	# 木过牌 + 木能力 + 物理过牌 + 物理能力回归
	var ep := _make_custom_enemy("rp", "木物靶", 80, [_make_intent(GameEnums.EnemyIntentType.ATTACK, 20, -1, 0, "砍 20")])
	var eng_p := CombatEngine.new()
	rs.player_hp = 35
	eng_p.start_battle(rs, {"enemies": [ep], "event": GameEnums.BattleEvent.NONE, "title": "木物回归"})
	eng_p.hand = [_engine_card("wood_draw"), _engine_card("wood_power"), _engine_card("physical_draw"), _engine_card("physical_power")]
	eng_p.energy = 10
	for _i: int in range(4):
		eng_p.play_card(0, 0)
	eng_p.enemies[0].add_status(GameEnums.Status.POISON, 12)
	eng_p.hand = [_card("artery_cut")] # 4 流血 -> physical_draw 抽 1 + wood_draw 毒>10 抽 1 = 2 张
	eng_p.energy = 3
	eng_p.play_card(0, 0)
	_assert(eng_p.hand.size() == 2, "wood_draw + physical_draw 回归：毒>10抽1 + 累计4流血抽1 = 2 张")

	# 回合外大招 + 腐化事件回归
	var ec := _make_custom_enemy("rc", "腐化靶", 5, [_make_intent(GameEnums.EnemyIntentType.ATTACK, 16, -1, 0, "斩 16")])
	var eng_c := CombatEngine.new()
	eng_c.start_battle(rs, {"enemies": [ec], "event": GameEnums.BattleEvent.CORRUPTION, "title": "大招腐化回归"})
	eng_c.ult_charge = eng_c.ult_max
	var hp_p0: int = eng_c.player.hp
	eng_c.end_player_turn()
	_assert(eng_c.phase == "ENEMY_ULT_WINDOW", "满充能进入 ENEMY_ULT_WINDOW 回合外反制窗口")
	eng_c.cast_ultimate(0) # 10 水伤直接击杀 5 血腐化靶 -> 生成腐化僵尸，不提前胜利！
	_assert(eng_c.enemies.size() == 2 and eng_c.enemies[1].enemy_data.is_zombie and eng_c.phase != "VICTORY",
		"回合外大招击杀非僵尸触发腐化生成腐化僵尸且不提前胜利")
	eng_c.proceed_enemy_turn()
	_assert(eng_c.player.hp == hp_p0, "回合外大招 +12 护甲完全抵挡腐化僵尸首次攻击")


# ============================================================
# 7. v3.0 动画事件流与 CombatVfxLayer 验证（含 enemy_summon / VULNERABLE / buff_self）
# ============================================================
func _test_v3_action_events_and_vfx_layer() -> void:
	print("\n[7] 测试 v3.0 新增动画事件与 CombatVfxLayer 零报错运行...")
	var vfx := CombatVfxLayer.new()
	root.add_child(vfx)
	vfx.bind_anchors({
		"get_player_center": func() -> Vector2: return Vector2(260, 320),
		"get_enemy_center": func(idx: int) -> Vector2: return Vector2(680 + idx * 160, 300),
		"get_hand_center": func() -> Vector2: return Vector2(520, 620),
		"get_player_control": func() -> Control: return null,
		"get_enemy_control": func(_idx: int) -> Control: return null,
	})
	var sample_events: Array[Dictionary] = [
		{"type": "enemy_summon", "enemy_idx": 1, "enemy_name": "深渊爪牙", "summoner_idx": 0, "text": "👑 Boss 召唤：深渊爪牙！"},
		{"type": "status", "status": GameEnums.Status.VULNERABLE, "stacks": 2, "target_idx": 0, "target_is_player": false},
		{"type": "buff_self", "buff_id": "double_next_attack", "element": GameEnums.Element.NONE, "text": "⚡ 下次攻击伤害×2！"},
		{"type": "buff_self", "buff_id": "blaze_amplify", "element": GameEnums.Element.FIRE, "text": "🔥 本回合火/燃翻倍！"},
		{"type": "buff_self", "buff_id": "bark_ward", "element": GameEnums.Element.WOOD, "value": 3, "text": "🌿 本回合受击 -3"},
	]
	var stats: Dictionary = {"applied": 0, "finished": 0}
	vfx.step_applied.connect(func(_e: Dictionary) -> void: stats["applied"] = int(stats["applied"]) + 1)
	vfx.queue_finished.connect(func() -> void: stats["finished"] = int(stats["finished"]) + 1)
	vfx.speed_scale = 2.0
	vfx.enqueue_events(sample_events)
	_assert(vfx.is_playing(), "v3.0 新增事件入队后 CombatVfxLayer 正常播放")
	vfx.skip_all()
	_assert(not vfx.is_playing() and int(stats["applied"]) == 5 and int(stats["finished"]) == 1,
		"CombatVfxLayer 完整支持 enemy_summon / VULNERABLE / buff_self 并通过 skip_all 零报错")
	vfx.queue_free()


# ============================================================
# 8. 主场景 v3.0 端到端闭环（商店 8 卡 + 25→40→55 刷新 + 牌库核心切换 + 宝箱跳过）
# ============================================================
func _test_main_scene_v3_shop_treasure_deck_editor_flow() -> void:
	print("\n[8] 测试主场景 v3.0 端到端 UI 闭环（商店刷新 / 核心单装备切换 / 宝箱跳过）...")
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_assert(packed != null, "成功加载 res://scenes/main.tscn")
	if packed == null:
		return

	var gm: GameMain = packed.instantiate() as GameMain
	root.add_child(gm)

	# 1) 开局 4 选 1 选水核
	_assert(gm.overlay_view.visible, "开局弹出 4 选 1 属性核心遗物")
	gm.run_state.choose_starting_relic("core_water")
	gm.overlay_view.overlay_closed.emit()

	# 2) 进入商店验证：8 张卡 + 2 普通/能量遗物 + 2 核心遗物 + 刷新费用 25 -> 40 -> 55
	gm.run_state.gold = 400
	gm.run_state.add_card(_engine_card("fire_power")) # 加入 1 张唯一卡，验证商店刷新过滤
	gm.overlay_view.show_shop(gm.run_state)
	_assert(gm.overlay_view._shop_cards.size() == 8, "新版商店展示 8 张卡牌展位")
	_assert(gm.overlay_view._shop_regular_relics.size() == 2, "新版商店展示 2 个普通/能量遗物")
	_assert(gm.overlay_view._shop_core_relics.size() == 2, "新版商店展示 2 个未拥有属性核心遗物")

	# 连续刷新 3 次，校验扣费 25 -> 40 -> 55，且第 4 次费用为 70，且过滤已拥有的 fire_power
	var g0: int = gm.run_state.gold
	_assert(gm.overlay_view.refresh_shop() and gm.run_state.gold == g0 - 25, "第 1 次商店刷新扣费 25 金币")
	_assert(gm.overlay_view.refresh_shop() and gm.run_state.gold == g0 - 65, "第 2 次商店刷新扣费 40 金币")
	_assert(gm.overlay_view.refresh_shop() and gm.run_state.gold == g0 - 120, "第 3 次商店刷新扣费 55 金币")
	_assert(gm.overlay_view._shop_refresh_cost == 70, "刷新无次数上限，第 4 次刷新费用递增为 70 金币")
	var shop_leaked: bool = false
	for sc: CardData in gm.overlay_view._shop_cards:
		if sc.id == "engine_fire_power":
			shop_leaked = true
	_assert(not shop_leaked and gm.overlay_view._shop_cards.size() == 8,
		"商店刷新后仍保持 8 张卡且严格过滤已拥有【唯一】卡")
	gm.overlay_view.overlay_closed.emit()

	# 3) 牌库与核心单装备切换弹窗验证
	gm.run_state.add_relic(ContentDB.get_core_relic_by_id("core_fire"))
	gm.overlay_view.show_deck_editor(gm.run_state)
	var equip_btns: Array[Button] = _find_buttons_containing(gm.overlay_view, "切换装备")
	_assert(equip_btns.size() == 1, "牌库与核心编辑弹窗显示未装备核心的【切换装备】按钮")
	if equip_btns.size() == 1:
		equip_btns[0].pressed.emit()
		_assert(gm.run_state.equipped_core_relic_id == "core_fire", "点击【切换装备】成功将出战核心切换为火核")
	gm.overlay_view.overlay_closed.emit()

	# 4) 宝箱预览与【跳过 / 不拿】验证
	var relics_before_treasure: int = gm.run_state.relics.size()
	gm.overlay_view.show_treasure(gm.run_state)
	_assert(gm.run_state.relics.size() == relics_before_treasure, "打开宝箱先预览遗物，未点击前不强制入包")
	var skip_btn: Button = gm.overlay_view.find_child("TreasureSkipButton", true, false) as Button
	_assert(skip_btn != null, "宝箱界面提供【跳过 / 不拿】按钮")
	if skip_btn != null:
		skip_btn.pressed.emit()
	_assert(gm.run_state.relics.size() == relics_before_treasure and not gm.overlay_view.visible,
		"点击宝箱【跳过 / 不拿】成功放弃遗物并返回地图")

	# 再次打开宝箱点击【拿取此遗物】
	gm.overlay_view.show_treasure(gm.run_state)
	var take_btn: Button = gm.overlay_view.find_child("TreasureTakeButton", true, false) as Button
	_assert(take_btn != null, "宝箱界面提供【拿取此遗物】按钮")
	if take_btn != null:
		take_btn.pressed.emit()
	_assert(gm.run_state.relics.size() == relics_before_treasure + 1, "点击【拿取此遗物】成功收入遗物")

	gm.queue_free()
