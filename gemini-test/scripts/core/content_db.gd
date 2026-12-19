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
	p_custom_desc: String = "",
	p_is_unique: bool = false,
	p_is_opener: bool = false,
	p_burn_scale_dmg: int = 0,
	p_burn_scale_blk: int = 0,
	p_double_burn_fire: bool = false,
	p_flat_dr_turn: int = 0,
	p_refund_on_bleed: bool = false,
	p_frozen_splash_water: int = 0,
	p_double_next_atk: bool = false,
	p_upgrade_bonus_hits: int = 0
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
	c.is_unique = p_is_unique
	c.is_opener = p_is_opener
	c.burn_scale_damage = p_burn_scale_dmg
	c.burn_scale_block = p_burn_scale_blk
	c.double_burn_and_fire_turn = p_double_burn_fire
	c.flat_damage_reduction_turn = p_flat_dr_turn
	c.refund_on_bleed = p_refund_on_bleed
	c.frozen_splash_water = p_frozen_splash_water
	c.double_next_attack = p_double_next_atk
	c.upgrade_bonus_hits = p_upgrade_bonus_hits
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
		true, p_engine_id, p_desc,
		true, true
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
	p_is_zombie: bool = false,
	p_sprite_key: String = "",
	p_anim_prefix: String = ""
) -> EnemyData:
	var e: EnemyData = EnemyData.new()
	e.id = p_id
	e.enemy_name = p_name
	e.max_hp = p_max_hp
	e.is_boss = p_is_boss
	e.is_elite_weaken = p_is_elite_weaken
	e.is_zombie = p_is_zombie
	e.sprite_key = p_sprite_key
	e.anim_prefix = p_anim_prefix
	e.intents = []
	for intent: Dictionary in p_intents:
		e.intents.append(intent.duplicate(true))
	return e


static func create_starter_deck() -> Array[CardData]:
	# 初始指令库：15 张（全量科幻名词，休眠协议计数统一 +1）
	var deck: Array[CardData] = []
	for _i: int in range(4):
		deck.append(_make_card(
			"basic_strike", "机械重击", 1, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
			6, 0, 0, 0, -1, 0, -1, 0, true
		))
	for _j: int in range(4):
		deck.append(_make_card(
			"basic_defend", "隔离力场", 1, GameEnums.CardType.SKILL, GameEnums.Element.NONE,
			0, 5
		))
	# 休眠协议起步指令（+1 休眠计数）
	for _w: int in range(2):
		deck.append(_make_card(
			"water_bolt", "低温脉冲", 1, GameEnums.CardType.ATTACK, GameEnums.Element.WATER,
			5, 0, 0, 0, -1, 0, -1, 0, false, false, false, false, 1, 1
		))
	# 热过载起步指令（+2 过载计数）
	for _f: int in range(2):
		deck.append(_make_card(
			"ember_dart", "热流射束", 1, GameEnums.CardType.ATTACK, GameEnums.Element.FIRE,
			5, 0, 0, 0, -1, 0, -1, 0, false, false, false, false, 1, 2
		))
	# 逻辑病毒起步指令（直接施加认知错乱）
	deck.append(_make_card(
		"venom_thorn", "悖论注入", 1, GameEnums.CardType.ATTACK, GameEnums.Element.WOOD,
		5, 0, 0, 0, GameEnums.Status.POISON, 2
	))
	# 结构拆解起步指令（2段连击+外壳裂解，兼基础指令）
	deck.append(_make_card(
		"rend_strike", "双刃拆解", 1, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		3, 0, 0, 0, GameEnums.Status.BLEED, 1, -1, 0, true, false, false, false, 2
	))
	deck.append(_make_card(
		"quick_flurry", "高频双刺", 1, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		4, 0, 0, 0, -1, 0, -1, 0, true, false, false, false, 2
	))
	return deck


