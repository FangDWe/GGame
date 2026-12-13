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
	print("  Godot 4.7 2D 肉鸽卡牌灰盒原型 v2.0 —— 全量自动化验收测试")
	print("============================================================")

	_test_mesh_map_corruption_delay_and_boss_weaken()
	_test_deck_collection_and_20_15_modes()
	_test_core_relics_and_shop_rotation()
	_test_combat_core_and_six_statuses_v2()
	_test_water_fire_gauge_and_wood_physical_core_relics()
	_test_all_eight_attribute_engines_and_drop_rates()
	_test_ultimate_out_of_turn_and_corruption_event()
	_test_action_events_and_vfx_layer()
	_test_main_scene_v2_end_to_end()

	print("============================================================")
	print("验收汇总：通过 %d 项，失败 %d 项" % [_passed, _failed])
	if _failed > 0:
		for f: String in _failures:
			printerr("  [FAIL] %s" % f)
		quit(1)
	else:
		print("ALL V2.0 TESTS PASSED!")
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
	p_is_zombie: bool = false
) -> EnemyData:
	var e := EnemyData.new()
	e.id = p_id
	e.enemy_name = p_name
	e.max_hp = p_hp
	e.is_zombie = p_is_zombie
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


func _has_event_type(events: Array[Dictionary], evt_type: String) -> bool:
	for e: Dictionary in events:
		if str(e.get("type", "")) == evt_type:
			return true
	return false


# ============================================================
# 1. 网状一笔画地图、腐化后置与削弱精英削弱 Boss
# ============================================================
func _test_mesh_map_corruption_delay_and_boss_weaken() -> void:
	print("\n[1] 测试网状一笔画地图、腐化事件后置与削弱精英削弱 Boss...")
	var m := MeshMap.new(5)
	_assert(m.nodes.size() == 12, "网状地图包含 12 个连通节点")
	_assert(m.start_node_ids.size() == 3, "网状地图提供 3 个可选起点（%s）" % str(m.start_node_ids))
	_assert(m.get_node_count_by_type(GameEnums.NodeType.ELITE_WEAKEN) >= 2, "节点覆盖至少 2 个削弱精英")
	_assert(m.get_node_count_by_type(GameEnums.NodeType.SHOP) >= 2, "节点覆盖至少 2 个商店支持核心遗物轮换")
	for sid: int in m.start_node_ids:
		_assert(m.has_valid_path_of_length(sid, 6), "起点 #%d 存在长度 >= 6 的合法一笔画路径" % sid)

	# 一笔画不可回头 & 5 节点解锁 Boss
	var start_id: int = m.start_node_ids[0]
	_assert(m.move_to(start_id), "成功选择起点 #%d" % start_id)
	_assert(not m.can_move_to(start_id), "已走节点永久封闭不可回头")
	for step: int in range(2, 6):
		var avail: Array[int] = m.get_available_node_ids()
		_assert(not avail.is_empty() and not avail.has(start_id), "第 %d 步有未访邻接且不可回头" % step)
		_assert(m.move_to(avail[0]), "推进到第 %d 节点" % step)
		if step < 5:
			_assert(not m.can_challenge_boss(), "走满 %d/5 节点时尚未解锁 Boss" % step)
		else:
			_assert(m.can_challenge_boss(), "走满 5/5 节点立刻解锁【直接挑战 Boss】")

	# 腐化事件后置检查（visited_count < 2 绝不刷腐化；>= 2 正常出现）
	for tier: int in range(0, 6):
		var enc_v0: Dictionary = ContentDB.create_normal_encounter(tier, 0)
		var enc_v1: Dictionary = ContentDB.create_normal_encounter(tier, 1)
		_assert(int(enc_v0["event"]) == GameEnums.BattleEvent.NONE, "腐化后置：visited=0 tier=%d 不刷腐化" % tier)
		_assert(int(enc_v1["event"]) == GameEnums.BattleEvent.NONE, "腐化后置：visited=1 tier=%d 不刷腐化" % tier)
	var enc_v2_corrupt: Dictionary = ContentDB.create_normal_encounter(1, 2)
	var enc_v3_corrupt: Dictionary = ContentDB.create_normal_encounter(3, 3)
	_assert(int(enc_v2_corrupt["event"]) == GameEnums.BattleEvent.CORRUPTION, "visited=2 tier=1 正常刷出腐化事件")
	_assert(int(enc_v3_corrupt["event"]) == GameEnums.BattleEvent.CORRUPTION, "visited=3 tier=3 正常刷出腐化事件")

	# 削弱精英削弱 Boss
	var b0_enc: Dictionary = ContentDB.create_boss_encounter(0)
	var b1_enc: Dictionary = ContentDB.create_boss_encounter(1)
	var b2_enc: Dictionary = ContentDB.create_boss_encounter(2)
	var b0: EnemyData = (b0_enc["enemies"] as Array)[0] as EnemyData
	var b1: EnemyData = (b1_enc["enemies"] as Array)[0] as EnemyData
	var b2: EnemyData = (b2_enc["enemies"] as Array)[0] as EnemyData
	_assert(int(b0_enc["event"]) == GameEnums.BattleEvent.CORRUPTION and int(b1_enc["event"]) == GameEnums.BattleEvent.NONE,
		"击杀削弱精英解除 Boss 战腐化事件")
	_assert(b1.max_hp < b0.max_hp and b2.max_hp < b1.max_hp,
		"击杀削弱精英逐级降低 Boss 最大生命（%d -> %d -> %d）" % [b0.max_hp, b1.max_hp, b2.max_hp])
	_assert(int(b1.intents[0]["value"]) < int(b0.intents[0]["value"]), "击杀削弱精英降低 Boss 攻击力")


