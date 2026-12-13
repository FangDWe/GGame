class_name ContentDB
extends RefCounted


static func _make_card(
	p_id: String,
	p_name: String,
	p_cost: int,
	p_type: int,
	p_element: int,
	p_damage: int = 0,
	p_block: int = 0,
	p_draw: int = 0,
	p_energy: int = 0,
	p_apply_status: int = -1,
	p_status_stacks: int = 0,
	p_synergy_status: int = -1,
	p_synergy_bonus: int = 0,
	p_is_basic_attack: bool = false,
	p_exhaust: bool = false,
	p_target_all: bool = false,
	p_apply_to_self: bool = false
) -> CardData:
	var c: CardData = CardData.new()
	c.id = p_id
	c.card_name = p_name
	c.cost = p_cost
	c.card_type = p_type
	c.element = p_element
	c.damage = p_damage
	c.block = p_block
	c.draw_count = p_draw
	c.energy_gain = p_energy
	c.apply_status = p_apply_status
	c.status_stacks = p_status_stacks
	c.synergy_status = p_synergy_status
	c.synergy_bonus_damage = p_synergy_bonus
	c.is_basic_attack = p_is_basic_attack
	c.exhaust = p_exhaust
	c.target_all = p_target_all
	c.apply_to_self = p_apply_to_self
	c.refresh_description()
	return c


static func _make_intent(
	p_type: int,
	p_value: int,
	p_status: int,
	p_stacks: int,
	p_label: String
) -> Dictionary:
	return {
		"type": p_type,
		"value": p_value,
		"status": p_status,
		"stacks": p_stacks,
		"label": p_label,
	}


static func _make_enemy(
	p_id: String,
	p_name: String,
	p_max_hp: int,
	p_intents: Array[Dictionary],
	p_is_boss: bool = false,
	p_is_elite_weaken: bool = false,
	p_is_zombie: bool = false
) -> EnemyData:
	var e: EnemyData = EnemyData.new()
	e.id = p_id
	e.enemy_name = p_name
	e.max_hp = p_max_hp
	e.is_boss = p_is_boss
	e.is_elite_weaken = p_is_elite_weaken
	e.is_zombie = p_is_zombie
	e.intents = []
	for intent: Dictionary in p_intents:
		e.intents.append(intent.duplicate(true))
	return e


static func create_starter_deck() -> Array[CardData]:
	var deck: Array[CardData] = []
	for _i: int in range(3):
		deck.append(_make_card(
			"basic_strike", "基础打击", 1, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
			6, 0, 0, 0, -1, 0, -1, 0, true
		))
	for _j: int in range(3):
		deck.append(_make_card(
			"basic_defend", "基础防御", 1, GameEnums.CardType.SKILL, GameEnums.Element.NONE,
			0, 5
		))
	# 水 -> 冻结
	deck.append(_make_card(
		"frost_bolt", "寒冰箭", 1, GameEnums.CardType.ATTACK, GameEnums.Element.WATER,
		5, 0, 0, 0, GameEnums.Status.FREEZE, 1
	))
	# 木 -> 中毒
	deck.append(_make_card(
		"venom_thorn", "毒棘刺", 1, GameEnums.CardType.ATTACK, GameEnums.Element.WOOD,
		5, 0, 0, 0, GameEnums.Status.POISON, 2
	))
	# 火 -> 燃烧
	deck.append(_make_card(
		"ember_slash", "余烬斩", 1, GameEnums.CardType.ATTACK, GameEnums.Element.FIRE,
		5, 0, 0, 0, GameEnums.Status.BURN, 3
	))
	# 物理 -> 流血（兼基础攻击，保证沉默时也有足够手段）
	deck.append(_make_card(
		"rend_strike", "裂伤斩", 1, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		5, 0, 0, 0, GameEnums.Status.BLEED, 2, -1, 0, true
	))
	return deck


