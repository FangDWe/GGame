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
	print("  Godot 4.7 2D 肉鸽卡牌灰盒原型 —— 全量自动化验收测试")
	print("============================================================")

	_test_mesh_map_and_boss_weaken()
	_test_combat_core_loop_and_block()
	_test_six_statuses()
	_test_four_elements_and_synergies()
	_test_ultimate_charge_and_out_of_turn_window()
	_test_corruption_battle_event()
	_test_relics()
	_test_main_scene_instantiation_and_flow()

	print("============================================================")
	print("验收汇总：通过 %d 项，失败 %d 项" % [_passed, _failed])
	if _failed > 0:
		for f: String in _failures:
			printerr("  [FAIL] %s" % f)
		quit(1)
	else:
		print("ALL TESTS PASSED!")
		quit(0)


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s" % msg)
	else:
		_failed += 1
		_failures.append(msg)
		printerr("  [FAIL] %s" % msg)


func _make_custom_enemy(p_id: String, p_name: String, p_hp: int, p_intents: Array[Dictionary], p_is_zombie: bool = false) -> EnemyData:
	var e := EnemyData.new()
	e.id = p_id
	e.enemy_name = p_name
	e.max_hp = p_hp
	e.is_zombie = p_is_zombie
	e.intents = p_intents
	return e


func _make_intent(p_type: int, p_value: int, p_status: int = -1, p_stacks: int = 0, p_label: String = "行动") -> Dictionary:
	return {
		"type": p_type,
		"value": p_value,
		"status": p_status,
		"stacks": p_stacks,
		"label": p_label,
	}


func _find_card_in_pool(card_id: String) -> CardData:
	for c: CardData in ContentDB.create_starter_deck():
		if c.id == card_id:
			return c.duplicate_card()
	for c: CardData in ContentDB.get_reward_card_pool():
		if c.id == card_id:
			return c.duplicate_card()
	return null


# ============================================================
# 1. 网状一笔画地图 & 削弱精英削弱 Boss 验收
# ============================================================
func _test_mesh_map_and_boss_weaken() -> void:
	print("\n[1] 测试网状一笔画地图与特殊精英削弱 Boss...")
	var m := MeshMap.new(5)

	_assert(m.nodes.size() == 12, "网状地图包含 12 个连通节点")
	_assert(m.start_node_ids.size() == 3, "网状地图提供 3 个可选起点（%s）" % str(m.start_node_ids))
	_assert(m.get_node_count_by_type(GameEnums.NodeType.COMBAT) >= 1, "节点覆盖普通战斗")
	_assert(m.get_node_count_by_type(GameEnums.NodeType.ELITE_WEAKEN) >= 2, "节点覆盖至少 2 个削弱 Boss 精英")
	_assert(m.get_node_count_by_type(GameEnums.NodeType.REST) >= 1, "节点覆盖休息处")
	_assert(m.get_node_count_by_type(GameEnums.NodeType.SHOP) >= 1, "节点覆盖商店")
	_assert(m.get_node_count_by_type(GameEnums.NodeType.TREASURE) >= 1, "节点覆盖宝箱")

	# 验证任意起点均存在长度 >= 6 的合法一笔画路径
	for sid: int in m.start_node_ids:
		_assert(m.has_valid_path_of_length(sid, 6), "起点 #%d 存在长度 >= 6 的合法一笔画路径" % sid)

	# 验证开局不能选非起点
	var non_start: int = -1
	for nid: int in m.get_all_node_ids():
		if not m.is_start_node(nid):
			non_start = nid
			break
	_assert(not m.can_move_to(non_start) and not m.move_to(non_start), "开局禁止进入非起点节点 #%d" % non_start)
	_assert(not m.can_challenge_boss(), "未走节点时不可挑战 Boss")

	# 沿网状地图走 5 步，验证一笔画不可回头、不可跨边、5步前不可挑Boss、5步后解锁挑Boss
	var start_id: int = m.start_node_ids[0]
	_assert(m.move_to(start_id), "成功选择起点 #%d" % start_id)
	_assert(not m.can_move_to(start_id), "当前已访问节点不可重复访问")
	_assert(not m.can_challenge_boss(), "仅走 1 个节点时不可挑战 Boss")

	var first_visited: int = start_id
	for step: int in range(2, 6):
		var avail: Array[int] = m.get_available_node_ids()
		_assert(not avail.is_empty(), "第 %d 步存在可行未访问邻接节点" % step)
		# 确认无法走回头节点
		_assert(not avail.has(first_visited) and not m.move_to(first_visited), "第 %d 步禁止走回头节点 #%d" % [step, first_visited])
		var next_id: int = avail[0]
		_assert(m.move_to(next_id), "一笔画推进到第 %d 个节点 #%d" % [step, next_id])
		if step < 5:
			_assert(not m.can_challenge_boss(), "走满 %d/5 节点时仍未解锁挑战 Boss" % step)
		else:
			_assert(m.can_challenge_boss(), "走满 5/5 节点后立刻解锁【直接挑战 Boss】")

	# 验证 Boss 削弱效果（0次 vs 1次 vs 2次）
	var boss_full: Dictionary = ContentDB.create_boss_encounter(0)
	var boss_w1: Dictionary = ContentDB.create_boss_encounter(1)
	var boss_w2: Dictionary = ContentDB.create_boss_encounter(2)

	var b0_enemies: Array = boss_full["enemies"]
	var b1_enemies: Array = boss_w1["enemies"]
	var b2_enemies: Array = boss_w2["enemies"]
	var b0: EnemyData = b0_enemies[0] as EnemyData
	var b1: EnemyData = b1_enemies[0] as EnemyData
	var b2: EnemyData = b2_enemies[0] as EnemyData

	_assert(b0.is_boss and b1.is_boss and b2.is_boss, "Boss 遭遇首单位均标记 is_boss=true")
	_assert(int(boss_full["event"]) == GameEnums.BattleEvent.CORRUPTION, "未削弱完全体 Boss 带有 CORRUPTION 腐化事件")
	_assert(int(boss_w1["event"]) == GameEnums.BattleEvent.NONE, "击杀 1 个削弱精英后解除 Boss 战腐化事件")
	_assert(b1.max_hp < b0.max_hp, "击杀 1 个削弱精英后 Boss 最大生命下降（%d -> %d）" % [b0.max_hp, b1.max_hp])
	_assert(b2.max_hp < b1.max_hp, "击杀 2 个削弱精英后 Boss 最大生命进一步下降（%d -> %d）" % [b1.max_hp, b2.max_hp])
	_assert(int(b1.intents[0]["value"]) < int(b0.intents[0]["value"]), "削弱精英降低 Boss 攻击力（%d -> %d）" % [int(b0.intents[0]["value"]), int(b1.intents[0]["value"])])
	_assert(b1_enemies.size() < b0_enemies.size(), "削弱 1 次后移除了完全体 Boss 伴随的腐化侍从")