# ============================================================
# 2. 自由编组 20/15 大小牌库（无删牌）
# ============================================================
func _test_deck_collection_and_20_15_modes() -> void:
	print("\n[2] 测试自由编组 20/15 大小牌库与收藏池...")
	var rs := RunState.new()
	rs.init_starter_collection(ContentDB.create_starter_deck())

	_assert(rs.collection.size() == 15, "初始收藏池为 15 张牌")
	_assert(rs.get_active_deck().size() == 15, "开局激活牌库直接满足最小 15 张")
	_assert(rs.deck_size_mode == RunState.DECK_SIZE_LARGE, "默认进入 20 张大牌库模式便于前期过渡")

	# 取消删牌校验
	rs.remove_card_at(0)
	_assert(rs.collection.size() == 15, "v2.0 取消删牌：remove_card_at 不移除收藏池卡牌")

	# 添 7 张卡入收藏池 -> 收藏 22 张，20 张大牌库自动编满 20 张
	for _i: int in range(7):
		rs.add_card(_card("tidal_pulse"))
	_assert(rs.collection.size() == 22, "获得 7 张新卡后收藏池达到 22 张")
	_assert(rs.get_active_deck().size() == 20, "20 张大牌库模式下自动编入至上限 20 张")

	# 切换为 15 张小牌库模式（无额外数值补偿）
	var hp_before: int = rs.player_hp
	var gold_before: int = rs.gold
	rs.set_deck_size_mode(RunState.DECK_SIZE_SMALL)
	_assert(rs.deck_size_mode == 15 and rs.get_active_deck().size() == 15, "切换小牌库模式自动裁至 15 张")
	_assert(rs.player_hp == hp_before and rs.gold == gold_before, "切换大小牌库无额外血量/金币补偿")

	# 15/15 状态下自由换牌：不能超出上限，先移出 1 张再换入未激活收藏卡
	var inactive_uid: int = -1
	for c: CardData in rs.collection:
		if not rs.is_card_active(c.uid):
			inactive_uid = c.uid
			break
	_assert(inactive_uid > 0, "存在未编入的收藏池卡牌")
	_assert(not rs.toggle_card_in_deck(inactive_uid), "满 15/15 上限时禁止直接新增激活牌")
	var removed_uid: int = rs.active_card_uids[0]
	_assert(rs.toggle_card_in_deck(removed_uid) and not rs.is_card_active(removed_uid), "成功移出 1 张激活牌")
	_assert(not rs.can_confirm_deck(), "少于 15 张时 can_confirm_deck() 返回 false")
	_assert(rs.toggle_card_in_deck(inactive_uid) and rs.is_card_active(inactive_uid), "成功换入收藏池新卡")
	_assert(rs.can_confirm_deck() and rs.get_active_deck().size() == 15, "换牌后恢复 15 张可确认出战")

	# 进战斗校验抽牌堆 + 手牌 == 当前激活牌库（分别验证 15 张与 18 张）
	var dummy := _make_custom_enemy("d_deck", "木桩", 50, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0)])
	var eng15 := CombatEngine.new()
	eng15.start_battle(rs, {"enemies": [dummy], "event": GameEnums.BattleEvent.NONE, "title": "15牌测试"})
	_assert(eng15.hand.size() + eng15.draw_pile.size() == 15, "小牌库模式进入战斗牌堆严格为 15 张")

	rs.set_deck_size_mode(RunState.DECK_SIZE_LARGE)
	var added_cnt: int = 0
	for c2: CardData in rs.collection:
		if not rs.is_card_active(c2.uid) and added_cnt < 3:
			rs.toggle_card_in_deck(c2.uid)
			added_cnt += 1
	_assert(rs.get_active_deck().size() == 18, "切回大牌库模式并自由增编至 18 张")
	var eng18 := CombatEngine.new()
	eng18.start_battle(rs, {"enemies": [dummy], "event": GameEnums.BattleEvent.NONE, "title": "18牌测试"})
	_assert(eng18.hand.size() + eng18.draw_pile.size() == 18, "大牌库 18 张进入战斗牌堆严格为 18 张")


# ============================================================
# 3. 4 个属性核心遗物 & 商店轮换
# ============================================================
func _test_core_relics_and_shop_rotation() -> void:
	print("\n[3] 测试 4 个属性核心遗物开局 4 选 1 与商店 2 选 1 轮换...")
	var cores: Array[Dictionary] = ContentDB.get_core_relics()
	_assert(cores.size() == 4, "ContentDB 提供 4 个属性核心遗物")

	var rs := RunState.new()
	_assert(rs.choose_starting_relic("core_water") and rs.starting_relic_chosen and rs.has_relic("core_water"),
		"开局 4 选 1 成功选择水核遗物 core_water")
	_assert(rs.get_unowned_core_relics().size() == 3, "选完起始核心后剩余 3 种未拥有核心遗物")

	# 第 1 次进店：最多 2 种且不含已拥有的 core_water
	var shop1: Array[Dictionary] = rs.get_shop_core_relic_offers(2)
	_assert(shop1.size() == 2, "第 1 次进店展示 2 种未拥有核心遗物")
	var s1_ids: Array[String] = [str(shop1[0]["id"]), str(shop1[1]["id"])]
	_assert(not s1_ids.has("core_water") and s1_ids[0] != s1_ids[1], "商店核心遗物排重且不包含已拥有遗物")

	# 买走第 1 个 -> 剩 2 种未拥有
	_assert(rs.add_relic(shop1[0]), "第 1 次进店成功购买核心遗物 %s" % s1_ids[0])
	var shop2: Array[Dictionary] = rs.get_shop_core_relic_offers(2)
	_assert(shop2.size() == 2 and not rs.has_relic(str(shop2[0]["id"])) and not rs.has_relic(str(shop2[1]["id"])),
		"第 2 次进店仅刷出剩余 2 种未拥有核心遗物")

	# 买走第 2 个 -> 剩 1 种未拥有
	_assert(rs.add_relic(shop2[0]), "第 2 次进店成功购买核心遗物 %s" % str(shop2[0]["id"]))
	var shop3: Array[Dictionary] = rs.get_shop_core_relic_offers(2)
	_assert(shop3.size() == 1 and not rs.has_relic(str(shop3[0]["id"])), "第 3 次进店仅刷出最后 1 种未拥有核心遗物")

	# 买齐第 4 个 -> 不再刷出
	_assert(rs.add_relic(shop3[0]), "第 3 次进店买齐全部 4 种核心遗物")
	_assert(rs.get_shop_core_relic_offers(2).is_empty(), "4 种核心遗物集齐后商店不再刷出核心遗物")