static func get_reward_card_pool() -> Array[CardData]:
	var pool: Array[CardData] = []

	# === 水属性（冻结 & 破冰联动）===
	pool.append(_make_card(
		"ice_shatter", "碎冰强击", 1, GameEnums.CardType.ATTACK, GameEnums.Element.WATER,
		6, 0, 0, 0, -1, 0, GameEnums.Status.FREEZE, 8
	))
	pool.append(_make_card(
		"glacial_wall", "冰川壁垒", 1, GameEnums.CardType.SKILL, GameEnums.Element.WATER,
		0, 7, 0, 0, GameEnums.Status.FREEZE, 1
	))
	pool.append(_make_card(
		"blizzard_wave", "暴雪冲击", 2, GameEnums.CardType.ATTACK, GameEnums.Element.WATER,
		7, 0, 0, 0, GameEnums.Status.FREEZE, 1, -1, 0, false, true, true
	))
	pool.append(_make_card(
		"frost_insight", "寒流洞察", 0, GameEnums.CardType.SKILL, GameEnums.Element.WATER,
		0, 3, 2
	))

	# === 木属性（中毒 & 毒蚀联动）===
	pool.append(_make_card(
		"blight_fang", "蚀毒之牙", 1, GameEnums.CardType.ATTACK, GameEnums.Element.WOOD,
		6, 0, 0, 0, GameEnums.Status.POISON, 2, GameEnums.Status.POISON, 5
	))
	pool.append(_make_card(
		"toxic_spores", "毒雾孢子", 1, GameEnums.CardType.SKILL, GameEnums.Element.WOOD,
		0, 0, 0, 0, GameEnums.Status.POISON, 3, -1, 0, false, false, true
	))
	pool.append(_make_card(
		"briar_armor", "荆棘甲胄", 1, GameEnums.CardType.SKILL, GameEnums.Element.WOOD,
		0, 8, 1
	))
	pool.append(_make_card(
		"wither_pulse", "枯萎脉冲", 2, GameEnums.CardType.ATTACK, GameEnums.Element.WOOD,
		9, 0, 0, 0, GameEnums.Status.POISON, 2, GameEnums.Status.POISON, 6
	))

	# === 火属性（燃烧 & 爆燃联动）===
	pool.append(_make_card(
		"flame_detonate", "烈焰引爆", 1, GameEnums.CardType.ATTACK, GameEnums.Element.FIRE,
		6, 0, 0, 0, -1, 0, GameEnums.Status.BURN, 8
	))
	pool.append(_make_card(
		"cinder_storm", "余烬风暴", 2, GameEnums.CardType.ATTACK, GameEnums.Element.FIRE,
		8, 0, 0, 0, GameEnums.Status.BURN, 3, -1, 0, false, false, true
	))
	pool.append(_make_card(
		"searing_spark", "灼热火花", 0, GameEnums.CardType.ATTACK, GameEnums.Element.FIRE,
		3, 0, 0, 1, GameEnums.Status.BURN, 2, -1, 0, false, true
	))
	pool.append(_make_card(
		"pyre_strike", "火葬重击", 2, GameEnums.CardType.ATTACK, GameEnums.Element.FIRE,
		11, 0, 0, 0, GameEnums.Status.BURN, 4
	))

	# === 物理属性（流血 & 处决联动）===
	pool.append(_make_card(
		"blood_execute", "血刃处决", 1, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		7, 0, 0, 0, -1, 0, GameEnums.Status.BLEED, 7
	))
	pool.append(_make_card(
		"whirlwind_slash", "旋风裂斩", 2, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		7, 0, 0, 0, GameEnums.Status.BLEED, 2, -1, 0, false, false, true
	))
	pool.append(_make_card(
		"quick_jab", "疾风刺击", 0, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		4, 0, 1, 0, -1, 0, -1, 0, true
	))
	pool.append(_make_card(
		"heavy_cleave", "重斧劈斩", 2, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		13, 0, 0, 0, GameEnums.Status.BLEED, 2, -1, 0, true
	))

	# === 控制异常（沉默 / 幻觉）与通用资源 ===
	pool.append(_make_card(
		"seal_of_silence", "禁魔缄默", 1, GameEnums.CardType.SKILL, GameEnums.Element.NONE,
		0, 5, 0, 0, GameEnums.Status.SILENCE, 2
	))
	pool.append(_make_card(
		"mute_strike", "封喉打击", 1, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		6, 0, 0, 0, GameEnums.Status.SILENCE, 1
	))
	pool.append(_make_card(
		"mirage_mist", "致幻迷雾", 1, GameEnums.CardType.SKILL, GameEnums.Element.WOOD,
		0, 0, 0, 0, GameEnums.Status.HALLUCINATION, 2, -1, 0, false, false, true
	))
	pool.append(_make_card(
		"psyche_bolt", "幻痛冲击", 1, GameEnums.CardType.ATTACK, GameEnums.Element.NONE,
		5, 0, 0, 0, GameEnums.Status.HALLUCINATION, 2, GameEnums.Status.HALLUCINATION, 6
	))
	pool.append(_make_card(
		"tactical_focus", "战术凝神", 0, GameEnums.CardType.SKILL, GameEnums.Element.NONE,
		0, 0, 1, 2, -1, 0, -1, 0, false, true
	))
	pool.append(_make_card(
		"iron_fortress", "钢铁要塞", 2, GameEnums.CardType.SKILL, GameEnums.Element.NONE,
		0, 14, 1
	))

	return pool


