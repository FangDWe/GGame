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
	p_apply_to_self: bool = false,
	p_hit_count: int = 1,
	p_element_gauge_add: int = 0,
	p_poison_scale: int = 0,
	p_is_engine: bool = false,
	p_engine_id: String = "",
	p_custom_desc: String = ""
) -> CardData:
	var c: CardData = CardData.new()
	c.id = p_id
	c.card_name = p_name
	c.cost = p_cost
	c.card_type = p_type
	c.element = p_element
	c.damage = p_damage
	c.hit_count = maxi(1, p_hit_count)
	c.element_gauge_add = maxi(0, p_element_gauge_add)
	c.poison_scale_per_stack = maxi(0, p_poison_scale)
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
	c.is_engine_card = p_is_engine
	c.engine_id = p_engine_id
	c.custom_description = p_custom_desc
	c.refresh_description()
	return c


static func _make_engine_card(
	p_engine_id: String,
	p_name: String,
	p_cost: int,
	p_element: int,
	p_desc: String
) -> CardData:
	return _make_card(
		"engine_" + p_engine_id,
		p_name,
		p_cost,
		GameEnums.CardType.POWER,
		p_element,
		0, 0, 0, 0, -1, 0, -1, 0,
		false, false, false, false,
		1, 0, 0,
		true, p_engine_id, p_desc
	)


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
	# v2.0 初始收藏池：15 张（开局直接满足最小出战数，覆盖基础攻防与四属性差异化起步牌）
	var deck: Array[CardData] = []
	for _i: int in range(4):
		deck.append(_make_card(
			"basic_strike", "基础打击", 1, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
			6, 0, 0, 0, -1, 0, -1, 0, true
		))
	for _j: int in range(4):
		deck.append(_make_card(
			"basic_defend", "基础防御", 1, GameEnums.CardType.SKILL, GameEnums.Element.NONE,
			0, 5
		))
	# 水属性起步牌（仅涨水计数，不直接冻结）
	for _w: int in range(2):
		deck.append(_make_card(
			"water_bolt", "水流箭", 1, GameEnums.CardType.ATTACK, GameEnums.Element.WATER,
			5, 0, 0, 0, -1, 0, -1, 0, false, false, false, false, 1, 2
		))
	# 火属性起步牌（仅涨火计数，满4触发2层燃烧）
	for _f: int in range(2):
		deck.append(_make_card(
			"ember_dart", "火星矢", 1, GameEnums.CardType.ATTACK, GameEnums.Element.FIRE,
			5, 0, 0, 0, -1, 0, -1, 0, false, false, false, false, 1, 2
		))
	# 木属性起步牌（直接叠中毒）
	deck.append(_make_card(
		"venom_thorn", "毒棘刺", 1, GameEnums.CardType.ATTACK, GameEnums.Element.WOOD,
		5, 0, 0, 0, GameEnums.Status.POISON, 2
	))
	# 物理属性起步牌（2段连击+流血，兼基础攻击）
	deck.append(_make_card(
		"rend_strike", "裂伤双斩", 1, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		3, 0, 0, 0, GameEnums.Status.BLEED, 1, -1, 0, true, false, false, false, 2
	))
	deck.append(_make_card(
		"quick_flurry", "疾风双刺", 1, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		4, 0, 0, 0, -1, 0, -1, 0, true, false, false, false, 2
	))
	return deck


static func get_engine_card_pool() -> Array[CardData]:
	var pool: Array[CardData] = []
	# 火专属过牌 & 能力
	pool.append(_make_engine_card(
		"fire_draw", "余烬循环", 1, GameEnums.Element.FIRE,
		"【火过牌】被燃烧敌人攻击时抽1张卡（回合开始不清空手牌）；敌人受燃烧伤害时获得伤害×0.5护甲"
	))
	pool.append(_make_engine_card(
		"fire_power", "炎狱核心", 2, GameEnums.Element.FIRE,
		"【火能力】每次附加燃烧时获得1点能量；敌人受到的燃烧伤害×2"
	))
	# 水专属过牌 & 能力
	pool.append(_make_engine_card(
		"water_draw", "冰潮涌动", 1, GameEnums.Element.WATER,
		"【水过牌】下回合开始时每有1名冻结或刚解冻敌人额外抽2张；敌人进入冻结时抽1张并回1能量"
	))
	pool.append(_make_engine_card(
		"water_power", "绝对零度", 2, GameEnums.Element.WATER,
		"【水能力】敌人被冻结时周围敌人+1水计数；冻结敌人被击杀时将冻结转移给另一存活敌人"
	))
	# 木专属过牌 & 能力
	pool.append(_make_engine_card(
		"wood_draw", "剧毒汲取", 1, GameEnums.Element.WOOD,
		"【木过牌】攻击中毒层数>10的敌人时，抽1张卡"
	))
	pool.append(_make_engine_card(
		"wood_power", "森罗毒域", 2, GameEnums.Element.WOOD,
		"【木能力】中毒敌伤害-50%（与降攻乘算）；对中毒敌增伤层数×5%；我方所有攻击额外+1层中毒"
	))
	# 物理专属过牌 & 能力
	pool.append(_make_engine_card(
		"physical_draw", "血战节奏", 1, GameEnums.Element.PHYSICAL,
		"【物理过牌】每累计施加4层流血，抽1张卡"
	))
	pool.append(_make_engine_card(
		"physical_power", "嗜血收割", 2, GameEnums.Element.PHYSICAL,
		"【物理能力】击杀流血敌时回ceil(流血×0.25)血(上限12)、+1能量、抽ceil(流血×0.25)卡(上限5)"
	))
	return pool