static func get_engine_card_pool() -> Array[CardData]:
	# 全部 8 张属性专属常驻协议均带【独有协议 + 优先加载】
	var pool: Array[CardData] = []
	pool.append(_make_engine_card(
		"fire_draw", "废热回收回路", 1, GameEnums.Element.FIRE,
		"【过载过牌】被熔毁过热敌方攻击时抽1张指令（回合开始不清空手牌）；敌方受熔毁过热伤害时获得伤害×0.5护盾"
	))
	pool.append(_make_engine_card(
		"fire_power", "超频散热核心", 2, GameEnums.Element.FIRE,
		"【过载协议】每次附加熔毁过热时获得1点能量；敌方受到的熔毁过热伤害×2"
	))
	pool.append(_make_engine_card(
		"water_draw", "休眠同步缓存", 1, GameEnums.Element.WATER,
		"【休眠过牌】下回合开始时每有1名停机冻结或刚重启敌方额外抽2张；敌方进入停机冻结时抽1张并回1能量"
	))
	pool.append(_make_engine_card(
		"water_power", "低温溢出协议", 2, GameEnums.Element.WATER,
		"【休眠协议】敌方停机冻结时周围敌方+1休眠计数；停机冻结敌方被击毁时将停机冻结转移给另一存活敌方"
	))
	pool.append(_make_engine_card(
		"wood_draw", "悖论数据汲取", 1, GameEnums.Element.WOOD,
		"【病毒过牌】攻击认知错乱层数>10的敌方时，抽1张指令"
	))
	pool.append(_make_engine_card(
		"wood_power", "全域逻辑覆写", 2, GameEnums.Element.WOOD,
		"【病毒协议】认知错乱敌方伤害-50%（与降攻乘算）；对认知错乱敌方增伤层数×5%；我方所有攻击额外+1层认知错乱"
	))
	pool.append(_make_engine_card(
		"physical_draw", "高频拆解节拍", 1, GameEnums.Element.PHYSICAL,
		"【拆解过牌】每累计施加4层外壳裂解，抽1张指令"
	))
	pool.append(_make_engine_card(
		"physical_power", "残骸零件回收", 2, GameEnums.Element.PHYSICAL,
		"【拆解协议】击毁外壳裂解敌方时回ceil(裂解×0.25)血(上限12)、+1能量、抽ceil(裂解×0.25)指令(上限5)"
	))
	return pool