# ============================================================
# 4. 战斗底座 & 6 种控制/异常状态（v2.0 中毒不衰减 + 多段流血）
# ============================================================
func _test_combat_core_and_six_statuses_v2() -> void:
	print("\n[4] 测试战斗底座与 6 种控制/异常状态（v2.0 规则）...")
	var rs := RunState.new()
	rs.init_starter_collection(ContentDB.create_starter_deck())
	var enemy := _make_custom_enemy("e_base", "测试靶", 120, [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 20, -1, 0, "重击 20"),
		_make_intent(GameEnums.EnemyIntentType.DEFEND, 20, -1, 0, "铁壁 +20"),
	])
	var eng := CombatEngine.new()
	eng.start_battle(rs, {"enemies": [enemy], "event": GameEnums.BattleEvent.NONE, "title": "基础与异常测试"})

	# 底座：3 能量、5 手牌、护甲抵伤
	_assert(eng.energy == 3 and eng.hand.size() == 5, "开局 3 能量抽 5 手牌")
	eng.hand = [_card("basic_defend")]
	eng.play_card(0, 0)
	_assert(eng.player.block == 5 and eng.energy == 2, "打出基础防御 +5 甲扣 1 能量")

	# FREEZE：冻结敌方跳过行动
	eng.enemies[0].add_status(GameEnums.Status.FREEZE, 1)
	var hp0: int = eng.player.hp
	eng.end_player_turn()
	_assert(eng.player.hp == hp0 and eng.enemies[0].get_status(GameEnums.Status.FREEZE) == 0,
		"FREEZE 跳过敌方行动并消耗 1 层")

	# SILENCE：玩家仅能打 is_basic_attack，敌方非攻击意图转 5 伤
	eng.hand = [_card("basic_strike"), _card("basic_defend"), _card("water_bolt")]
	eng.energy = 3
	eng.player.add_status(GameEnums.Status.SILENCE, 1)
	_assert(eng.can_play_card(0) and not eng.can_play_card(1) and not eng.can_play_card(2),
		"SILENCE 下玩家仅可打基础攻击牌")
	eng.enemies[0].add_status(GameEnums.Status.SILENCE, 1)
	var hp_pre_sil: int = eng.player.hp
	eng.end_player_turn()
	_assert(eng.player.hp == hp_pre_sil - 5 and eng.enemies[0].block == 0,
		"SILENCE 下敌方原防御意图强制转为 5 伤基础攻击")

	# POISON v2.0：每层 -5%，12 层叠满 -60%，且每回合不衰减！
	var e_p := _make_custom_enemy("ep2", "毒靶", 100, [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 20, -1, 0, "重击 20"),
		_make_intent(GameEnums.EnemyIntentType.DEFEND, 20, -1, 0, "铁壁 +20"),
	])
	var eng_p := CombatEngine.new()
	eng_p.start_battle(rs, {"enemies": [e_p], "event": GameEnums.BattleEvent.NONE, "title": "中毒v2测试"})
	eng_p.enemies[0].add_status(GameEnums.Status.POISON, 6) # -30% -> 20 * 0.7 = 14
	var hp_p0: int = eng_p.player.hp
	eng_p.end_player_turn()
	_assert(eng_p.player.hp == hp_p0 - 14, "POISON 6 层降低敌攻 30%（20 -> 14）")
	_assert(eng_p.enemies[0].get_status(GameEnums.Status.POISON) == 6, "POISON 每回合不衰减（仍为 6 层）")

	eng_p.enemies[0].add_status(GameEnums.Status.POISON, 9) # 共 15 层，应封顶 12 层 -60% -> 20 * 0.4 = 8
	eng_p.end_player_turn()
	_assert(eng_p.enemies[0].block == 8, "POISON 15 层封顶 -60% 护甲（20 -> 8）")
	_assert(eng_p.enemies[0].get_status(GameEnums.Status.POISON) == 15, "POISON 再次回合末仍不衰减（15 层）")

	# BURN：回合末 DoT 伤害且衰减 -1
	eng_p.enemies[0].add_status(GameEnums.Status.BURN, 4)
	var e_hp_b: int = eng_p.enemies[0].hp
	eng_p.end_player_turn()
	_assert(eng_p.enemies[0].hp == e_hp_b - 4 and eng_p.enemies[0].get_status(GameEnums.Status.BURN) == 3,
		"BURN 回合末造成 4 点 DoT 伤害并衰减为 3 层")

	# HALLUCINATION：多目标随机命中
	var ea := _make_custom_enemy("ha", "幻A", 200, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0)])
	var eb := _make_custom_enemy("hb", "幻B", 200, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0)])
	var eng_h := CombatEngine.new()
	eng_h.start_battle(rs, {"enemies": [ea, eb], "event": GameEnums.BattleEvent.NONE, "title": "幻觉测试"})
	eng_h.player.add_status(GameEnums.Status.HALLUCINATION, 3)
	var hit_a: bool = false
	var hit_b: bool = false
	for _k: int in range(25):
		eng_h.energy = 3
		eng_h.hand = [_card("basic_strike")]
		var a0: int = eng_h.enemies[0].hp
		var b0: int = eng_h.enemies[1].hp
		eng_h.play_card(0, 0)
		if eng_h.enemies[0].hp < a0:
			hit_a = true
		if eng_h.enemies[1].hp < b0:
			hit_b = true
	_assert(hit_a and hit_b, "HALLUCINATION 多目标随机锁定生效")

	# BLEED + 物理多段连击（triple_slash 3x3 伤，2 层流血每段 +4 -> 每段 7 伤共 21 伤）
	var e_bl := _make_custom_enemy("ebl", "流血多段靶", 100, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0)])
	var eng_bl := CombatEngine.new()
	eng_bl.start_battle(rs, {"enemies": [e_bl], "event": GameEnums.BattleEvent.NONE, "title": "流血连击测试"})
	eng_bl.enemies[0].add_status(GameEnums.Status.BLEED, 2)
	eng_bl.hand = [_card("triple_slash")]
	eng_bl.energy = 3
	eng_bl.play_card(0, 0)
	_assert(eng_bl.enemies[0].hp == 100 - 21, "物理 3 段连击每段独立享受 2 层流血增伤（(3+4)*3=21）")