static func get_non_engine_reward_cards() -> Array[CardData]:
	var pool: Array[CardData] = []

	# === 水属性（控制：涨水计数为主 + 高费/0伤直控牌）===
	pool.append(_make_card(
		"tidal_pulse", "潮汐脉冲", 1, GameEnums.CardType.ATTACK, GameEnums.Element.WATER,
		6, 0, 0, 0, -1, 0, -1, 0, false, false, false, false, 1, 2
	))
	pool.append(_make_card(
		"frost_spray", "寒霜散射", 1, GameEnums.CardType.ATTACK, GameEnums.Element.WATER,
		4, 0, 0, 0, -1, 0, -1, 0, false, false, true, false, 1, 2
	))
	pool.append(_make_card(
		"ice_shatter", "碎冰强击", 1, GameEnums.CardType.ATTACK, GameEnums.Element.WATER,
		6, 0, 0, 0, -1, 0, GameEnums.Status.FREEZE, 10, false, false, false, false, 1, 1
	))
	pool.append(_make_card(
		"glacial_seal", "绝对冰封", 2, GameEnums.CardType.SKILL, GameEnums.Element.WATER,
		0, 6, 0, 0, GameEnums.Status.FREEZE, 1
	))
	pool.append(_make_card(
		"silence_tide", "静默寒流", 1, GameEnums.CardType.SKILL, GameEnums.Element.WATER,
		0, 4, 0, 0, GameEnums.Status.SILENCE, 2
	))
	pool.append(_make_card(
		"mirage_frost", "冰雾幻境", 1, GameEnums.CardType.SKILL, GameEnums.Element.WATER,
		0, 0, 0, 0, GameEnums.Status.HALLUCINATION, 2, -1, 0, false, false, true
	))

	# === 火属性（DoT：涨火计数牌 + 多张直接附着燃烧的火牌）===
	pool.append(_make_card(
		"flare_bolt", "烈焰箭", 1, GameEnums.CardType.ATTACK, GameEnums.Element.FIRE,
		6, 0, 0, 0, -1, 0, -1, 0, false, false, false, false, 1, 2
	))
	pool.append(_make_card(
		"cinder_wave", "余烬浪潮", 1, GameEnums.CardType.ATTACK, GameEnums.Element.FIRE,
		4, 0, 0, 0, -1, 0, -1, 0, false, false, true, false, 1, 2
	))
	pool.append(_make_card(
		"ignite_oil", "泼油引燃", 1, GameEnums.CardType.SKILL, GameEnums.Element.FIRE,
		0, 0, 0, 0, GameEnums.Status.BURN, 4
	))
	pool.append(_make_card(
		"blazing_hex", "灼热诅咒", 1, GameEnums.CardType.SKILL, GameEnums.Element.FIRE,
		0, 0, 0, 0, GameEnums.Status.BURN, 3, -1, 0, false, false, true
	))
	pool.append(_make_card(
		"pyre_strike", "火葬重击", 2, GameEnums.CardType.ATTACK, GameEnums.Element.FIRE,
		9, 0, 0, 0, GameEnums.Status.BURN, 4
	))
	pool.append(_make_card(
		"flame_detonate", "烈焰引爆", 1, GameEnums.CardType.ATTACK, GameEnums.Element.FIRE,
		6, 0, 0, 0, -1, 0, GameEnums.Status.BURN, 8, false, false, false, false, 1, 1
	))

	# === 木属性（一击大数字：叠毒牌 + 按中毒层数核爆终结技）===
	pool.append(_make_card(
		"toxic_spores", "毒雾孢子", 1, GameEnums.CardType.SKILL, GameEnums.Element.WOOD,
		0, 0, 0, 0, GameEnums.Status.POISON, 3, -1, 0, false, false, true
	))
	pool.append(_make_card(
		"venom_infusion", "浓缩剧毒", 1, GameEnums.CardType.SKILL, GameEnums.Element.WOOD,
		0, 4, 0, 0, GameEnums.Status.POISON, 4
	))
	pool.append(_make_card(
		"blight_fang", "蚀毒之牙", 1, GameEnums.CardType.ATTACK, GameEnums.Element.WOOD,
		6, 0, 0, 0, GameEnums.Status.POISON, 3
	))
	pool.append(_make_card(
		"cataclysm_bloom", "森罗核爆", 2, GameEnums.CardType.ATTACK, GameEnums.Element.WOOD,
		10, 0, 0, 0, -1, 0, -1, 0, false, false, false, false, 1, 0, 3
	))
	pool.append(_make_card(
		"wither_verdict", "枯萎裁决", 2, GameEnums.CardType.ATTACK, GameEnums.Element.WOOD,
		12, 0, 0, 0, GameEnums.Status.POISON, 2, -1, 0, false, false, false, false, 1, 0, 2
	))
	pool.append(_make_card(
		"briar_barrier", "荆棘壁垒", 1, GameEnums.CardType.SKILL, GameEnums.Element.WOOD,
		0, 8, 0, 0, GameEnums.Status.POISON, 1
	))

	# === 物理属性（连击：低费多段攻击 + 快速叠流血）===
	pool.append(_make_card(
		"triple_slash", "三连疾斩", 1, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		3, 0, 0, 0, -1, 0, -1, 0, true, false, false, false, 3
	))
	pool.append(_make_card(
		"blade_flurry", "狂风四连", 1, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		2, 0, 0, 0, GameEnums.Status.BLEED, 1, -1, 0, false, false, false, false, 4
	))
	pool.append(_make_card(
		"serrated_twin", "锯齿双刺", 0, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		2, 0, 0, 0, GameEnums.Status.BLEED, 1, -1, 0, true, false, false, false, 2
	))
	pool.append(_make_card(
		"crimson_rain", "血雨旋风", 2, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		4, 0, 0, 0, GameEnums.Status.BLEED, 2, -1, 0, false, false, true, false, 2
	))
	pool.append(_make_card(
		"artery_cut", "割脉猛击", 1, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		5, 0, 0, 0, GameEnums.Status.BLEED, 4
	))
	pool.append(_make_card(
		"blood_execute", "血刃处决", 1, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		6, 0, 0, 0, -1, 0, GameEnums.Status.BLEED, 6, false, false, false, false, 2
	))

	# === 少量无属性战术控制/纯防卡（大幅减少通用过牌与能力）===
	pool.append(_make_card(
		"psyche_bolt", "幻痛冲击", 1, GameEnums.CardType.ATTACK, GameEnums.Element.NONE,
		5, 0, 0, 0, GameEnums.Status.HALLUCINATION, 2, GameEnums.Status.HALLUCINATION, 6
	))
	pool.append(_make_card(
		"iron_fortress", "钢铁要塞", 2, GameEnums.CardType.SKILL, GameEnums.Element.NONE,
		0, 14
	))

	return pool