static func get_non_engine_reward_cards() -> Array[CardData]:
	var pool: Array[CardData] = []

	# === 休眠协议（控场：所有攻击指令计数统一 +1）===
	pool.append(_make_card(
		"frost_spray", "广域制冷", 1, GameEnums.CardType.ATTACK, GameEnums.Element.WATER,
		4, 0, 0, 0, -1, 0, -1, 0, false, false, true, false, 1, 1
	))
	pool.append(_make_card(
		"ice_shatter", "停机处决", 1, GameEnums.CardType.ATTACK, GameEnums.Element.WATER,
		6, 0, 0, 0, -1, 0, GameEnums.Status.FREEZE, 10, false, false, false, false, 1, 1
	))
	pool.append(_make_card(
		"frost_ripple", "休眠溢散", 1, GameEnums.CardType.ATTACK, GameEnums.Element.WATER,
		4, 0, 0, 0, -1, 0, -1, 0, false, false, false, false, 1, 1, 0,
		false, "", "", false, false, 0, 0, false, 0, false, 1
	))
	pool.append(_make_card(
		"glacial_seal", "强制休眠", 2, GameEnums.CardType.SKILL, GameEnums.Element.WATER,
		0, 6, 0, 0, GameEnums.Status.FREEZE, 1
	))
	pool.append(_make_card(
		"silence_tide", "频段静默", 1, GameEnums.CardType.SKILL, GameEnums.Element.WATER,
		0, 4, 0, 0, GameEnums.Status.SILENCE, 2
	))
	pool.append(_make_card(
		"mirage_frost", "全息干扰", 1, GameEnums.CardType.SKILL, GameEnums.Element.WATER,
		0, 0, 0, 0, GameEnums.Status.HALLUCINATION, 2, -1, 0, false, false, true
	))

	# === 热过载（DoT 持续熔毁与废热盾）===
	pool.append(_make_card(
		"cinder_wave", "热浪扫射", 1, GameEnums.CardType.ATTACK, GameEnums.Element.FIRE,
		4, 0, 0, 0, -1, 0, -1, 0, false, false, true, false, 1, 2
	))
	pool.append(_make_card(
		"ignite_oil", "超频注入", 1, GameEnums.CardType.SKILL, GameEnums.Element.FIRE,
		0, 0, 0, 0, GameEnums.Status.BURN, 4
	))
	pool.append(_make_card(
		"blazing_hex", "广域过载", 1, GameEnums.CardType.SKILL, GameEnums.Element.FIRE,
		0, 0, 0, 0, GameEnums.Status.BURN, 3, -1, 0, false, false, true
	))
	pool.append(_make_card(
		"pyre_strike", "熔毁重击", 2, GameEnums.CardType.ATTACK, GameEnums.Element.FIRE,
		9, 0, 0, 0, GameEnums.Status.BURN, 4
	))
	pool.append(_make_card(
		"flame_detonate", "热核引爆", 1, GameEnums.CardType.ATTACK, GameEnums.Element.FIRE,
		6, 0, 0, 0, -1, 0, GameEnums.Status.BURN, 8, false, false, false, false, 1, 1
	))
	pool.append(_make_card(
		"ember_aegis_strike", "废热盾击", 1, GameEnums.CardType.ATTACK, GameEnums.Element.FIRE,
		4, 0, 0, 0, -1, 0, -1, 0, false, false, false, false, 1, 1, 0,
		false, "", "", false, false, 1, 1
	))
	pool.append(_make_card(
		"blaze_amplify", "过载倍频", 1, GameEnums.CardType.SKILL, GameEnums.Element.FIRE,
		0, 0, 0, 0, -1, 0, -1, 0, false, false, false, true, 1, 0, 0,
		false, "", "", false, false, 0, 0, true
	))

	# === 逻辑病毒（不衰减认知错乱与强制格式化大数字）===
	pool.append(_make_card(
		"toxic_spores", "逻辑广播", 1, GameEnums.CardType.SKILL, GameEnums.Element.WOOD,
		0, 0, 0, 0, GameEnums.Status.POISON, 3, -1, 0, false, false, true
	))
	pool.append(_make_card(
		"venom_infusion", "深度悖论", 1, GameEnums.CardType.SKILL, GameEnums.Element.WOOD,
		0, 4, 0, 0, GameEnums.Status.POISON, 4
	))
	pool.append(_make_card(
		"wither_verdict", "强制格式化", 2, GameEnums.CardType.ATTACK, GameEnums.Element.WOOD,
		7, 0, 0, 0, GameEnums.Status.POISON, 2, -1, 0, false, false, false, false, 1, 0, 2
	))
	pool.append(_make_card(
		"briar_barrier", "加密壁垒", 1, GameEnums.CardType.SKILL, GameEnums.Element.WOOD,
		0, 8, 0, 0, GameEnums.Status.POISON, 1
	))
	pool.append(_make_card(
		"bark_ward", "缓冲隔离层", 1, GameEnums.CardType.SKILL, GameEnums.Element.WOOD,
		0, 0, 0, 0, -1, 0, -1, 0, false, false, false, true, 1, 0, 0,
		false, "", "", false, false, 0, 0, false, 2
	))

	# === 结构拆解（高频多段连击与外壳裂解）===
	pool.append(_make_card(
		"combo_slash", "高频连斩", 1, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		3, 0, 0, 0, -1, 0, -1, 0, true, false, false, false, 3, 0, 0,
		false, "", "", false, false, 0, 0, false, 0, false, 0, false, 1
	))
	pool.append(_make_card(
		"crimson_rain", "工业旋切", 2, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		4, 0, 0, 0, GameEnums.Status.BLEED, 2, -1, 0, false, false, true, false, 2
	))
	pool.append(_make_card(
		"artery_cut", "装甲撬裂", 1, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		5, 0, 0, 0, GameEnums.Status.BLEED, 4
	))
	pool.append(_make_card(
		"blood_lunge", "弱点穿刺", 1, GameEnums.CardType.ATTACK, GameEnums.Element.PHYSICAL,
		5, 0, 0, 0, -1, 0, -1, 0, true, false, false, false, 1, 0, 0,
		false, "", "", false, false, 0, 0, false, 0, true
	))

	# === 通用协议（2 张独有协议过渡卡 + 4 张战术指令）===
	pool.append(_make_card(
		"generic_draw", "指令预取", 1, GameEnums.CardType.SKILL, GameEnums.Element.NONE,
		0, 0, 3, 0, -1, 0, -1, 0, false, false, false, true, 1, 0, 0,
		false, "", "", true, false
	))
	pool.append(_make_card(
		"generic_energy", "备用电容", 0, GameEnums.CardType.SKILL, GameEnums.Element.NONE,
		0, 0, 0, 2, -1, 0, -1, 0, false, true, false, true, 1, 0, 0,
		false, "", "", true, false
	))
	pool.append(_make_card(
		"quick_strike", "快检打击", 1, GameEnums.CardType.ATTACK, GameEnums.Element.NONE,
		5, 0, 1
	))
	pool.append(_make_card(
		"expose_strike", "破甲扫描", 1, GameEnums.CardType.ATTACK, GameEnums.Element.NONE,
		5, 0, 0, 0, GameEnums.Status.VULNERABLE, 2
	))
	pool.append(_make_card(
		"double_next_attack", "功率倍增", 1, GameEnums.CardType.SKILL, GameEnums.Element.NONE,
		0, 0, 0, 0, -1, 0, -1, 0, false, false, false, true, 1, 0, 0,
		false, "", "", false, false, 0, 0, false, 0, false, 0, true
	))
	pool.append(_make_card(
		"iron_fortress", "重型隔离盾", 2, GameEnums.CardType.SKILL, GameEnums.Element.NONE,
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


static func get_random_reward_cards(
	count: int = 3,
	source: String = "NORMAL",
	owned_unique_ids: Array[String] = []
) -> Array[CardData]:
	var take: int = maxi(0, count)
	if take == 0:
		return []

	var upper: String = source.to_upper()
	var engines: Array[CardData] = []
	for e: CardData in get_engine_card_pool():
		if e.is_unique and owned_unique_ids.has(e.id):
			continue
		engines.append(e)

	var normals: Array[CardData] = []
	for n: CardData in get_non_engine_reward_cards():
		if n.is_unique and owned_unique_ids.has(n.id):
			continue
		normals.append(n)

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


# === 第 1 层（仿真生态温室）敌人配置（零敌方控制意图）===
static func _create_drone_orb(bonus_hp: int = 0) -> EnemyData:
	var intents: Array[Dictionary] = [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 7, -1, 0, "激光点射 7"),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 5, GameEnums.Status.BLEED, 1, "扫描切裂 5 + 外壳裂解1"),
		_make_intent(GameEnums.EnemyIntentType.DEFEND, 6, -1, 0, "应急护盾 +6"),
	]
	return _make_enemy("enemy_drone_orb", "侦察无人机", 20 + bonus_hp, intents, false, false, false, "enemy_drone_orb")


