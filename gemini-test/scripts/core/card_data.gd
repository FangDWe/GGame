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

# v3.0 新词条与特效参数
var is_unique: bool = false
var is_opener: bool = false
var burn_scale_damage: int = 0
var burn_scale_block: int = 0
var double_burn_and_fire_turn: bool = false
var flat_damage_reduction_turn: int = 0
var refund_on_bleed: bool = false
var frozen_splash_water: int = 0
var double_next_attack: bool = false
var upgrade_bonus_hits: int = 0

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
	copy.is_unique = is_unique
	copy.is_opener = is_opener
	copy.burn_scale_damage = burn_scale_damage
	copy.burn_scale_block = burn_scale_block
	copy.double_burn_and_fire_turn = double_burn_and_fire_turn
	copy.flat_damage_reduction_turn = flat_damage_reduction_turn
	copy.refund_on_bleed = refund_on_bleed
	copy.frozen_splash_water = frozen_splash_water
	copy.double_next_attack = double_next_attack
	copy.upgrade_bonus_hits = upgrade_bonus_hits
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

	# v3.0 专属精准升级规则
	if id == "expose_strike":
		damage += 3
		status_stacks += 1
		refresh_description()
		return
	if id == "generic_draw":
		draw_count += 1
		refresh_description()
		return
	if id == "generic_energy":
		energy_gain += 1
		refresh_description()
		return
	if double_burn_and_fire_turn or double_next_attack:
		if cost > 0:
			cost -= 1
		refresh_description()
		return
	if flat_damage_reduction_turn > 0:
		flat_damage_reduction_turn += 1
		refresh_description()
		return
	if upgrade_bonus_hits > 0:
		hit_count += upgrade_bonus_hits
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
		var desc_text: String = custom_description
		var tags: Array[String] = []
		if is_unique and not desc_text.contains("[独有协议]"):
			tags.append("[独有协议]")
		if is_opener and not desc_text.contains("[优先加载]"):
			tags.append("[优先加载]")
		if not tags.is_empty():
			desc_text += " " + "".join(tags)
		description = desc_text
		return

	var parts: Array[String] = []
	var target_prefix: String = "全体敌方" if target_all else "目标"
	if damage > 0:
		var elem_prefix: String = ""
		if element != GameEnums.Element.NONE:
			elem_prefix = GameEnums.element_short_name(element)
		if hit_count > 1:
			parts.append("对%s造成%d×%d段%s伤害" % [target_prefix, damage, hit_count, elem_prefix])
		else:
			parts.append("对%s造成%d点%s伤害" % [target_prefix, damage, elem_prefix])
	if burn_scale_damage > 0:
		parts.append("目标每层熔毁过热额外+%d伤害" % burn_scale_damage)
	if burn_scale_block > 0:
		parts.append("目标每层熔毁过热获得%d点护盾" % burn_scale_block)
	if element_gauge_add > 0 and (element == GameEnums.Element.WATER or element == GameEnums.Element.FIRE):
		var gauge_label: String = "休眠计数" if element == GameEnums.Element.WATER else "过载计数"
		if hit_count > 1:
			parts.append("每段+%d%s" % [element_gauge_add, gauge_label])
		else:
			parts.append("+%d%s" % [element_gauge_add, gauge_label])
	if frozen_splash_water > 0:
		parts.append("若目标处于停机冻结则对全体敌方+%d休眠计数" % frozen_splash_water)
	if double_burn_and_fire_turn:
		parts.append("本回合施加熔毁过热层数与过载计数翻倍")
	if poison_scale_per_stack > 0:
		parts.append("目标每层认知错乱额外+%d伤害" % poison_scale_per_stack)
	if flat_damage_reduction_turn > 0:
		parts.append("本回合每次受敌伤害-%d" % flat_damage_reduction_turn)
	if refund_on_bleed:
		parts.append("命中外壳裂解目标返还能量并额外施加1层外壳裂解")
	if double_next_attack:
		parts.append("本回合下一次攻击伤害翻倍")
	if block > 0:
		parts.append("获得%d点护盾" % block)
	if apply_status >= 0 and status_stacks > 0:
		var status_target: String = "自身" if apply_to_self else target_prefix
		var unit_word: String = "回合" if apply_status == GameEnums.Status.VULNERABLE else "层"
		parts.append("施加%s%d%s%s" % [status_target, status_stacks, unit_word, GameEnums.status_name(apply_status)])
	if synergy_status >= 0 and synergy_bonus_damage > 0:
		parts.append("若目标处于%s则额外+%d伤害" % [GameEnums.status_name(synergy_status), synergy_bonus_damage])
	if draw_count > 0:
		parts.append("抽取%d张指令" % draw_count)
	if energy_gain > 0:
		parts.append("获得%d点能量" % energy_gain)
	if is_basic_attack:
		parts.append("[基础指令]")
	if is_unique:
		parts.append("[独有协议]")
	if is_opener:
		parts.append("[优先加载]")
	if exhaust:
		parts.append("[单次消耗]")
	description = "，".join(parts)