static func get_random_reward_cards(count: int = 3) -> Array[CardData]:
	var pool: Array[CardData] = get_reward_card_pool()
	pool.shuffle()
	var result: Array[CardData] = []
	var take: int = mini(maxi(0, count), pool.size())
	for i: int in range(take):
		result.append(pool[i].duplicate_card())
	return result


static func _create_goblin_raider(bonus_hp: int = 0) -> EnemyData:
	var intents: Array[Dictionary] = [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 7, -1, 0, "猛击 7"),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 5, GameEnums.Status.BLEED, 1, "割裂 5 + 流血1"),
		_make_intent(GameEnums.EnemyIntentType.DEFEND, 6, -1, 0, "举盾 +6"),
	]
	return _make_enemy("goblin_raider", "腐林掠夺者", 22 + bonus_hp, intents)


static func _create_plague_shaman(bonus_hp: int = 0) -> EnemyData:
	var intents: Array[Dictionary] = [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 5, GameEnums.Status.POISON, 1, "毒箭 5 + 中毒1"),
		_make_intent(GameEnums.EnemyIntentType.DEBUFF, 0, GameEnums.Status.SILENCE, 1, "缄默咒印(沉默1)"),
		_make_intent(GameEnums.EnemyIntentType.DEFEND, 7, -1, 0, "藤蔓护盾 +7"),
	]
	return _make_enemy("plague_shaman", "毒沼萨满", 20 + bonus_hp, intents)


static func _create_cinder_imp(bonus_hp: int = 0) -> EnemyData:
	var intents: Array[Dictionary] = [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 6, GameEnums.Status.BURN, 2, "火球 6 + 燃烧2"),
		_make_intent(GameEnums.EnemyIntentType.DEBUFF, 0, GameEnums.Status.HALLUCINATION, 1, "致幻黑烟(幻觉1)"),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 8, -1, 0, "烈焰冲撞 8"),
	]
	return _make_enemy("cinder_imp", "焦炭小鬼", 18 + bonus_hp, intents)


static func _create_iron_sentinel(bonus_hp: int = 0) -> EnemyData:
	var intents: Array[Dictionary] = [
		_make_intent(GameEnums.EnemyIntentType.DEFEND, 9, -1, 0, "铁壁防御 +9"),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 10, -1, 0, "重锤猛砸 10"),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 6, GameEnums.Status.BLEED, 2, "锯刃横扫 6 + 流血2"),
	]
	return _make_enemy("iron_sentinel", "锈铁哨兵", 26 + bonus_hp, intents)