static func _create_saw_gardener(bonus_hp: int = 0) -> EnemyData:
	var intents: Array[Dictionary] = [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 7, -1, 0, "圆锯横扫 7"),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 5, GameEnums.Status.BLEED, 2, "锯齿割裂 5 + 外壳裂解2"),
		_make_intent(GameEnums.EnemyIntentType.DEFEND, 5, -1, 0, "铁板防卫 +5"),
	]
	return _make_enemy("enemy_saw_gardener", "圆锯修剪机", 22 + bonus_hp, intents, false, false, false, "enemy_saw_gardener")


static func _create_bio_pod(bonus_hp: int = 0) -> EnemyData:
	var intents: Array[Dictionary] = [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 5, GameEnums.Status.POISON, 1, "错乱喷雾 5 + 认知错乱1"),
		_make_intent(GameEnums.EnemyIntentType.DEBUFF, 0, GameEnums.Status.POISON, 2, "悖论雾化(认知错乱2)"),
		_make_intent(GameEnums.EnemyIntentType.DEFEND, 7, -1, 0, "强化舱壁 +7"),
	]
	return _make_enemy("enemy_bio_pod", "温室培养舱", 20 + bonus_hp, intents, false, false, false, "enemy_bio_pod")


static func _create_spider_pruner(bonus_hp: int = 0) -> EnemyData:
	var intents: Array[Dictionary] = [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 6, GameEnums.Status.BURN, 2, "高温剪击 6 + 熔毁过热2"),
		_make_intent(GameEnums.EnemyIntentType.DEBUFF, 0, GameEnums.Status.BURN, 3, "过热喷吐(熔毁过热3)"),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 8, -1, 0, "发条突进 8"),
	]
	return _make_enemy("enemy_spider_pruner", "发条蜘蛛剪刀机", 18 + bonus_hp, intents, false, false, false, "enemy_spider_pruner")