# ============================================================
# 5. 水/火 4 点计数槽（与 3 点遗物）+ 木/物理核心遗物 + 火直燃 + 木核爆
# ============================================================
func _test_water_fire_gauge_and_wood_physical_core_relics() -> void:
	print("\n[5] 测试水/火 4/3 点计数槽、木/物理核心遗物、火直燃与木核爆...")
	var rs := RunState.new()
	rs.init_starter_collection(ContentDB.create_starter_deck())

	# 5.1 无核遗物：水/火阈值均为 4，普通水/火牌仅涨计数不直出异常
	var e1 := _make_custom_enemy("g1", "计数靶", 200, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0)])
	var eng := CombatEngine.new()
	eng.start_battle(rs, {"enemies": [e1], "event": GameEnums.BattleEvent.NONE, "title": "计数测试"})
	_assert(eng.get_water_threshold() == 4 and eng.get_fire_threshold() == 4, "无核心遗物时水/火计数阈值均为 4")

	# 打 1 次水流箭 (+2水计数) -> 2/4 不冻结
	eng.hand = [_card("water_bolt"), _card("water_bolt")]
	eng.energy = 3
	eng.play_card(0, 0)
	_assert(eng.enemies[0].water_gauge == 2 and eng.enemies[0].get_status(GameEnums.Status.FREEZE) == 0,
		"水流箭 1 次：水计数 2/4，未直接冻结")
	# 打第 2 次水流箭 (+2水计数) -> 满 4 触发 1 层冻结，计数归 0
	eng.play_card(0, 0)
	_assert(eng.enemies[0].water_gauge == 0 and eng.enemies[0].get_status(GameEnums.Status.FREEZE) == 1,
		"水流箭 2 次：水计数满 4 触发 1 层冻结并扣清槽位")

	# 测试水计数溢出保留：先加 3 再打 +2 -> 5-4=1 溢出保留 + 1 冻结
	eng.enemies[0].statuses.clear()
	eng.enemies[0].water_gauge = 3
	eng.hand = [_card("water_bolt")]
	eng.energy = 3
	eng.play_card(0, 0)
	_assert(eng.enemies[0].get_status(GameEnums.Status.FREEZE) == 1 and eng.enemies[0].water_gauge == 1,
		"水计数溢出保留：3+2=5 触发 1 层冻结并保留 1 点溢出")

	# 火计数：1 次火星矢 (+2火计数) 不燃烧，2 次满 4 触发 2 层燃烧
	eng.hand = [_card("ember_dart"), _card("ember_dart")]
	eng.energy = 3
	eng.play_card(0, 0)
	_assert(eng.enemies[0].fire_gauge == 2 and eng.enemies[0].get_status(GameEnums.Status.BURN) == 0,
		"火星矢 1 次：火计数 2/4，未直接燃烧")
	eng.play_card(0, 0)
	_assert(eng.enemies[0].fire_gauge == 0 and eng.enemies[0].get_status(GameEnums.Status.BURN) == 2,
		"火星矢 2 次：火计数满 4 触发 2 层燃烧")

	# 火系直接附着燃烧卡（泼油引燃 0伤+4燃烧 / 火葬重击 2费9伤+4燃烧）
	var ignite: CardData = _card("ignite_oil")
	_assert(ignite != null and ignite.damage == 0 and ignite.apply_status == GameEnums.Status.BURN and ignite.status_stacks == 4,
		"火系存在 0 伤直接附着燃烧的专属卡【泼油引燃】")
	eng.hand = [ignite]
	eng.energy = 3
	eng.play_card(0, 0)
	_assert(eng.enemies[0].get_status(GameEnums.Status.BURN) == 6, "直燃卡【泼油引燃】直接附加 4 层燃烧（2 -> 6）")

	# 5.2 装备全部 4 个核心遗物测试（水/火阈值降为 3 + 溢出保留，木毒 +1，物理流血 +1）
	var rs_core := RunState.new()
	rs_core.init_starter_collection(ContentDB.create_starter_deck())
	for cr: Dictionary in ContentDB.get_core_relics():
		rs_core.add_relic(cr)

	var e2 := _make_custom_enemy("g2", "核心遗物靶", 200, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0)])
	var eng_c := CombatEngine.new()
	eng_c.start_battle(rs_core, {"enemies": [e2], "event": GameEnums.BattleEvent.NONE, "title": "核心遗物测试"})
	_assert(eng_c.get_water_threshold() == 3 and eng_c.get_fire_threshold() == 3,
		"持有水核/火核遗物后水/火计数阈值均降至 3")

	# 水核：打 2 次 +2 = 4 -> 满 3 触发 1 冻结并留 1 溢出
	eng_c.hand = [_card("water_bolt"), _card("water_bolt")]
	eng_c.energy = 3
	eng_c.play_card(0, 0)
	eng_c.play_card(0, 0)
	_assert(eng_c.enemies[0].get_status(GameEnums.Status.FREEZE) == 1 and eng_c.enemies[0].water_gauge == 1,
		"水核遗物生效：2+2=4 在阈值 3 下触发 1 层冻结并保留 1 点溢出")

	# 火核：打 2 次 +2 = 4 -> 满 3 触发 2 层燃烧并留 1 溢出
	eng_c.hand = [_card("ember_dart"), _card("ember_dart")]
	eng_c.energy = 3
	eng_c.play_card(0, 0)
	eng_c.play_card(0, 0)
	_assert(eng_c.enemies[0].get_status(GameEnums.Status.BURN) == 2 and eng_c.enemies[0].fire_gauge == 1,
		"火核遗物生效：2+2=4 在阈值 3 下触发 2 层燃烧并保留 1 点溢出")

	# 木核：毒棘刺原本 2 层中毒 -> +1 变 3 层
	eng_c.hand = [_card("venom_thorn")]
	eng_c.energy = 3
	eng_c.play_card(0, 0)
	_assert(eng_c.enemies[0].get_status(GameEnums.Status.POISON) == 3, "木核遗物生效：每次中毒额外 +1（2 -> 3）")

	# 物理核：割脉猛击原本 4 层流血 -> +1 变 5 层
	eng_c.hand = [_card("artery_cut")]
	eng_c.energy = 3
	eng_c.play_card(0, 0)
	_assert(eng_c.enemies[0].get_status(GameEnums.Status.BLEED) == 5, "物理核遗物生效：每次流血额外 +1（4 -> 5）")

	# 木系核爆大数字：cataclysm_bloom（10 基础 + 3*中毒层数），先给 10 层毒 -> 10+30=40 伤 + 5流血*2=50 伤 -> is_big_hit=true
	eng_c.enemies[0].statuses.clear()
	eng_c.enemies[0].add_status(GameEnums.Status.POISON, 10)
	eng_c.clear_recent_events()
	eng_c.hand = [_card("cataclysm_bloom")]
	eng_c.energy = 3
	var hp_pre_nuke: int = eng_c.enemies[0].hp
	eng_c.play_card(0, 0)
	_assert(eng_c.enemies[0].hp == hp_pre_nuke - 40, "木系核爆【森罗核爆】按 10 层毒轰出 40 点大数字（10 + 10*3）")
	var big_hit_emitted: bool = false
	for ev: Dictionary in eng_c.recent_events:
		if str(ev.get("type", "")) == "damage" and bool(ev.get("is_big_hit", false)):
			big_hit_emitted = true
	_assert(big_hit_emitted, "大数字重击正确发出 is_big_hit=true 伤害动画事件")