static func _create_corrupt_cultist(bonus_hp: int = 0) -> EnemyData:
	var intents: Array[Dictionary] = [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 7, -1, 0, "暗影斩 7"),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 4, GameEnums.Status.SILENCE, 1, "封语打击 4 + 沉默1"),
		_make_intent(GameEnums.EnemyIntentType.DEFEND, 5, -1, 0, "暗影障壁 +5"),
	]
	return _make_enemy("corrupt_cultist", "腐化信徒", 21 + bonus_hp, intents)


static func create_normal_encounter(tier: int) -> Dictionary:
	var safe_tier: int = maxi(0, tier)
	var bonus_hp: int = (safe_tier / 4) * 4
	var variant: int = safe_tier % 4
	var enemies: Array[EnemyData] = []
	var battle_event: int = GameEnums.BattleEvent.NONE
	var title: String = "普通战斗"

	match variant:
		0:
			enemies.append(_create_goblin_raider(bonus_hp))
			enemies.append(_create_cinder_imp(bonus_hp))
			battle_event = GameEnums.BattleEvent.NONE
			title = "林间伏击"
		1:
			enemies.append(_create_corrupt_cultist(bonus_hp))
			enemies.append(_create_goblin_raider(bonus_hp))
			battle_event = GameEnums.BattleEvent.CORRUPTION
			title = "腐化祭坛"
		2:
			enemies.append(_create_plague_shaman(bonus_hp))
			enemies.append(_create_iron_sentinel(bonus_hp))
			battle_event = GameEnums.BattleEvent.NONE
			title = "毒沼防线"
		_:
			enemies.append(_create_cinder_imp(bonus_hp))
			enemies.append(_create_plague_shaman(bonus_hp))
			battle_event = GameEnums.BattleEvent.CORRUPTION
			title = "焦土腐潮"

	return {
		"enemies": enemies,
		"event": battle_event,
		"title": title,
		"weaken_summary": "",
	}


static func create_elite_weaken_encounter() -> Dictionary:
	var intents: Array[Dictionary] = [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 10, -1, 0, "深渊重击 10"),
		_make_intent(GameEnums.EnemyIntentType.DEFEND, 9, -1, 0, "供能护盾 +9"),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 8, GameEnums.Status.POISON, 2, "毒蚀射线 8 + 中毒2"),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 6, GameEnums.Status.SILENCE, 1, "缄默震荡 6 + 沉默1"),
	]
	var elite: EnemyData = _make_enemy(
		"boss_core_warden",
		"深渊供能守卫",
		42,
		intents,
		false,
		true,
		false
	)
	var enemies: Array[EnemyData] = [elite]
	return {
		"enemies": enemies,
		"event": GameEnums.BattleEvent.NONE,
		"title": "【削弱精英】深渊供能守卫",
		"weaken_summary": "击败后永久削弱最终 Boss（生命 -20、攻击 -3，并解除腐化事件）",
	}