static func _create_cannon_tank(bonus_hp: int = 0) -> EnemyData:
	var intents: Array[Dictionary] = [
		_make_intent(GameEnums.EnemyIntentType.DEFEND, 9, -1, 0, "重装盾板 +9"),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 10, -1, 0, "炮塔齐射 10"),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 6, GameEnums.Status.BLEED, 2, "破片扫射 6 + 外壳裂解2"),
	]
	return _make_enemy("enemy_cannon_tank", "履带炮塔机", 26 + bonus_hp, intents, false, false, false, "enemy_cannon_tank")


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
	var title: String = "仿真生态温室 · 普通遭遇"
	var allow_corruption: bool = visited_count >= 2

	match variant:
		0:
			enemies.append(_create_drone_orb(bonus_hp))
			enemies.append(_create_spider_pruner(bonus_hp))
			battle_event = GameEnums.BattleEvent.NONE
			title = "温室入口巡逻"
		1:
			enemies.append(_create_saw_gardener(bonus_hp))
			enemies.append(_create_drone_orb(bonus_hp))
			battle_event = GameEnums.BattleEvent.CORRUPTION if allow_corruption else GameEnums.BattleEvent.NONE
			title = "失控修剪廊道（备份重启）" if allow_corruption else "修剪廊道"
		2:
			enemies.append(_create_bio_pod(bonus_hp))
			enemies.append(_create_cannon_tank(bonus_hp))
			battle_event = GameEnums.BattleEvent.NONE
			title = "灌溉管道防线"
		_:
			enemies.append(_create_spider_pruner(bonus_hp))
			enemies.append(_create_bio_pod(bonus_hp))
			battle_event = GameEnums.BattleEvent.CORRUPTION if allow_corruption else GameEnums.BattleEvent.NONE
			title = "过载育苗区（备份重启）" if allow_corruption else "育苗观察区"

	return {
		"enemies": enemies,
		"event": battle_event,
		"title": title,
		"weaken_summary": "",
	}


static func create_elite_weaken_encounter(variant: int = 0) -> Dictionary:
	var is_sky_core: bool = (variant % 2 == 1)
	var elite_id: String = "facility_sky_core" if is_sky_core else "facility_safety_rail"
	var elite_name: String = "仿真天幕核心" if is_sky_core else "安全护栏守卫"
	var sprite_key: String = "enemy_bio_pod" if is_sky_core else "enemy_cannon_tank"
	var intents: Array[Dictionary] = [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 11, -1, 0, "高压拦截炮 11"),
		_make_intent(GameEnums.EnemyIntentType.DEFEND, 9, -1, 0, "设施隔离盾 +9"),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 8, GameEnums.Status.POISON, 2, "逻辑纠偏波 8 + 认知错乱2"),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 7, GameEnums.Status.BURN, 2, "过载排热 7 + 熔毁过热2"),
	]
	var elite: EnemyData = _make_enemy(
		elite_id,
		elite_name,
		44,
		intents,
		false,
		true,
		false,
		sprite_key
	)
	var enemies: Array[EnemyData] = [elite]
	return {
		"enemies": enemies,
		"event": GameEnums.BattleEvent.NONE,
		"title": "【区域控制设施】%s" % elite_name,
		"weaken_summary": "破坏后永久削弱层主·芙洛拉（生命 -25、攻击 -4、削弱召唤修剪蜂，并解除【备份重启】事件）",
	}


static func create_boss_minion_enemy(weakened_count: int = 0) -> EnemyData:
	var is_weakened: bool = weakened_count >= 1
	var hp: int = 12 if is_weakened else 20
	var atk1: int = 6 if is_weakened else 8
	var def1: int = 4 if is_weakened else 6
	var atk2: int = 5 if is_weakened else 7
	var intents: Array[Dictionary] = [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, atk1, GameEnums.Status.BLEED, 1, "修剪翼刃 %d + 外壳裂解1" % atk1),
		_make_intent(GameEnums.EnemyIntentType.DEFEND, def1, -1, 0, "蜂巢力场 +%d" % def1),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, atk2, GameEnums.Status.POISON, 1, "花粉干扰 %d + 认知错乱1" % atk2),
	]
	return _make_enemy(
		"abyss_minion",
		"温室修剪蜂",
		hp,
		intents,
		false,
		false,
		false,
		"enemy_drone_orb"
	)