# ============================================================
# 2. 战斗底座：抽/手/弃/消耗循环、3能量、护甲抵伤
# ============================================================
func _test_combat_core_loop_and_block() -> void:
	print("\n[2] 测试战斗底座（抽/手/弃/消耗循环、3 能量、护甲抵伤）...")
	var rs := RunState.new()
	rs.deck = ContentDB.create_starter_deck()
	# 额外加一张带 exhaust=true 的牌测试消耗堆
	var exhaust_card: CardData = _find_card_in_pool("tactical_focus")
	_assert(exhaust_card != null and exhaust_card.exhaust, "成功获取带 exhaust 词条卡牌")
	rs.deck.append(exhaust_card)

	var dummy := _make_custom_enemy("dummy", "木桩怪", 80, [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 8, -1, 0, "普攻 8"),
	])
	var engine := CombatEngine.new()
	engine.start_battle(rs, {"enemies": [dummy], "event": GameEnums.BattleEvent.NONE, "title": "底座测试"})

	_assert(engine.energy == 3 and engine.max_energy == 3, "开局能量为 3/3")
	_assert(engine.hand.size() == 5, "开局抽取 5 张手牌")
	_assert(engine.draw_pile.size() == rs.deck.size() - 5, "抽牌堆剩余正确（%d 张）" % engine.draw_pile.size())

	# 放一张确定的基础防御牌与消耗牌到手牌测试能量、弃牌、消耗、护甲抵伤
	var defend_card: CardData = _find_card_in_pool("basic_defend")
	var focus_card: CardData = _find_card_in_pool("tactical_focus")
	engine.hand.clear()
	engine.hand.append(defend_card)
	engine.hand.append(focus_card)
	engine.energy = 3

	var discard_before: int = engine.discard_pile.size()
	var exhaust_before: int = engine.exhaust_pile.size()
	_assert(engine.play_card(0, 0), "成功打出基础防御（1费，+5甲）")
	_assert(engine.energy == 2, "打出 1 费牌后能量 3 -> 2")
	_assert(engine.player.block == 5, "基础防御赋予 5 点护甲")
	_assert(engine.discard_pile.size() == discard_before + 1, "普通牌打出后进入弃牌堆")

	_assert(engine.play_card(0, 0), "成功打出消耗牌【战术凝神】（0费，抽1，+2能，消耗）")
	_assert(engine.exhaust_pile.size() == exhaust_before + 1, "消耗牌打出后进入消耗堆而非弃牌堆")
	_assert(engine.energy == 4, "战术凝神增加 2 点能量（2 -> 4）")

	# 测试护甲抵伤（玩家当前 5 甲，敌人打 8 伤 -> 扣 3 血，护甲清零）
	var hp_before: int = engine.player.hp
	engine.ult_charge = 0
	engine.end_player_turn()
	_assert(engine.player.hp == hp_before - 3, "护甲正确抵扣部分伤害（5甲挡8伤，扣3血：%d -> %d）" % [hp_before, engine.player.hp])
	_assert(engine.player.block == 0, "下回合开始前玩家护甲清零")
	_assert(engine.energy == 3, "下回合开始恢复 3 点能量")

	# 测试抽牌堆耗尽后洗回弃牌堆
	engine.draw_pile.clear()
	engine.discard_pile.clear()
	for _i: int in range(6):
		engine.discard_pile.append(_find_card_in_pool("basic_strike"))
	engine.hand.clear()
	engine.end_player_turn()
	_assert(engine.hand.size() == 5 and engine.draw_pile.size() == 1 and engine.discard_pile.is_empty(),
		"抽牌堆为空时自动将弃牌堆洗入抽牌堆并抽满 5 张手牌")