# ============================================================
# 6. 全部 8 张属性专属过牌/能力卡逐一断言 + 掉率权重统计
# ============================================================
func _test_all_eight_attribute_engines_and_drop_rates() -> void:
	print("\n[6] 测试全部 8 张属性专属过牌/能力卡与精英/商店掉率权重...")
	var rs := RunState.new()
	rs.init_starter_collection(ContentDB.create_starter_deck())

	# --- 6.1 fire_draw（被燃烧敌攻击抽1且下回合不清空手牌 + 燃烧伤害转 ×0.5 护甲）---
	var e_fd := _make_custom_enemy("efd", "火试怪", 80, [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 6, -1, 0, "普攻 6"),
	])
	var eng_fd := CombatEngine.new()
	eng_fd.start_battle(rs, {"enemies": [e_fd], "event": GameEnums.BattleEvent.NONE, "title": "fire_draw"})
	eng_fd.hand = [_engine_card("fire_draw")]
	eng_fd.energy = 3
	eng_fd.play_card(0, 0)
	_assert(eng_fd.has_engine("fire_draw"), "成功激活【火过牌】fire_draw")
	eng_fd.enemies[0].add_status(GameEnums.Status.BURN, 6) # 回合末造成 6 燃烧伤 -> 玩家获 floor(6*0.5)=3 护甲
	eng_fd.end_player_turn()
	# 敌方回合：燃烧敌攻击玩家 -> 抽 1 张卡入 hand；敌方回合末燃烧 6 伤 -> 玩家获 3 甲；下回合初不清空该手牌，再抽 5 张 = 6 张手牌，且保留 3 甲
	_assert(eng_fd.hand.size() == 6, "fire_draw：被燃烧敌攻击抽 1 张卡且回合开始不清空手牌（1+5=6 张）")
	_assert(eng_fd.player.block == 3, "fire_draw：敌人受 6 点燃烧伤害转化为 3 点护甲（6×0.5）供下回合使用")

	# --- 6.2 fire_power（附加燃烧回 +1 能量 + 燃烧伤害 ×2）---
	var e_fp := _make_custom_enemy("efp", "火能怪", 80, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0)])
	var eng_fp := CombatEngine.new()
	eng_fp.start_battle(rs, {"enemies": [e_fp], "event": GameEnums.BattleEvent.NONE, "title": "fire_power"})
	eng_fp.hand = [_engine_card("fire_power")]
	eng_fp.energy = 3
	eng_fp.play_card(0, 0) # 2费 -> 剩 1 能量
	_assert(eng_fp.has_engine("fire_power") and eng_fp.energy == 1, "成功激活【火能力】fire_power")
	# 途径 1：直燃卡 ignite_oil (1费) -> 扣 1 回 1 = 仍为 1 能量
	eng_fp.hand = [_card("ignite_oil")]
	eng_fp.play_card(0, 0)
	_assert(eng_fp.energy == 1 and eng_fp.enemies[0].get_status(GameEnums.Status.BURN) == 4,
		"fire_power：直燃卡附加燃烧立刻回复 +1 能量")
	# 途径 2：火计数满触发燃烧 -> 再次回 +1 能量
	eng_fp.enemies[0].fire_gauge = 2
	eng_fp.hand = [_card("ember_dart")] # 1费，满4触发燃烧 -> 1 - 1 + 1 = 1
	eng_fp.play_card(0, 0)
	_assert(eng_fp.energy == 1 and eng_fp.enemies[0].get_status(GameEnums.Status.BURN) == 6,
		"fire_power：火计数满触发燃烧同样回复 +1 能量")
	# 燃烧伤害 ×2：6 层燃烧 -> 造成 12 点伤害！
	var e_fp_hp0: int = eng_fp.enemies[0].hp
	eng_fp.end_player_turn()
	_assert(eng_fp.enemies[0].hp == e_fp_hp0 - 12, "fire_power：敌人 6 层燃烧伤害翻倍为 12 点")

	# --- 6.3 water_draw + water_power（冻结扩散水计数 + 击杀冻结转移 + 敌入冻结抽1回1含转移 + 下回合含刚解冻抽×2）---
	var ew1 := _make_custom_enemy("ew1", "冰靶1", 10, [_make_intent(GameEnums.EnemyIntentType.ATTACK, 8, -1, 0, "砍 8")])
	var ew2 := _make_custom_enemy("ew2", "冰靶2", 50, [_make_intent(GameEnums.EnemyIntentType.ATTACK, 8, -1, 0, "砍 8")])
	var ew3 := _make_custom_enemy("ew3", "冰靶3", 50, [_make_intent(GameEnums.EnemyIntentType.ATTACK, 8, -1, 0, "砍 8")])
	var eng_w := CombatEngine.new()
	eng_w.start_battle(rs, {"enemies": [ew1, ew2, ew3], "event": GameEnums.BattleEvent.NONE, "title": "水双引擎"})
	eng_w.hand = [_engine_card("water_draw"), _engine_card("water_power")]
	eng_w.energy = 5
	eng_w.play_card(0, 0)
	eng_w.play_card(0, 0)
	_assert(eng_w.has_engine("water_draw") and eng_w.has_engine("water_power"), "成功激活 water_draw 与 water_power")

	# 冻结 ew1：应触发 water_draw（+1抽 +1能）+ water_power（周围 ew2, ew3 各 +1 水计数）
	eng_w.clear_recent_events()
	eng_w.hand = [_card("glacial_seal")] # 2费直接冻结 ew1
	eng_w.energy = 3
	eng_w.play_card(0, 0) # 3 - 2 + 1 = 2 能量，手牌 0 -> 抽 1 张
	_assert(eng_w.enemies[0].get_status(GameEnums.Status.FREEZE) == 1, "ew1 进入冻结")
	_assert(eng_w.energy == 2 and eng_w.hand.size() == 1, "water_draw：敌人进入冻结立刻抽 1 张并回 1 能量")
	_assert(eng_w.enemies[1].water_gauge == 1 and eng_w.enemies[2].water_gauge == 1,
		"water_power：ew1 冻结后周围敌人 ew2/ew3 各 +1 水计数")
	_assert(_has_event_type(eng_w.recent_events, "water_splash"), "发出 water_splash 寒气扩散动画事件")

	# 击杀被冻结的 ew1：water_power 转移 1 层冻结给另一存活敌（ew2），且触发 water_draw（再抽 1 回 1）和 freeze_transfer 事件！
	eng_w.clear_recent_events()
	var kill_card: CardData = _card("basic_strike")
	kill_card.damage = 15
	eng_w.hand = [kill_card]
	eng_w.energy = 2
	eng_w.play_card(0, 0) # 2 - 1 + 1(冻结转移触发water_draw) = 2 能量，手牌 0 -> 抽 1 张
	_assert(not eng_w.enemies[0].is_alive(), "已击杀冻结中的 ew1")
	_assert(eng_w.enemies[1].get_status(GameEnums.Status.FREEZE) == 1, "water_power：冻结转移至存活敌人 ew2")
	_assert(eng_w.enemies[2].water_gauge == 2, "转移冻结再次触发周围水计数扩散（ew3 1 -> 2）")
	_assert(eng_w.energy == 2 and eng_w.hand.size() == 1, "water_draw：冻结转移同样触发抽 1 张回 1 能量")
	_assert(_has_event_type(eng_w.recent_events, "freeze_transfer"), "发出 freeze_transfer 冻结转移动画事件")

	# 测试下回合开始：ew2 在敌方回合跳过并解除冻结（was_frozen_this_cycle=true），ew3 也设为 2 层冻结（回合末仍冻结）
	# 下回合开始应统计 cnt=2（1个刚解冻 + 1个仍冻结）-> 额外抽 2*2=4 张，总计 5+4=9 张！
	eng_w.enemies[2].add_status(GameEnums.Status.FREEZE, 2)
	eng_w.end_player_turn()
	_assert(eng_w.enemies[1].get_status(GameEnums.Status.FREEZE) == 0, "ew2 在敌方回合跳过并刚解除冻结")
	_assert(eng_w.enemies[2].get_status(GameEnums.Status.FREEZE) == 1, "ew3 仍处于冻结状态")
	_assert(eng_w.hand.size() == 9, "water_draw：下回合开始统计刚解冻+仍冻结共 2 名敌人，抽 5+4=9 张牌")

	# --- 6.4 wood_draw + wood_power（毒>10抽卡 + 乘算减伤50% + 毒层×5%增伤 + 全攻击额外+1毒）---
	var e_wd := _make_custom_enemy("ewd", "毒王", 200, [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 20, -1, 0, "猛击 20"),
	])
	var eng_wd := CombatEngine.new()
	eng_wd.start_battle(rs, {"enemies": [e_wd], "event": GameEnums.BattleEvent.NONE, "title": "木双引擎"})
	eng_wd.hand = [_engine_card("wood_draw"), _engine_card("wood_power")]
	eng_wd.energy = 5
	eng_wd.play_card(0, 0)
	eng_wd.play_card(0, 0)
	_assert(eng_wd.has_engine("wood_draw") and eng_wd.has_engine("wood_power"), "成功激活 wood_draw 与 wood_power")

	# 10 层毒（不满足 >10）：不触发 wood_draw；基础打击 6 伤 -> 增伤 floor(6 * (1 + 10*0.05)) = 9 伤，且全攻击额外 +1 毒（10 -> 11）
	eng_wd.enemies[0].add_status(GameEnums.Status.POISON, 10)
	eng_wd.hand = [_card("basic_strike")]
	eng_wd.energy = 3
	var wd_hp0: int = eng_wd.enemies[0].hp
	eng_wd.play_card(0, 0)
	_assert(eng_wd.enemies[0].hp == wd_hp0 - 9, "wood_power：对 10 层中毒敌人增伤 +50%（6 -> 9）")
	_assert(eng_wd.enemies[0].get_status(GameEnums.Status.POISON) == 11, "wood_power：我方攻击牌额外施加 1 层中毒（10 -> 11）")
	_assert(eng_wd.hand.size() == 0, "wood_draw：攻击时目标中毒=10（未 >10），不抽卡")

	# 现在目标 11 层毒（>10）：再打 1 张基础打击应触发 wood_draw 抽 1 张卡
	eng_wd.hand = [_card("basic_strike")]
	eng_wd.energy = 3
	eng_wd.play_card(0, 0)
	_assert(eng_wd.hand.size() == 1, "wood_draw：攻击中毒 >10（11层）的敌人成功抽 1 张卡")
	_assert(eng_wd.enemies[0].get_status(GameEnums.Status.POISON) == 12, "攻击再次额外 +1 毒至 12 层")

	# 敌方 12 层中毒（-60% -> 20*0.4=8）再与 wood_power 50% 乘算 -> floor(20 * 0.4 * 0.5) = 4 伤！
	var p_hp_wd: int = eng_wd.player.hp
	eng_wd.end_player_turn()
	_assert(eng_wd.player.hp == p_hp_wd - 4,
		"wood_power：12 层中毒(-60%)与木能力(-50%)乘算减伤（20 * 0.4 * 0.5 = 4 伤）")

	# --- 6.5 physical_draw + physical_power（每累计4流血抽1 + 击杀向上取整回血上限12/+1能/抽卡上限5）---
	var e_ph1 := _make_custom_enemy("eph1", "流血靶1", 10, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0)])
	var e_ph2 := _make_custom_enemy("eph2", "流血靶2", 10, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0)])
	var eng_ph := CombatEngine.new()
	rs.player_hp = 30
	eng_ph.start_battle(rs, {"enemies": [e_ph1, e_ph2], "event": GameEnums.BattleEvent.NONE, "title": "物理双引擎"})
	eng_ph.hand = [_engine_card("physical_draw"), _engine_card("physical_power")]
	eng_ph.energy = 5
	eng_ph.play_card(0, 0)
	eng_ph.play_card(0, 0)
	_assert(eng_ph.has_engine("physical_draw") and eng_ph.has_engine("physical_power"),
		"成功激活 physical_draw 与 physical_power")

	# 累计流血抽卡测试：先对存活大血目标叠 3 层不抽，再叠 2 层累计 5 -> 抽 1 留余 1
	eng_ph.enemies[0].hp = 50
	var b3 := CardData.new()
	b3.id = "t_b3"
	b3.card_name = "叠3流血"
	b3.cost = 0
	b3.card_type = GameEnums.CardType.SKILL
	b3.element = GameEnums.Element.PHYSICAL
	b3.apply_status = GameEnums.Status.BLEED
	b3.status_stacks = 3
	var b2 := b3.duplicate_card()
	b2.status_stacks = 2
	eng_ph.hand = [b3, b2]
	eng_ph.energy = 3
	eng_ph.play_card(0, 0)
	_assert(eng_ph.hand.size() == 1 and eng_ph.physical_bleed_counter == 3, "physical_draw：累计 3 层流血未满 4，不抽牌")
	eng_ph.play_card(0, 0)
	_assert(eng_ph.hand.size() == 1 and eng_ph.physical_bleed_counter == 1, "physical_draw：累计 5 层触发抽 1 张卡并保留余数 1")

	# 击杀流血敌1（当前 5 层流血 -> ceil(5*0.25)=2 血、+1 能量、抽 2 卡）
	eng_ph.enemies[0].hp = 5
	eng_ph.hand = [_card("basic_strike")]
	eng_ph.energy = 2
	var hp_ph_before: int = eng_ph.player.hp
	eng_ph.play_card(0, 0) # 2 - 1 + 1 = 2 能，回 2 血，抽 2 卡
	_assert(eng_ph.player.hp == hp_ph_before + 2, "physical_power：击杀 5 层流血敌向上取整回复 2 点生命")
	_assert(eng_ph.energy == 2 and eng_ph.hand.size() == 2, "physical_power：击杀流血敌 +1 能量并向上取整抽 2 张卡")

	# 击杀流血敌2（60 层流血 -> 验证上限：回血上限 12，抽卡上限 5）
	eng_ph.enemies[1].hp = 5
	eng_ph.enemies[1].add_status(GameEnums.Status.BLEED, 60)
	eng_ph.hand = [_card("basic_strike")]
	eng_ph.energy = 1
	var hp_ph_before2: int = eng_ph.player.hp
	eng_ph.play_card(0, 1)
	_assert(eng_ph.player.hp == hp_ph_before2 + 12, "physical_power：击杀 60 层流血敌回血受上限 12 约束")
	_assert(eng_ph.hand.size() == 5, "physical_power：击杀 60 层流血敌抽卡受上限 5 约束")

	# --- 6.6 精英/商店引擎卡掉率权重高于普通战斗 ---
	var normal_hits: int = 0
	var elite_hits: int = 0
	var shop_hits: int = 0
	var samples: int = 300
	for _s: int in range(samples):
		if _list_has_engine(ContentDB.get_random_reward_cards(3, "NORMAL")):
			normal_hits += 1
		if _list_has_engine(ContentDB.get_random_reward_cards(3, "ELITE")):
			elite_hits += 1
		if _list_has_engine(ContentDB.get_random_reward_cards(4, "SHOP")):
			shop_hits += 1
	_assert(elite_hits > normal_hits * 2 and shop_hits > normal_hits * 2,
		"精英/商店引擎卡掉率显著高于普通战斗（NORMAL=%d/%d, ELITE=%d/%d, SHOP=%d/%d）" % [
			normal_hits, samples, elite_hits, samples, shop_hits, samples,
		])