static func create_boss_encounter(weakened_count: int) -> Dictionary:
	var effective_weaken: int = maxi(0, weakened_count)
	var base_hp: int = 125
	var boss_hp: int = maxi(65, base_hp - effective_weaken * 25)
	var atk_reduction: int = mini(8, effective_weaken * 4)
	var def_reduction: int = mini(6, effective_weaken * 3)

	var atk1: int = maxi(6, 18 - atk_reduction)
	var atk2: int = maxi(5, 14 - atk_reduction)
	var def1: int = maxi(6, 14 - def_reduction)
	var atk3: int = maxi(6, 17 - atk_reduction)

	var boss_intents: Array[Dictionary] = [
		_make_intent(GameEnums.EnemyIntentType.ATTACK, atk1, -1, 0, "巨剪修剪 %d" % atk1),
		_make_intent(GameEnums.EnemyIntentType.SUMMON, 0, -1, 0, "增援召唤：温室修剪蜂"),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, atk2, GameEnums.Status.BURN, 3, "温室热灼 %d + 熔毁过热3" % atk2),
		_make_intent(GameEnums.EnemyIntentType.DEFEND, def1, -1, 0, "天幕隔离罩 +%d" % def1),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, atk3, GameEnums.Status.BLEED, 2, "枝丫裁切 %d + 外壳裂解2" % atk3),
	]

	var boss_name: String = "首席园丁·芙洛拉" if effective_weaken == 0 else "首席园丁·芙洛拉（设施受损）"
	var boss: EnemyData = _make_enemy(
		"boss_flora",
		boss_name,
		boss_hp,
		boss_intents,
		true,
		false,
		false,
		"boss_flora",
		"boss_flora"
	)

	var enemies: Array[EnemyData] = [boss]
	var battle_event: int = GameEnums.BattleEvent.NONE
	var title: String = ""
	var weaken_summary: String = ""

	if effective_weaken == 0:
		battle_event = GameEnums.BattleEvent.CORRUPTION
		var acolyte_intents: Array[Dictionary] = [
			_make_intent(GameEnums.EnemyIntentType.ATTACK, 7, GameEnums.Status.POISON, 1, "园艺纠偏 7 + 认知错乱1"),
			_make_intent(GameEnums.EnemyIntentType.DEFEND, 6, -1, 0, "护栏防卫 +6"),
		]
		var acolyte: EnemyData = _make_enemy(
			"corrupt_acolyte",
			"护栏园丁机",
			20,
			acolyte_intents,
			false,
			false,
			false,
			"enemy_saw_gardener"
		)
		enemies.append(acolyte)
		title = "【第 1 层层主决战】首席园丁·芙洛拉（完全体）"
		weaken_summary = "完全体层主（设施完好）：生命 %d、全额攻击、召唤 20HP 修剪蜂、附带【备份重启】与护栏园丁机" % boss_hp
	else:
		battle_event = GameEnums.BattleEvent.NONE
		title = "【第 1 层层主决战】首席园丁·芙洛拉（设施破坏 ×%d）" % effective_weaken
		weaken_summary = "已破坏 %d 座控制设施：层主生命 -%d、攻击 -%d、修剪蜂削弱至 12HP，已解除【备份重启】与护卫" % [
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
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 6, GameEnums.Status.POISON, 1, "失控电击 6 + 认知错乱1"),
		_make_intent(GameEnums.EnemyIntentType.ATTACK, 8, -1, 0, "机骸猛扑 8"),
	]
	return _make_enemy(
		"corrupted_zombie",
		"暴走机骸",
		14,
		intents,
		false,
		false,
		true,
		"enemy_reanimated"
	)