# ============================================================
# 3. 6 种控制/异常状态实测
# ============================================================
func _test_six_statuses() -> void:
	print("\n[3] 测试 6 种控制与异常状态（冻结/沉默/幻觉/中毒/燃烧/流血）...")

	# 3.1 FREEZE 冻结（敌方跳过行动 + 玩家冻结不死锁）
	var rs1 := RunState.new()
	rs1.deck = ContentDB.create_starter_deck()
	var attacker := _make_custom_enemy("e_atk", "强攻怪", 50, [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 12, -1, 0, "重斩 12"),
	])
	var eng1 := CombatEngine.new()
	eng1.start_battle(rs1, {"enemies": [attacker], "event": GameEnums.BattleEvent.NONE, "title": "冻结测试"})
	eng1.enemies[0].add_status(GameEnums.Status.FREEZE, 1)
	var p_hp_before: int = eng1.player.hp
	eng1.end_player_turn()
	_assert(eng1.player.hp == p_hp_before, "FREEZE 生效：冻结敌人跳过本回合行动，玩家未受伤")
	_assert(eng1.enemies[0].get_status(GameEnums.Status.FREEZE) == 0, "FREEZE 生效后消耗 1 层冻结")

	# 玩家被冻结时跳过回合且不死锁，最终回到 PLAYER_TURN
	eng1.player.add_status(GameEnums.Status.FREEZE, 1)
	var turn_before_freeze: int = eng1.turn_number
	eng1.end_player_turn()
	_assert(eng1.phase == "PLAYER_TURN" and eng1.turn_number >= turn_before_freeze + 2,
		"玩家被冻结时自动跳过 1 回合且不死锁（回合 %d -> %d）" % [turn_before_freeze, eng1.turn_number])

	# 3.2 SILENCE 沉默（玩家仅能打 is_basic_attack；敌方非攻击意图强制转 5 伤基础攻击）
	var rs2 := RunState.new()
	rs2.deck = ContentDB.create_starter_deck()
	var defender := _make_custom_enemy("e_def", "盾卫", 50, [
		_make_intent(GameEnums.EnemyIntentType.DEFEND, 15, -1, 0, "铁壁 +15"),
	])
	var eng2 := CombatEngine.new()
	eng2.start_battle(rs2, {"enemies": [defender], "event": GameEnums.BattleEvent.NONE, "title": "沉默测试"})
	eng2.hand = [
		_find_card_in_pool("basic_strike"),  # is_basic_attack = true
		_find_card_in_pool("basic_defend"),  # is_basic_attack = false
		_find_card_in_pool("frost_bolt"),    # is_basic_attack = false
	]
	eng2.player.add_status(GameEnums.Status.SILENCE, 1)
	_assert(eng2.can_play_card(0), "SILENCE 下允许打出基础攻击牌（is_basic_attack=true）")
	_assert(not eng2.can_play_card(1) and not eng2.play_card(1, 0), "SILENCE 下禁止打出技能牌（基础防御）")
	_assert(not eng2.can_play_card(2) and not eng2.play_card(2, 0), "SILENCE 下禁止打出非基础攻击牌（寒冰箭）")
	_assert(eng2.play_card(0, 0), "SILENCE 下成功打出基础攻击牌")

	# 敌方沉默：原意图 DEFEND +15，沉默后转为 5 伤基础攻击，不加甲
	eng2.enemies[0].add_status(GameEnums.Status.SILENCE, 1)
	var intent_txt: String = eng2.get_effective_intent_text(eng2.enemies[0])
	_assert(intent_txt.contains("沉默") and intent_txt.contains("5"), "敌方沉默意图展示正确（%s）" % intent_txt)
	var hp_pre_sil: int = eng2.player.hp
	eng2.end_player_turn()
	_assert(eng2.player.hp == hp_pre_sil - 5 and eng2.enemies[0].block == 0,
		"敌方 SILENCE 生效：原防御意图被强制转为 5 点基础攻击且未获得护甲")

	# 3.3 HALLUCINATION 幻觉（多目标玩家随机目标、敌方多目标误伤同伴、单目标偏斜）
	var rs3 := RunState.new()
	rs3.deck = ContentDB.create_starter_deck()
	var e_a := _make_custom_enemy("ha", "幻影A", 200, [_make_intent(GameEnums.EnemyIntentType.ATTACK, 8, -1, 0, "斩击 8")])
	var e_b := _make_custom_enemy("hb", "幻影B", 200, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 5, -1, 0, "防御 5")])
	var eng3 := CombatEngine.new()
	eng3.start_battle(rs3, {"enemies": [e_a, e_b], "event": GameEnums.BattleEvent.NONE, "title": "幻觉测试"})
	eng3.player.add_status(GameEnums.Status.HALLUCINATION, 3)

	var hit_a: bool = false
	var hit_b: bool = false
	for _k: int in range(25):
		eng3.energy = 3
		eng3.hand = [_find_card_in_pool("basic_strike")]
		var hp_a0: int = eng3.enemies[0].hp
		var hp_b0: int = eng3.enemies[1].hp
		eng3.play_card(0, 0) # 始终指定目标 0
		if eng3.enemies[0].hp < hp_a0:
			hit_a = true
		if eng3.enemies[1].hp < hp_b0:
			hit_b = true
	_assert(hit_a and hit_b, "HALLUCINATION 玩家多目标生效：指定目标 0 时随机命中了目标 0 与目标 1")

	# 敌方多目标幻觉误伤同伴
	var friendly_fire_seen: bool = false
	for _m: int in range(20):
		var e1 := _make_custom_enemy("h1", "怪1", 60, [_make_intent(GameEnums.EnemyIntentType.ATTACK, 10, -1, 0, "猛击 10")])
		var e2 := _make_custom_enemy("h2", "怪2", 60, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0, -1, 0, "待机")])
		var eng_ff := CombatEngine.new()
		eng_ff.start_battle(rs3, {"enemies": [e1, e2], "event": GameEnums.BattleEvent.NONE, "title": "敌幻觉"})
		eng_ff.enemies[0].add_status(GameEnums.Status.HALLUCINATION, 2)
		var e2_hp0: int = eng_ff.enemies[1].hp
		eng_ff.end_player_turn()
		if eng_ff.enemies[1].hp < e2_hp0:
			friendly_fire_seen = true
			break
	_assert(friendly_fire_seen, "HALLUCINATION 敌方多目标生效：陷入幻觉的敌人随机攻击了同伴")

	# 3.4 POISON 中毒（攻击力与护甲下降 25%）
	var rs4 := RunState.new()
	rs4.deck = ContentDB.create_starter_deck()
	var e_p := _make_custom_enemy("ep", "毒试怪", 80, [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 12, -1, 0, "重击 12"),
		_make_intent(GameEnums.EnemyIntentType.DEFEND, 12, -1, 0, "举盾 +12"),
	])
	var eng4 := CombatEngine.new()
	eng4.start_battle(rs4, {"enemies": [e_p], "event": GameEnums.BattleEvent.NONE, "title": "中毒测试"})
	# 玩家中毒测试：8伤 -> 6伤，8甲 -> 6甲
	eng4.player.add_status(GameEnums.Status.POISON, 2)
	var strike8: CardData = _find_card_in_pool("basic_strike")
	strike8.damage = 8
	var def8: CardData = _find_card_in_pool("basic_defend")
	def8.block = 8
	eng4.hand = [strike8, def8]
	eng4.energy = 3
	var ep_hp0: int = eng4.enemies[0].hp
	eng4.play_card(0, 0)
	_assert(eng4.enemies[0].hp == ep_hp0 - 6, "POISON 降低玩家攻击力（8 -> floor(8*0.75)=6）")
	eng4.play_card(0, 0)
	_assert(eng4.player.block == 6, "POISON 降低玩家护甲获取（8 -> floor(8*0.75)=6）")

	# 敌方中毒测试：12攻 -> 9伤，12防 -> 9甲
	eng4.player.block = 0
	eng4.enemies[0].add_status(GameEnums.Status.POISON, 3)
	var p_hp4: int = eng4.player.hp
	eng4.end_player_turn()
	_assert(eng4.player.hp == p_hp4 - 9, "POISON 降低敌方攻击力（12 -> 9）")
	eng4.end_player_turn()
	_assert(eng4.enemies[0].block == 9, "POISON 降低敌方护甲获取（12 -> 9）")

	# 3.5 BURN 燃烧（回合结束 DoT 伤害，层数 -1）
	var rs5 := RunState.new()
	rs5.deck = ContentDB.create_starter_deck()
	var e_burn := _make_custom_enemy("eb", "燃烧靶", 60, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 5, -1, 0, "防 5")])
	var eng5 := CombatEngine.new()
	eng5.start_battle(rs5, {"enemies": [e_burn], "event": GameEnums.BattleEvent.NONE, "title": "燃烧测试"})
	eng5.player.add_status(GameEnums.Status.BURN, 3)
	eng5.enemies[0].add_status(GameEnums.Status.BURN, 4)
	var p_hp5: int = eng5.player.hp
	var e_hp5: int = eng5.enemies[0].hp
	eng5.end_player_turn()
	_assert(eng5.player.hp == p_hp5 - 3 and eng5.player.get_status(GameEnums.Status.BURN) == 2,
		"BURN 玩家回合末结算 3 点 DoT 伤害且层数 3 -> 2")
	_assert(eng5.enemies[0].hp == e_hp5 - 4 and eng5.enemies[0].get_status(GameEnums.Status.BURN) == 3,
		"BURN 敌方回合末结算 4 点 DoT 伤害（穿透护甲）且层数 4 -> 3")

	# 3.6 BLEED 流血（受到的伤害增加，每层 +2）
	var rs6 := RunState.new()
	rs6.deck = ContentDB.create_starter_deck()
	var e_bleed := _make_custom_enemy("ebl", "流血靶", 60, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0, -1, 0, "待机")])
	var eng6 := CombatEngine.new()
	eng6.start_battle(rs6, {"enemies": [e_bleed], "event": GameEnums.BattleEvent.NONE, "title": "流血测试"})
	eng6.enemies[0].add_status(GameEnums.Status.BLEED, 2) # 每层 +2 -> 共 +4
	eng6.hand = [_find_card_in_pool("basic_strike")] # 6伤 + 4 = 10伤
	eng6.energy = 3
	var eb_hp0: int = eng6.enemies[0].hp
	eng6.play_card(0, 0)
	_assert(eng6.enemies[0].hp == eb_hp0 - 10, "BLEED 生效：2 层流血使 6 点伤害增至 10 点（+4）")