func _list_has_engine(cards: Array[CardData]) -> bool:
	for c: CardData in cards:
		if c.is_engine_card:
			return true
	return false


# ============================================================
# 7. 职业大招回合外释放 + 腐化事件回归
# ============================================================
func _test_ultimate_out_of_turn_and_corruption_event() -> void:
	print("\n[7] 测试职业大招回合外释放窗口与腐化事件...")
	var rs := RunState.new()
	rs.init_starter_collection(ContentDB.create_starter_deck())

	var heavy := _make_custom_enemy("hv", "巨斧领主", 60, [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 18, -1, 0, "斩首 18"),
	])
	var eng := CombatEngine.new()
	var win_events: Array[bool] = []
	eng.ult_window_changed.connect(func(a: bool, _t: String) -> void: win_events.append(a))
	eng.start_battle(rs, {"enemies": [heavy], "event": GameEnums.BattleEvent.NONE, "title": "大招回归"})

	eng.ult_charge = eng.ult_max
	var hp_before: int = eng.player.hp
	eng.end_player_turn()
	_assert(eng.phase == "ENEMY_ULT_WINDOW" and win_events.size() == 1 and win_events[0] == true,
		"满充能结束回合进入 ENEMY_ULT_WINDOW 并通知 UI")

	eng.clear_recent_events()
	_assert(eng.cast_ultimate(0), "回合外窗口成功释放职业大招")
	_assert(eng.player.block == 12 and eng.enemies[0].get_status(GameEnums.Status.FREEZE) == 1,
		"回合外大招 +12 护甲并施加 1 层冻结")
	_assert(_has_event_type(eng.recent_events, "ultimate_cast"), "大招释放发出 ultimate_cast 动画事件")

	eng.proceed_enemy_turn()
	_assert(eng.player.hp == hp_before and eng.phase == "PLAYER_TURN",
		"回合外冻结成功打断 18 伤攻击并回到玩家回合")

	# 腐化事件：击杀非僵尸立刻生成腐化僵尸，不提前胜利；击杀僵尸后胜利并回写 HP
	var cultist := _make_custom_enemy("c_v2", "腐化信徒", 5, [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 6, -1, 0, "暗影斩 6"),
	], false)
	var eng_cor := CombatEngine.new()
	rs.player_hp = 54
	eng_cor.start_battle(rs, {
		"enemies": [cultist],
		"event": GameEnums.BattleEvent.CORRUPTION,
		"title": "腐化回归",
	})
	eng_cor.clear_recent_events()
	eng_cor.hand = [_card("basic_strike")]
	eng_cor.energy = 3
	eng_cor.play_card(0, 0)
	_assert(eng_cor.enemies.size() == 2 and eng_cor.enemies[1].enemy_data.is_zombie and eng_cor.phase == "PLAYER_TURN",
		"CORRUPTION 击杀非僵尸立刻生成腐化僵尸且不提前胜利")
	_assert(_has_event_type(eng_cor.recent_events, "corruption_spawn"), "发出 corruption_spawn 动画事件")

	var finisher: CardData = _card("basic_strike")
	finisher.damage = 25
	eng_cor.hand = [finisher]
	eng_cor.energy = 3
	eng_cor.play_card(0, 1)
	_assert(eng_cor.phase == "VICTORY" and eng_cor.enemies.size() == 2 and rs.player_hp == eng_cor.player.hp,
		"击杀腐化僵尸不再生并正确判定 VICTORY、回写玩家生命")


