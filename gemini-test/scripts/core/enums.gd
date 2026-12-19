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
			return "休眠协议"
		Element.WOOD:
			return "逻辑病毒"
		Element.FIRE:
			return "热过载"
		Element.PHYSICAL:
			return "结构拆解"
		_:
			return "通用协议"


static func element_short_name(e: int) -> String:
	match e:
		Element.WATER:
			return "休眠"
		Element.WOOD:
			return "病毒"
		Element.FIRE:
			return "过载"
		Element.PHYSICAL:
			return "拆解"
		_:
			return "通用"


static func status_name(s: int) -> String:
	match s:
		Status.FREEZE:
			return "停机冻结"
		Status.SILENCE:
			return "指令静默"
		Status.HALLUCINATION:
			return "信号幻觉"
		Status.POISON:
			return "认知错乱"
		Status.BURN:
			return "熔毁过热"
		Status.BLEED:
			return "外壳裂解"
		Status.VULNERABLE:
			return "护甲破损"
		_:
			return "未知异常"


static func status_description(s: int) -> String:
	match s:
		Status.FREEZE:
			return "跳过下一回合行动（休眠计数满触发）"
		Status.SILENCE:
			return "只能执行基础指令"
		Status.HALLUCINATION:
			return "攻击时随机锁定目标"
		Status.POISON:
			return "每层降低5%攻防（上限60%），不衰减"
		Status.BURN:
			return "回合结束受到层数持续伤害（过载计数满触发2层）"
		Status.BLEED:
			return "受击每层额外+2伤害"
		Status.VULNERABLE:
			return "受到的伤害增加25%（回合末衰减1层）"
		_:
			return ""


static func card_type_name(t: int) -> String:
	match t:
		CardType.ATTACK:
			return "攻击指令"
		CardType.SKILL:
			return "战术指令"
		CardType.POWER:
			return "常驻协议"
		_:
			return "指令"


static func node_type_name(t: int) -> String:
	match t:
		NodeType.COMBAT:
			return "普通遭遇"
		NodeType.ELITE_WEAKEN:
			return "区域控制设施"
		NodeType.REST:
			return "休整舱"
		NodeType.SHOP:
			return "维护终端"
		NodeType.TREASURE:
			return "补给箱"
		_:
			return "未知舱室"


static func event_name(ev: int) -> String:
	match ev:
		BattleEvent.CORRUPTION:
			return "备份重启"
		_:
			return "舱室正常"


static func intent_type_name(t: int) -> String:
	match t:
		EnemyIntentType.ATTACK:
			return "攻击"
		EnemyIntentType.DEFEND:
			return "护盾"
		EnemyIntentType.BUFF:
			return "强化"
		EnemyIntentType.DEBUFF:
			return "干扰"
		EnemyIntentType.SUMMON:
			return "增援召唤"
		_:
			return "意图"


static func engine_name(engine_id: String) -> String:
	match engine_id:
		"fire_draw":
			return "过载过牌"
		"fire_power":
			return "过载协议"
		"water_draw":
			return "休眠过牌"
		"water_power":
			return "休眠协议"
		"wood_draw":
			return "病毒过牌"
		"wood_power":
			return "病毒协议"
		"physical_draw":
			return "拆解过牌"
		"physical_power":
			return "拆解协议"
		_:
			return engine_id


static func element_color(e: int) -> Color:
	match e:
		Element.WATER:
			return Color(0.28, 0.72, 0.96, 1.0)
		Element.WOOD:
			return Color(0.28, 0.78, 0.52, 1.0)
		Element.FIRE:
			return Color(0.95, 0.42, 0.26, 1.0)
		Element.PHYSICAL:
			return Color(0.84, 0.68, 0.36, 1.0)
		_:
			return Color(0.68, 0.72, 0.78, 1.0)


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