# ============================================================
# 4. 4 种属性攻击与异常联动实测（水->冻结、木->中毒、火->燃烧、物理->流血）
# ============================================================
func _test_four_elements_and_synergies() -> void:
	print("\n[4] 测试 4 种属性攻击与对应异常联动...")
	_assert(GameEnums.element_to_status(GameEnums.Element.WATER) == GameEnums.Status.FREEZE, "属性映射：水 -> 冻结")
	_assert(GameEnums.element_to_status(GameEnums.Element.WOOD) == GameEnums.Status.POISON, "属性映射：木 -> 中毒")
	_assert(GameEnums.element_to_status(GameEnums.Element.FIRE) == GameEnums.Status.BURN, "属性映射：火 -> 燃烧")
	_assert(GameEnums.element_to_status(GameEnums.Element.PHYSICAL) == GameEnums.Status.BLEED, "属性映射：物理 -> 流血")

	var rs := RunState.new()
	rs.deck = ContentDB.create_starter_deck()
	var target := _make_custom_enemy("el_tgt", "元素测试靶", 200, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0, -1, 0, "待机")])
	var eng := CombatEngine.new()
	eng.start_battle(rs, {"enemies": [target], "event": GameEnums.BattleEvent.NONE, "title": "属性测试"})

	# 依次测试 4 属性基础施异常 + 对应联动增伤牌
	# 1) 水 -> 冻结 + 碎冰强击（6 + 8 = 14）
	eng.hand = [_find_card_in_pool("frost_bolt"), _find_card_in_pool("ice_shatter")]
	eng.energy = 3
	eng.play_card(0, 0)
	_assert(eng.enemies[0].get_status(GameEnums.Status.FREEZE) == 1, "水属性【寒冰箭】触发 1 层冻结")
	var hp_pre_ice: int = eng.enemies[0].hp
	eng.play_card(0, 0)
	_assert(eng.enemies[0].hp == hp_pre_ice - 14, "水属性【碎冰强击】对冻结目标触发联动增伤（6+8=14）")

	# 2) 木 -> 中毒 + 蚀毒之牙（6 + 5 = 11）
	eng.hand = [_find_card_in_pool("venom_thorn"), _find_card_in_pool("blight_fang")]
	eng.energy = 3
	eng.play_card(0, 0)
	_assert(eng.enemies[0].get_status(GameEnums.Status.POISON) == 2, "木属性【毒棘刺】触发 2 层中毒")
	var hp_pre_wood: int = eng.enemies[0].hp
	eng.play_card(0, 0)
	_assert(eng.enemies[0].hp == hp_pre_wood - 11, "木属性【蚀毒之牙】对中毒目标触发联动增伤（6+5=11）")

	# 3) 火 -> 燃烧 + 烈焰引爆（6 + 8 = 14）
	eng.hand = [_find_card_in_pool("ember_slash"), _find_card_in_pool("flame_detonate")]
	eng.energy = 3
	eng.play_card(0, 0)
	_assert(eng.enemies[0].get_status(GameEnums.Status.BURN) == 3, "火属性【余烬斩】触发 3 层燃烧")
	var hp_pre_fire: int = eng.enemies[0].hp
	eng.play_card(0, 0)
	_assert(eng.enemies[0].hp == hp_pre_fire - 14, "火属性【烈焰引爆】对燃烧目标触发联动增伤（6+8=14）")

	# 4) 物理 -> 流血 + 血刃处决（7 + 7联动 + 2层流血*2 = 18）
	eng.hand = [_find_card_in_pool("rend_strike"), _find_card_in_pool("blood_execute")]
	eng.energy = 3
	eng.play_card(0, 0)
	_assert(eng.enemies[0].get_status(GameEnums.Status.BLEED) == 2, "物理属性【裂伤斩】触发 2 层流血")
	var hp_pre_phys: int = eng.enemies[0].hp
	eng.play_card(0, 0)
	_assert(eng.enemies[0].hp == hp_pre_phys - 18, "物理属性【血刃处决】对 2 层流血目标触发联动与流血增伤（7+7+4=18）")