# ============================================================
# 8. 中间动画事件流完整性 & CombatVfxLayer 生命周期/倍速/skip_all 验证
# ============================================================
func _test_action_events_and_vfx_layer() -> void:
	print("\n[8] 测试 12 类战斗中间动画事件流与 CombatVfxLayer...")
	var rs := RunState.new()
	rs.init_starter_collection(ContentDB.create_starter_deck())

	var seen_types: Dictionary = {}
	var e1 := _make_custom_enemy("ae1", "事件靶1", 15, [_make_intent(GameEnums.EnemyIntentType.ATTACK, 6, -1, 0, "斩 6")])
	var e2 := _make_custom_enemy("ae2", "事件靶2", 50, [_make_intent(GameEnums.EnemyIntentType.ATTACK, 6, -1, 0, "斩 6")])
	var eng := CombatEngine.new()
	eng.action_event.connect(func(evt: Dictionary) -> void:
		var t: String = str(evt.get("type", ""))
		if t != "":
			seen_types[t] = true
	)
	eng.start_battle(rs, {"enemies": [e1, e2], "event": GameEnums.BattleEvent.CORRUPTION, "title": "事件流总检"})

	# 触发全部 12 类事件：card_played, block, gauge, status, engine_trigger, water_splash, damage, freeze_transfer, corruption_spawn, enemy_action_start, burn_tick, ultimate_cast
	eng.hand = [_engine_card("water_power"), _card("basic_defend"), _card("water_bolt"), _card("water_bolt"), _card("basic_strike")]
	eng.energy = 10
	eng.play_card(0, 0) # card_played + engine_trigger
	eng.play_card(0, 0) # block
	eng.play_card(0, 0) # damage (15->10) + gauge (2/4)
	eng.play_card(0, 0) # damage (10->5) + gauge triggered + status(freeze) + water_splash
	eng.play_card(0, 0) # 击杀冻结中的 e1 (5->0) -> freeze_transfer + corruption_spawn
	eng.enemies[1].add_status(GameEnums.Status.BURN, 3)
	eng.ult_charge = eng.ult_max
	eng.end_player_turn()
	eng.cast_ultimate(1) # ultimate_cast
	eng.proceed_enemy_turn() # enemy_action_start + burn_tick

	var required_types: Array[String] = [
		"card_played", "damage", "block", "gauge", "status",
		"engine_trigger", "enemy_action_start", "burn_tick",
		"water_splash", "freeze_transfer", "corruption_spawn", "ultimate_cast",
	]
	for req: String in required_types:
		_assert(seen_types.has(req), "CombatEngine 成功发射 action_event 类型: %s" % req)

	# 实例化 CombatVfxLayer，验证挂树、锚点绑定、全 12 类事件入队、倍速切换与 skip_all 零报错
	var vfx := CombatVfxLayer.new()
	root.add_child(vfx)
	vfx.bind_anchors({
		"get_player_center": func() -> Vector2: return Vector2(260, 320),
		"get_enemy_center": func(idx: int) -> Vector2: return Vector2(720 + idx * 140, 300),
		"get_hand_center": func() -> Vector2: return Vector2(520, 620),
		"get_player_control": func() -> Control: return null,
		"get_enemy_control": func(_idx: int) -> Control: return null,
	})
	vfx.speed_scale = 2.0
	_assert(is_equal_approx(vfx.speed_scale, 2.0), "CombatVfxLayer 支持 2.0x 倍速设置")

	var vfx_stats: Dictionary = {"applied": 0, "finished": 0}
	vfx.step_applied.connect(func(_e: Dictionary) -> void: vfx_stats["applied"] = int(vfx_stats["applied"]) + 1)
	vfx.queue_finished.connect(func() -> void: vfx_stats["finished"] = int(vfx_stats["finished"]) + 1)

	vfx.enqueue_events(eng.recent_events)
	_assert(vfx.is_playing(), "入队事件后 CombatVfxLayer.is_playing() 为 true")
	vfx.skip_all()
	_assert(not vfx.is_playing() and int(vfx_stats["finished"]) == 1 and int(vfx_stats["applied"]) == eng.recent_events.size(),
		"CombatVfxLayer.skip_all() 完整补发 step_applied(%d/%d) 并触发 queue_finished，零报错" % [
			int(vfx_stats["applied"]),
			eng.recent_events.size(),
		])
	vfx.queue_free()