static func get_reward_card_pool() -> Array[CardData]:
	var all_cards: Array[CardData] = []
	for c: CardData in get_non_engine_reward_cards():
		all_cards.append(c)
	for e: CardData in get_engine_card_pool():
		all_cards.append(e)
	return all_cards


static func get_engine_drop_chance(source: String) -> float:
	var upper: String = source.to_upper()
	if upper == "ELITE" or upper == "SHOP":
		return 0.65
	return 0.15


static func get_random_reward_cards(count: int = 3, source: String = "NORMAL") -> Array[CardData]:
	var take: int = maxi(0, count)
	if take == 0:
		return []

	var upper: String = source.to_upper()
	var engines: Array[CardData] = get_engine_card_pool()
	var normals: Array[CardData] = get_non_engine_reward_cards()
	engines.shuffle()
	normals.shuffle()

	var result: Array[CardData] = []
	var engine_count: int = 0
	var primary_chance: float = get_engine_drop_chance(upper)
	if randf() < primary_chance and not engines.is_empty():
		engine_count = 1
		if (upper == "ELITE" or upper == "SHOP") and take >= 4 and engines.size() >= 2 and randf() < 0.25:
			engine_count = 2

	engine_count = mini(engine_count, mini(take, engines.size()))
	for i: int in range(engine_count):
		result.append(engines[i].duplicate_card())

	var remain: int = take - result.size()
	for j: int in range(mini(remain, normals.size())):
		result.append(normals[j].duplicate_card())

	# 若所需数量大于非引擎卡数量，兜底从剩余引擎卡补齐
	var extra_idx: int = engine_count
	while result.size() < take and extra_idx < engines.size():
		result.append(engines[extra_idx].duplicate_card())
		extra_idx += 1

	result.shuffle()
	return result


