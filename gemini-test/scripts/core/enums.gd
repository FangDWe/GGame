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
		_:
			return "未知"


static func status_description(s: int) -> String:
	match s:
		Status.FREEZE:
			return "跳过下一回合行动"
		Status.SILENCE:
			return "只能使用基础攻击牌"
		Status.HALLUCINATION:
			return "攻击时随机选取目标"
		Status.POISON:
			return "攻击力与获得护甲下降"
		Status.BURN:
			return "回合结束受到持续灼烧伤害"
		Status.BLEED:
			return "受到的伤害增加"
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
		_:
			return "意图"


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