# ============================================================
# 9. 主场景 res://scenes/main.tscn v2.0 端到端闭环测试
# ============================================================
func _test_main_scene_v2_end_to_end() -> void:
	print("\n[9] 测试主场景 res://scenes/main.tscn v2.0 完整端到端流程...")
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_assert(packed != null, "成功加载 res://scenes/main.tscn")
	if packed == null:
		return

	var gm: GameMain = packed.instantiate() as GameMain
	_assert(gm != null, "成功实例化 GameMain")
	root.add_child(gm)

	# 开局先弹出 4 选 1 属性核心遗物
	_assert(gm.overlay_view.visible and not gm.run_state.starting_relic_chosen,
		"v2.0 开局自动弹出【选择起始属性核心遗物（4 选 1）】弹窗")
	gm.run_state.choose_starting_relic("core_fire")
	gm.overlay_view.overlay_closed.emit()
	_assert(gm.map_view.visible and not gm.overlay_view.visible and gm.run_state.has_relic("core_fire"),
		"选定起始核心遗物后进入网状地图界面")

	# 测试地图顶栏打开 20/15 牌库编辑器
	gm.map_view.deck_editor_requested.emit()
	_assert(gm.overlay_view.visible, "点击【编辑牌库】成功打开 20/15 大小牌库编辑弹窗")
	gm.run_state.set_deck_size_mode(RunState.DECK_SIZE_SMALL)
	gm.overlay_view.overlay_closed.emit()
	_assert(gm.run_state.deck_size_mode == 15 and gm.map_view.visible, "切换 15 张小牌库并返回地图")

	# 选起点进入战斗（验证第 1 个节点绝无腐化 + CombatVfxLayer 挂载）
	gm.map_view.node_selected.emit(0)
	_assert(gm.combat_view.visible and gm.combat_engine != null, "点击起点进入战斗界面")
	_assert(gm.combat_engine.battle_event == GameEnums.BattleEvent.NONE, "第 1 个战斗节点遵守腐化后置规则（无腐化）")
	_assert(gm.combat_view.vfx_layer != null, "CombatView 已正确挂载 CombatVfxLayer 中间动画层")

	# 测试商店节点（验证商店 2 选 1 核心遗物与 UI 单店限购锁定）
	gm.combat_view.visible = false
	gm.map_view.visible = true
	gm.run_state.gold = 200
	gm.map_view.node_selected.emit(1) # #1 为黑市商人 SHOP
	_assert(gm.overlay_view.visible, "进入商店节点成功打开新版商店弹窗")
	var shop_core_btns: Array[Button] = _find_buttons_containing(gm.overlay_view, "购买核心遗物")
	_assert(shop_core_btns.size() == 2, "商店界面展示 2 个未拥有核心遗物购买按钮")
	if shop_core_btns.size() >= 1:
		var owned_before: int = gm.run_state.relics.size()
		shop_core_btns[0].pressed.emit()
		_assert(gm.run_state.relics.size() == owned_before + 1, "点击商店核心遗物按钮成功购入 1 个核心遗物")
		var locked_btns: Array[Button] = _find_buttons_containing(gm.overlay_view, "本店限购")
		_assert(locked_btns.size() == 1 and locked_btns[0].disabled, "购买 1 个核心遗物后另一核心遗物立刻显示并锁定【本店限购 1 个】")
	gm.overlay_view.overlay_closed.emit()

	# 推进至 5 节点并挑战 Boss
	while not gm.mesh_map.can_challenge_boss():
		var avail: Array[int] = gm.mesh_map.get_available_node_ids()
		if avail.is_empty():
			break
		gm.mesh_map.move_to(avail[0])
	gm.run_state.visited_node_ids = gm.mesh_map.visited_node_ids.duplicate()
	gm.run_state.boss_weakened_count = 1
	gm.map_view.refresh()
	gm.map_view.boss_challenge_requested.emit()
	_assert(gm.combat_view.visible and gm.combat_engine.enemies[0].enemy_data.is_boss,
		"走满 5 节点后成功进入 Boss 决战")

	gm.queue_free()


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
