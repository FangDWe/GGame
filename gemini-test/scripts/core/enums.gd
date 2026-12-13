class_name GameEnums
extends RefCounted

enum Element {
	NONE,
	WATER,
	WOOD,
	FIRE,
	PHYSICAL,
}

enum Status {
	FREEZE,
	SILENCE,
	HALLUCINATION,
	POISON,
	BURN,
	BLEED,
	VULNERABLE,
}

enum CardType {
	ATTACK,
	SKILL,
	POWER,
}

enum NodeType {
	COMBAT,
	ELITE_WEAKEN,
	REST,
	SHOP,
	TREASURE,
}

enum BattleEvent {
	NONE,
	CORRUPTION,
}

enum EnemyIntentType {
	ATTACK,
	DEFEND,
	BUFF,
	DEBUFF,
	SUMMON,
}


static func element_name(e: int) -> String:
	match e:
		Element.WATER:
			return "水"
		Element.WOOD:
			return "木"
		Element.FIRE:
			return "火"
		Element.PHYSICAL:
			return "物理"
		_:
			return "无属性"


static func status_name(s: int) -> String:
	match s:
		Status.FREEZE:
			return "冻结"
		Status.SILENCE:
			return "沉默"
		Status.HALLUCINATION:
			return "幻觉"
		Status.POISON:
			return "中毒"
		Status.BURN:
			return "燃烧"
		Status.BLEED:
			return "流血"
		Status.VULNERABLE:
			return "易伤"
		_:
			return "未知"


static func status_description(s: int) -> String:
	match s:
		Status.FREEZE:
			return "跳过下一回合行动（水计数满触发）"
		Status.SILENCE:
			return "只能使用基础攻击牌"
		Status.HALLUCINATION:
			return "攻击时随机选取目标"
		Status.POISON:
			return "每层降低5%攻防（上限60%），不衰减"
		Status.BURN:
			return "回合结束受到层数持续伤害（火计数满触发2层）"
		Status.BLEED:
			return "受击每层额外+2伤害"
		Status.VULNERABLE:
			return "受到的伤害增加25%（回合末衰减1层）"
		_:
			return ""


static func card_type_name(t: int) -> String:
	match t:
		CardType.ATTACK:
			return "攻击"
		CardType.SKILL:
			return "技能"
		CardType.POWER:
			return "能力"
		_:
			return "卡牌"


static func node_type_name(t: int) -> String:
	match t:
		NodeType.COMBAT:
			return "普通战斗"
		NodeType.ELITE_WEAKEN:
			return "削弱精英"
		NodeType.REST:
			return "休息处"
		NodeType.SHOP:
			return "商店"
		NodeType.TREASURE:
			return "宝箱"
		_:
			return "未知节点"


static func event_name(ev: int) -> String:
	match ev:
		BattleEvent.CORRUPTION:
			return "腐化"
		_:
			return "无事件"


static func intent_type_name(t: int) -> String:
	match t:
		EnemyIntentType.ATTACK:
			return "攻击"
		EnemyIntentType.DEFEND:
			return "防御"
		EnemyIntentType.BUFF:
			return "强化"
		EnemyIntentType.DEBUFF:
			return "减益"
		EnemyIntentType.SUMMON:
			return "召唤"
		_:
			return "意图"


static func engine_name(engine_id: String) -> String:
	match engine_id:
		"fire_draw":
			return "火过牌"
		"fire_power":
			return "火能力"
		"water_draw":
			return "水过牌"
		"water_power":
			return "水能力"
		"wood_draw":
			return "木过牌"
		"wood_power":
			return "木能力"
		"physical_draw":
			return "物理过牌"
		"physical_power":
			return "物理能力"
		_:
			return engine_id


static func element_color(e: int) -> Color:
	match e:
		Element.WATER:
			return Color(0.22, 0.65, 0.96, 1.0)
		Element.WOOD:
			return Color(0.24, 0.76, 0.38, 1.0)
		Element.FIRE:
			return Color(0.95, 0.36, 0.22, 1.0)
		Element.PHYSICAL:
			return Color(0.84, 0.64, 0.32, 1.0)
		_:
			return Color(0.65, 0.68, 0.72, 1.0)


static func element_to_status(e: int) -> int:
	match e:
		Element.WATER:
			return Status.FREEZE
		Element.WOOD:
			return Status.POISON
		Element.FIRE:
			return Status.BURN
		Element.PHYSICAL:
			return Status.BLEED
		_:
			return -1
