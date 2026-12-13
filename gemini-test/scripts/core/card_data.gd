class_name CardData
extends RefCounted

var uid: int = 0
var id: String = ""
var card_name: String = ""
var cost: int = 1
var card_type: int = GameEnums.CardType.ATTACK
var element: int = GameEnums.Element.NONE
var is_basic_attack: bool = false
var damage: int = 0
var hit_count: int = 1
var element_gauge_add: int = 0
var poison_scale_per_stack: int = 0
var block: int = 0
var draw_count: int = 0
var energy_gain: int = 0
var apply_status: int = -1
var status_stacks: int = 0
var apply_to_self: bool = false
var synergy_status: int = -1
var synergy_bonus_damage: int = 0
var exhaust: bool = false
var target_all: bool = false
var is_engine_card: bool = false
var engine_id: String = ""
var description: String = ""
var custom_description: String = ""
var upgraded: bool = false


func duplicate_card() -> CardData:
	var copy: CardData = CardData.new()
	copy.uid = uid
	copy.id = id
	copy.card_name = card_name
	copy.cost = cost
	copy.card_type = card_type
	copy.element = element
	copy.is_basic_attack = is_basic_attack
	copy.damage = damage
	copy.hit_count = hit_count
	copy.element_gauge_add = element_gauge_add
	copy.poison_scale_per_stack = poison_scale_per_stack
	copy.block = block
	copy.draw_count = draw_count
	copy.energy_gain = energy_gain
	copy.apply_status = apply_status
	copy.status_stacks = status_stacks
	copy.apply_to_self = apply_to_self
	copy.synergy_status = synergy_status
	copy.synergy_bonus_damage = synergy_bonus_damage
	copy.exhaust = exhaust
	copy.target_all = target_all
	copy.is_engine_card = is_engine_card
	copy.engine_id = engine_id
	copy.description = description
	copy.custom_description = custom_description
	copy.upgraded = upgraded
	return copy


func upgrade() -> void:
	if upgraded:
		return
	upgraded = true
	if not card_name.ends_with("+"):
		card_name += "+"

	if is_engine_card:
		if cost > 0:
			cost -= 1
		refresh_description()
		return

	var improved: bool = false
	if damage > 0:
		if hit_count >= 2:
			damage += 1
		else:
			damage += 3
		improved = true
	if poison_scale_per_stack > 0:
		poison_scale_per_stack += 1
		improved = true
	if block > 0:
		block += 3
		improved = true
	if synergy_bonus_damage > 0:
		synergy_bonus_damage += 3
		improved = true
	if not improved and element_gauge_add > 0:
		element_gauge_add += 1
		improved = true
	if not improved and apply_status >= 0 and status_stacks > 0:
		status_stacks += 1
		improved = true
	if not improved and draw_count > 0:
		draw_count += 1
		improved = true
	if not improved and energy_gain > 0:
		energy_gain += 1
		improved = true
	if not improved and cost > 0:
		cost -= 1

	refresh_description()


func refresh_description() -> void:
	if custom_description != "":
		description = custom_description
		return

	var parts: Array[String] = []
	var target_prefix: String = "全体敌人" if target_all else "目标"
	if damage > 0:
		var elem_prefix: String = ""
		if element != GameEnums.Element.NONE:
			elem_prefix = GameEnums.element_name(element) + "属性"
		if hit_count > 1:
			parts.append("对%s造成%d×%d段%s伤害" % [target_prefix, damage, hit_count, elem_prefix])
		else:
			parts.append("对%s造成%d点%s伤害" % [target_prefix, damage, elem_prefix])
	if element_gauge_add > 0 and (element == GameEnums.Element.WATER or element == GameEnums.Element.FIRE):
		var gauge_elem: String = GameEnums.element_name(element)
		if hit_count > 1:
			parts.append("每段+%d%s计数" % [element_gauge_add, gauge_elem])
		else:
			parts.append("+%d%s计数" % [element_gauge_add, gauge_elem])
	if poison_scale_per_stack > 0:
		parts.append("目标每层中毒额外+%d伤害" % poison_scale_per_stack)
	if block > 0:
		parts.append("获得%d点护甲" % block)
	if apply_status >= 0 and status_stacks > 0:
		var status_target: String = "自身" if apply_to_self else target_prefix
		parts.append("施加%s%d层%s" % [status_target, status_stacks, GameEnums.status_name(apply_status)])
	if synergy_status >= 0 and synergy_bonus_damage > 0:
		parts.append("若目标处于%s则额外+%d伤害" % [GameEnums.status_name(synergy_status), synergy_bonus_damage])
	if draw_count > 0:
		parts.append("抽%d张牌" % draw_count)
	if energy_gain > 0:
		parts.append("获得%d点能量" % energy_gain)
	if is_basic_attack:
		parts.append("[基础攻击]")
	if exhaust:
		parts.append("[消耗]")
	description = "，".join(parts)