static func get_card_by_id(card_id: String) -> CardData:
	for c: CardData in create_starter_deck():
		if c.id == card_id:
			return c.duplicate_card()
	for r: CardData in get_reward_card_pool():
		if r.id == card_id:
			return r.duplicate_card()
	return null


static func get_engine_card_by_id(engine_id: String) -> CardData:
	for e: CardData in get_engine_card_pool():
		if e.engine_id == engine_id:
			return e.duplicate_card()
	return null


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


static func is_normal_encounter_corrupted(tier: int, visited_count: int) -> bool:
	if visited_count < 2:
		return false
	var safe_tier: int = maxi(0, tier)
	return (safe_tier % 2) == 1


static func create_normal_encounter(tier: int, visited_count: int = 0) -> Dictionary:
	var safe_tier: int = maxi(0, tier)
	var bonus_hp: int = (safe_tier / 4) * 4
	var variant: int = safe_tier % 4
	var enemies: Array[EnemyData] = []
	var battle_event: int = GameEnums.BattleEvent.NONE
	var title: String = "普通战斗"
	var allow_corruption: bool = visited_count >= 2

	match variant:
		0:
			enemies.append(_create_goblin_raider(bonus_hp))
			enemies.append(_create_cinder_imp(bonus_hp))
			battle_event = GameEnums.BattleEvent.NONE
			title = "林间伏击"
		1:
			enemies.append(_create_corrupt_cultist(bonus_hp))
			enemies.append(_create_goblin_raider(bonus_hp))
			battle_event = GameEnums.BattleEvent.CORRUPTION if allow_corruption else GameEnums.BattleEvent.NONE
			title = "腐化祭坛" if allow_corruption else "林地祭坛"
		2:
			enemies.append(_create_plague_shaman(bonus_hp))
			enemies.append(_create_iron_sentinel(bonus_hp))
			battle_event = GameEnums.BattleEvent.NONE
			title = "毒沼防线"
		_:
			enemies.append(_create_cinder_imp(bonus_hp))
			enemies.append(_create_plague_shaman(bonus_hp))
			battle_event = GameEnums.BattleEvent.CORRUPTION if allow_corruption else GameEnums.BattleEvent.NONE
			title = "焦土腐潮" if allow_corruption else "焦土哨站"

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


static func get_core_relics() -> Array[Dictionary]:
	var core_relics: Array[Dictionary] = [
		{
			"id": "core_water",
			"name": "水核遗物",
			"element": GameEnums.Element.WATER,
			"is_core": true,
			"description": "水属性异常触发计数门槛由 4 降为 3",
		},
		{
			"id": "core_fire",
			"name": "火核遗物",
			"element": GameEnums.Element.FIRE,
			"is_core": true,
			"description": "火属性异常触发计数门槛由 4 降为 3",
		},
		{
			"id": "core_wood",
			"name": "木核遗物",
			"element": GameEnums.Element.WOOD,
			"is_core": true,
			"description": "每次施加中毒时额外增加 1 层",
		},
		{
			"id": "core_physical",
			"name": "物理核遗物",
			"element": GameEnums.Element.PHYSICAL,
			"is_core": true,
			"description": "每次施加流血时额外增加 1 层",
		},
	]
	return core_relics


static func get_core_relic_by_id(relic_id: String) -> Dictionary:
	for relic: Dictionary in get_core_relics():
		if str(relic.get("id", "")) == relic_id:
			return relic.duplicate(true)
	return {}


static func get_all_relics() -> Array[Dictionary]:
	var relics: Array[Dictionary] = [
		{
			"id": "iron_shell",
			"name": "铁壳护符",
			"is_core": false,
			"description": "每场战斗开始时获得 6 点护甲",
		},
		{
			"id": "element_core",
			"name": "元素共鸣核",
			"is_core": false,
			"description": "每回合首次打出属性牌时额外获得 +1 大招充能",
		},
		{
			"id": "vampire_fang",
			"name": "噬血之牙",
			"is_core": false,
			"description": "每击杀一名敌人恢复 4 点生命",
		},
		{
			"id": "serrated_edge",
			"name": "锯齿刃",
			"is_core": false,
			"description": "每场战斗开始时对所有敌人施加 2 层流血",
		},
		{
			"id": "frost_lantern",
			"name": "霜魂提灯",
			"is_core": false,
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