static func create_boss_encounter(weakened_count: int) -> Dictionary:
	var effective_weaken: int = maxi(0, weakened_count)
	var base_hp: int = 95
	var boss_hp: int = maxi(45, base_hp - effective_weaken * 20)
	var atk_reduction: int = mini(6, effective_weaken * 3)
	var def_reduction: int = mini(6, effective_weaken * 2)

	var atk1: int = maxi(4, 14 - atk_reduction)
	var atk2: int = maxi(4, 11 - atk_reduction)
	var def1: int = maxi(5, 12 - def_reduction)
	var atk3: int = maxi(4, 10 - atk_reduction)
	var atk4: int = maxi(5, 16 - atk_reduction)

	var boss_intents: Array[Dictionary] = [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, atk1, -1, 0, "深渊重斩 %d" % atk1),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, atk2, GameEnums.Status.BURN, 3, "狱火焚烧 %d + 燃烧3" % atk2),
		_make_intent(GameEnums.EnemyIntentType.DEFEND, def1, -1, 0, "腐化结界 +%d" % def1),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, atk3, GameEnums.Status.HALLUCINATION, 1, "迷幻冲击 %d + 幻觉1" % atk3),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, atk4, GameEnums.Status.BLEED, 2, "终焉撕裂 %d + 流血2" % atk4),
	]

	var boss_name: String = "深渊腐化领主" if effective_weaken == 0 else "深渊腐化领主（削弱）"
	var boss: EnemyData = _make_enemy(
		"abyss_sovereign",
		boss_name,
		boss_hp,
		boss_intents,
		true,
		false,
		false
	)

	var enemies: Array[EnemyData] = [boss]
	var battle_event: int = GameEnums.BattleEvent.NONE
	var title: String = ""
	var weaken_summary: String = ""

	if effective_weaken == 0:
		battle_event = GameEnums.BattleEvent.CORRUPTION
		var acolyte_intents: Array[Dictionary] = [
			_make_intent(GameEnums.EnemyIntentType.ATTACK, 6, GameEnums.Status.POISON, 1, "腐毒打击 6 + 中毒1"),
			_make_intent(GameEnums.EnemyIntentType.DEFEND, 6, -1, 0, "献祭护盾 +6"),
		]
		var acolyte: EnemyData = _make_enemy("corrupt_acolyte", "腐化侍从", 18, acolyte_intents)
		enemies.append(acolyte)
		title = "【Boss 决战】深渊腐化领主（完全体）"
		weaken_summary = "完全体 Boss（未削弱）：生命 %d、全额攻击、附带【腐化】事件与腐化侍从" % boss_hp
	else:
		battle_event = GameEnums.BattleEvent.NONE
		title = "【Boss 决战】深渊腐化领主（已削弱 x%d）" % effective_weaken
		weaken_summary = "已削弱 %d 次：Boss 生命 -%d、攻击 -%d，已解除【腐化】事件与腐化侍从" % [
			effective_weaken,
			base_hp - boss_hp,
			atk_reduction,
		]

	return {
		"enemies": enemies,
		"event": battle_event,
		"title": title,
		"weaken_summary": weaken_summary,
	}


static func create_zombie_enemy() -> EnemyData:
	var intents: Array[Dictionary] = [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 6, GameEnums.Status.POISON, 1, "尸毒啃咬 6 + 中毒1"),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 8, -1, 0, "腐尸猛扑 8"),
	]
	return _make_enemy(
		"corrupted_zombie",
		"腐化僵尸",
		14,
		intents,
		false,
		false,
		true
	)


static func get_all_relics() -> Array[Dictionary]:
	var relics: Array[Dictionary] = [
		{
			"id": "iron_shell",
			"name": "铁壳护符",
			"description": "每场战斗开始时获得 6 点护甲",
		},
		{
			"id": "element_core",
			"name": "元素共鸣核",
			"description": "每回合首次打出属性牌时额外获得 +1 大招充能",
		},
		{
			"id": "vampire_fang",
			"name": "噬血之牙",
			"description": "每击杀一名敌人恢复 4 点生命",
		},
		{
			"id": "serrated_edge",
			"name": "锯齿刃",
			"description": "每场战斗开始时对所有敌人施加 2 层流血",
		},
		{
			"id": "frost_lantern",
			"name": "霜魂提灯",
			"description": "每场战斗开始时获得 +2 点大招充能",
		},
	]
	return relics


static func get_random_relic(owned_ids: Array[String]) -> Dictionary:
	var available: Array[Dictionary] = []
	for relic: Dictionary in get_all_relics():
		var relic_id: String = str(relic.get("id", ""))
		if not owned_ids.has(relic_id):
			available.append(relic)
	if available.is_empty():
		return {}
	available.shuffle()
	return available[0].duplicate(true)