# ============================================================
# 5. 职业大招充能与回合外释放实测
# ============================================================
func _test_ultimate_charge_and_out_of_turn_window() -> void:
	print("\n[5] 测试职业大招充能与回合外反制释放窗口...")
	var rs := RunState.new()
	rs.deck = ContentDB.create_starter_deck()
	var heavy_enemy := _make_custom_enemy("heavy", "巨斧领主", 60, [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 18, -1, 0, "斩首 18"),
	])
	var eng := CombatEngine.new()

	var window_events: Array[bool] = []
	eng.ult_window_changed.connect(func(active: bool, _info: String) -> void:
		window_events.append(active)
	)

	eng.start_battle(rs, {"enemies": [heavy_enemy], "event": GameEnums.BattleEvent.NONE, "title": "大招测试"})

	# 连续打出 5 次属性牌把大招从 0 充到 5
	for _i: int in range(5):
		eng.energy = 3
		eng.hand = [_find_card_in_pool("ember_slash")]
		eng.play_card(0, 0)

	_assert(eng.ult_charge == 5 and eng.can_cast_ultimate(), "5 次属性攻击将职业大招充能至 5/5")

	# 回合内不放，直接结束玩家回合 -> 必须触发 ENEMY_ULT_WINDOW 回合外反制窗口
	var p_hp_before: int = eng.player.hp
	var e_hp_before: int = eng.enemies[0].hp
	eng.end_player_turn()

	_assert(eng.phase == "ENEMY_ULT_WINDOW", "满充能时 end_player_turn() 进入 ENEMY_ULT_WINDOW 阶段")
	_assert(window_events.size() == 1 and window_events[0] == true, "成功发出 ult_window_changed(true) 信号")
	_assert(eng.can_cast_ultimate(), "ENEMY_ULT_WINDOW 期间 can_cast_ultimate() 为 true")

	# 在回合外窗口释放大招：+12 护甲、10 水伤、施加 1 层冻结
	var cast_ok: bool = eng.cast_ultimate(0)
	_assert(cast_ok, "在回合外窗口成功调用 cast_ultimate(0)")
	_assert(eng.ult_charge == 0, "释放大招后充能清零")
	_assert(eng.player.block == 12, "回合外大招立刻为玩家提供 12 点护甲")
	_assert(eng.enemies[0].hp == e_hp_before - 10, "回合外大招对目标造成 10 点水属性伤害")
	_assert(eng.enemies[0].get_status(GameEnums.Status.FREEZE) == 1, "回合外大招对目标施加 1 层冻结")

	# 推进敌方回合：窗口关闭，目标因被回合外冻结而跳过 18 伤攻击！
	eng.proceed_enemy_turn()
	_assert(window_events.size() == 2 and window_events[1] == false, "proceed_enemy_turn() 发出 ult_window_changed(false)")
	_assert(eng.player.hp == p_hp_before, "回合外大招冻结成功打断敌方 18 伤攻击，玩家毫发无损")
	_assert(eng.phase == "PLAYER_TURN", "敌方回合结算后顺利回到玩家下一回合")