static func get_core_relics() -> Array[Dictionary]:
	var core_relics: Array[Dictionary] = [
		{
			"id": "core_water",
			"name": "休眠核",
			"element": GameEnums.Element.WATER,
			"is_core": true,
			"is_energy_relic": false,
			"description": "休眠协议触发计数门槛由 4 降为 3（战前核心插槽单装备生效）",
		},
		{
			"id": "core_fire",
			"name": "过载核",
			"element": GameEnums.Element.FIRE,
			"is_core": true,
			"is_energy_relic": false,
			"description": "热过载触发计数门槛由 4 降为 3（战前核心插槽单装备生效）",
		},
		{
			"id": "core_wood",
			"name": "悖论核",
			"element": GameEnums.Element.WOOD,
			"is_core": true,
			"is_energy_relic": false,
			"description": "每次施加认知错乱时额外增加 1 层（战前核心插槽单装备生效）",
		},
		{
			"id": "core_physical",
			"name": "拆解核",
			"element": GameEnums.Element.PHYSICAL,
			"is_core": true,
			"is_energy_relic": false,
			"description": "每次施加外壳裂解时额外增加 1 层（战前核心插槽单装备生效）",
		},
	]
	return core_relics


static func get_core_relic_by_id(relic_id: String) -> Dictionary:
	for relic: Dictionary in get_core_relics():
		if str(relic.get("id", "")) == relic_id:
			return relic.duplicate(true)
	return {}


static func get_energy_relics() -> Array[Dictionary]:
	var energy_relics: Array[Dictionary] = [
		{
			"id": "energy_hp_curse",
			"name": "生物供血电池",
			"is_core": false,
			"is_energy_relic": true,
			"description": "【违禁超频电源·互斥单槽】每回合能量 +1，但最大生命 -20（最低保留 10）",
		},
		{
			"id": "energy_draw_curse",
			"name": "认知带宽压榨",
			"is_core": false,
			"is_energy_relic": true,
			"description": "【违禁超频电源·互斥单槽】每回合能量 +1，但每回合抽牌 -1",
		},
		{
			"id": "energy_deck_curse",
			"name": "冗余缓存盘",
			"is_core": false,
			"is_energy_relic": true,
			"description": "【违禁超频电源·互斥单槽】每回合能量 +1，但指令缓存集上限 +3（兼容23 / 精简18）",
		},
	]
	return energy_relics


static func get_regular_relics() -> Array[Dictionary]:
	var relics: Array[Dictionary] = [
		{
			"id": "iron_shell",
			"name": "应急力场壳",
			"is_core": false,
			"is_energy_relic": false,
			"description": "每场战斗开始时获得 6 点护盾",
		},
		{
			"id": "element_core",
			"name": "协议谐振器",
			"is_core": false,
			"is_energy_relic": false,
			"description": "每回合首次打出属性协议指令时额外获得 +1 中断充能",
		},
		{
			"id": "vampire_fang",
			"name": "纳米回收爪",
			"is_core": false,
			"is_energy_relic": false,
			"description": "每击毁一名敌方机体恢复 4 点生命",
		},
		{
			"id": "serrated_edge",
			"name": "工业锯齿刃",
			"is_core": false,
			"is_energy_relic": false,
			"description": "每场战斗开始时对所有敌方施加 2 层外壳裂解",
		},
		{
			"id": "frost_lantern",
			"name": "低温预充电容",
			"is_core": false,
			"is_energy_relic": false,
			"description": "每场战斗开始时获得 +2 点中断充能",
		},
	]
	return relics


static func get_all_relics() -> Array[Dictionary]:
	var combined: Array[Dictionary] = []
	for r: Dictionary in get_regular_relics():
		combined.append(r)
	for er: Dictionary in get_energy_relics():
		combined.append(er)
	return combined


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


static func get_shop_regular_relic_offers(owned_ids: Array[String], count: int = 2) -> Array[Dictionary]:
	var available: Array[Dictionary] = []
	for relic: Dictionary in get_all_relics():
		var relic_id: String = str(relic.get("id", ""))
		if not owned_ids.has(relic_id):
			available.append(relic)
	if available.is_empty():
		return []
	available.shuffle()
	var take: int = mini(maxi(0, count), available.size())
	var offers: Array[Dictionary] = []
	for i: int in range(take):
		offers.append(available[i].duplicate(true))
	return offers