# ============================================================
# 6. 战斗内动态事件 CORRUPTION（腐化）实测
# ============================================================
func _test_corruption_battle_event() -> void:
	print("\n[6] 测试战斗内动态事件 CORRUPTION（腐化生成僵尸）...")
	var rs := RunState.new()
	rs.deck = ContentDB.create_starter_deck()
	rs.player_hp = 52

	var cultist := _make_custom_enemy("c_test", "脆皮信徒", 5, [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 6, -1, 0, "暗影斩 6"),
	], false)

	var eng := CombatEngine.new()
	var battle_results: Array[bool] = []
	eng.battle_ended.connect(func(v: bool) -> void:
		battle_results.append(v)
	)

	eng.start_battle(rs, {
		"enemies": [cultist],
		"event": GameEnums.BattleEvent.CORRUPTION,
		"title": "腐化事件验收",
	})

	eng.hand = [_find_card_in_pool("basic_strike")] # 6 伤直接击杀 5 血信徒
	eng.energy = 3
	eng.play_card(0, 0)

	_assert(not eng.enemies[0].is_alive(), "原非僵尸敌人已阵亡")
	_assert(eng.enemies.size() == 2 and eng.enemies[1].enemy_data.is_zombie and eng.enemies[1].is_alive(),
		"CORRUPTION 触发：非僵尸敌人死亡后立刻生成存活的【腐化僵尸】")
	_assert(eng.phase == "PLAYER_TURN" and battle_results.is_empty(),
		"生成腐化僵尸后战斗绝不提前判定胜利")

	# 击杀腐化僵尸（HP 14）-> 不再生成新僵尸，判定胜利并回写 HP
	var heavy_card: CardData = _find_card_in_pool("basic_strike")
	heavy_card.damage = 20
	eng.hand = [heavy_card]
	eng.energy = 3
	eng.play_card(0, 1)

	_assert(eng.enemies.size() == 2, "腐化僵尸阵亡后不会无限再生新僵尸")
	_assert(eng.phase == "VICTORY", "击杀腐化僵尸后正确判定战斗 VICTORY")
	_assert(battle_results.size() == 1 and battle_results[0] == true, "发出 battle_ended(true) 信号")
	_assert(rs.player_hp == eng.player.hp, "战斗胜利后正确回写 run_state.player_hp（%d）" % rs.player_hp)


# ============================================================
# 7. 遗物系统回归验收
# ============================================================
func _test_relics() -> void:
	print("\n[7] 测试 5 个核心遗物战斗接入...")
	var rs := RunState.new()
	rs.deck = ContentDB.create_starter_deck()
	rs.player_hp = 40
	for r: Dictionary in ContentDB.get_all_relics():
		rs.add_relic(r)

	var weak_enemy := _make_custom_enemy("rel_e", "小怪", 6, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0, -1, 0, "待机")])
	var eng := CombatEngine.new()
	eng.start_battle(rs, {"enemies": [weak_enemy], "event": GameEnums.BattleEvent.NONE, "title": "遗物测试"})

	_assert(eng.player.block == 6, "遗物【铁壳护符】开局提供 6 点护甲")
	_assert(eng.ult_charge == 2, "遗物【霜魂提灯】开局提供 +2 大招充能")
	_assert(eng.enemies[0].get_status(GameEnums.Status.BLEED) == 2, "遗物【锯齿刃】开局施加 2 层流血")

	# 打出一张属性攻击牌直接击杀（6+4流血=10 >= 6）：触发元素共鸣核(+1额外充能) + 噬血之牙(+4HP)
	eng.hand = [_find_card_in_pool("frost_bolt")]
	eng.energy = 3
	eng.play_card(0, 0)
	_assert(eng.ult_charge == 4, "遗物【元素共鸣核】使首张属性牌额外 +1 充能（2 -> 4）")
	_assert(eng.player.hp == 44 and rs.player_hp == 44, "遗物【噬血之牙】击杀恢复 4 点生命（40 -> 44）")


# ============================================================
# 8. 主场景 res://scenes/main.tscn 实例化与端到端流程测试
# ============================================================
func _test_main_scene_instantiation_and_flow() -> void:
	print("\n[8] 测试主场景 res://scenes/main.tscn 实例化与 UI 全闭环...")
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_assert(packed != null, "成功加载 PackedScene: res://scenes/main.tscn")
	if packed == null:
		return

	var main_node: Node = packed.instantiate()
	_assert(main_node != null and main_node is GameMain, "成功实例化 GameMain 主场景节点")
	root.add_child(main_node)

	var gm: GameMain = main_node as GameMain
	_assert(gm.run_state != null and gm.mesh_map != null, "GameMain._ready() 正常初始化 RunState 与 MeshMap")
	_assert(gm.map_view != null and gm.combat_view != null and gm.overlay_view != null, "三大视图节点全部就绪")
	_assert(gm.map_view.visible and not gm.combat_view.visible and not gm.overlay_view.visible, "开局默认显示网状地图视图")

	# 选起点 #0 进入普通战斗
	gm.map_view.node_selected.emit(0)
	_assert(gm.combat_view.visible and not gm.map_view.visible and gm.combat_engine != null, "点击起点节点成功切换至战斗视图")

	# 在 UI 绑定的战斗引擎中触发回合外大招窗口，验证横幅弹出
	gm.combat_engine.ult_charge = gm.combat_engine.ult_max
	gm.combat_engine.end_player_turn()
	_assert(gm.combat_engine.phase == "ENEMY_ULT_WINDOW", "主场景战斗中成功进入回合外大招反制窗口")
	var ult_overlay: Control = gm.combat_view.get_node_or_null("UltWindowOverlay") as Control
	_assert(ult_overlay != null and ult_overlay.visible, "CombatView 成功弹出回合外大招响应横幅")

	# 模拟点击回合外释放大招按钮
	var cast_btn: Button = ult_overlay.find_child("UltWindowCastButton", true, false) as Button
	_assert(cast_btn != null, "找到回合外大招释放按钮 UltWindowCastButton")
	if cast_btn != null:
		cast_btn.pressed.emit()
	_assert(gm.combat_engine.phase == "PLAYER_TURN" or gm.combat_engine.phase == "VICTORY",
		"点击回合外释放大招后正常完成反制并推进流程")

	# 模拟直接击杀全部敌人触发胜利奖励弹窗
	for e: CombatUnit in gm.combat_engine.enemies:
		if e.is_alive():
			e.hp = 1
			if e.enemy_data != null:
				e.enemy_data.is_zombie = true
	gm.combat_engine.hand = [_find_card_in_pool("basic_strike")]
	gm.combat_engine.energy = 3
	while gm.combat_engine.phase == "PLAYER_TURN" and gm.combat_engine.get_alive_enemy_count() > 0:
		gm.combat_engine.hand = [_find_card_in_pool("basic_strike")]
		gm.combat_engine.energy = 3
		gm.combat_engine.play_card(0, gm.combat_engine.get_first_alive_enemy_index())
	_assert(gm.overlay_view.visible, "战斗胜利后弹出三选一奖励界面")

	# 关闭奖励弹窗回到地图，走满 5 节点解锁 Boss 并进入 Boss 战
	gm.overlay_view.overlay_closed.emit()
	_assert(gm.map_view.visible, "关闭奖励弹窗返回网状地图")

	# 模拟推进至 5 节点并开启 Boss 战
	for _step: int in range(4):
		var avail: Array[int] = gm.mesh_map.get_available_node_ids()
		if not avail.is_empty():
			gm.mesh_map.move_to(avail[0])
	gm.run_state.visited_node_ids = gm.mesh_map.visited_node_ids.duplicate()
	gm.run_state.boss_weakened_count = 1
	gm.map_view.refresh()

	var boss_btn: Button = gm.map_view.find_child("BossChallengeButton", true, false) as Button
	_assert(boss_btn != null and not boss_btn.disabled, "走满 5 节点后地图右上角【直接挑战 Boss】按钮解锁亮起")
	gm.map_view.boss_challenge_requested.emit()
	_assert(gm.combat_view.visible and gm.combat_engine.enemies.size() > 0 and gm.combat_engine.enemies[0].enemy_data.is_boss,
		"点击【直接挑战 Boss】成功进入 Boss 决战（已削弱版）")

	main_node.queue_free()
