class_name CombatUnit
extends RefCounted

const BLEED_DAMAGE_PER_STACK: int = 2
const POISON_REDUCTION_PER_STACK: float = 0.05
const POISON_MAX_REDUCTION: float = 0.60
const VULNERABLE_MULTIPLIER: float = 1.25

var unit_name: String = ""
var hp: int = 1
var max_hp: int = 1
var block: int = 0
var statuses: Dictionary = {}
var is_player: bool = false
var enemy_data: EnemyData = null
var intent_index: int = 0
var current_intent: Dictionary = {}
var death_processed: bool = false

# v2.0/v3.0 休眠/过载计数槽与停机周期追踪
var water_gauge: int = 0
var fire_gauge: int = 0
var was_frozen_this_cycle: bool = false


static func create_player(p_name: String, p_hp: int, p_max_hp: int) -> CombatUnit:
	var unit: CombatUnit = CombatUnit.new()
	unit.unit_name = p_name
	unit.max_hp = maxi(1, p_max_hp)
	unit.hp = clampi(p_hp, 0, unit.max_hp)
	unit.block = 0
	unit.statuses = {}
	unit.is_player = true
	unit.enemy_data = null
	unit.intent_index = 0
	unit.current_intent = {}
	unit.death_processed = false
	unit.water_gauge = 0
	unit.fire_gauge = 0
	unit.was_frozen_this_cycle = false
	return unit


static func create_enemy(p_enemy_data: EnemyData) -> CombatUnit:
	var unit: CombatUnit = CombatUnit.new()
	var data_copy: EnemyData = p_enemy_data.duplicate_enemy() if p_enemy_data != null else EnemyData.new()
	unit.unit_name = data_copy.enemy_name
	unit.max_hp = maxi(1, data_copy.max_hp)
	unit.hp = unit.max_hp
	unit.block = 0
	unit.statuses = {}
	unit.is_player = false
	unit.enemy_data = data_copy
	unit.intent_index = 0
	unit.current_intent = {}
	unit.death_processed = false
	unit.water_gauge = 0
	unit.fire_gauge = 0
	unit.was_frozen_this_cycle = false
	unit.refresh_current_intent()
	return unit


func is_alive() -> bool:
	return hp > 0


func get_status(s: int) -> int:
	return int(statuses.get(s, 0))


func add_status(s: int, stacks: int) -> void:
	if s < 0 or stacks <= 0:
		return
	statuses[s] = get_status(s) + stacks


func dec_status(s: int, stacks: int = 1) -> void:
	if s < 0 or stacks <= 0:
		return
	var current: int = get_status(s)
	if current <= 0:
		return
	var next_val: int = current - stacks
	if next_val <= 0:
		statuses.erase(s)
	else:
		statuses[s] = next_val


func clear_block() -> void:
	block = 0


func get_bleed_bonus_damage() -> int:
	return get_status(GameEnums.Status.BLEED) * BLEED_DAMAGE_PER_STACK


func has_vulnerable() -> bool:
	return get_status(GameEnums.Status.VULNERABLE) > 0


func get_incoming_damage(raw_amount: int, final_multiplier: float = 1.0) -> int:
	if raw_amount <= 0:
		return 0
	var after_bleed: int = raw_amount + get_bleed_bonus_damage()
	var after_vuln: int = int(floor(float(after_bleed) * VULNERABLE_MULTIPLIER)) if has_vulnerable() else after_bleed
	if absf(final_multiplier - 1.0) > 0.0001:
		return maxi(0, int(floor(float(after_vuln) * final_multiplier)))
	return after_vuln


func get_poison_reduction() -> float:
	var stacks: int = get_status(GameEnums.Status.POISON)
	if stacks <= 0:
		return 0.0
	return minf(POISON_MAX_REDUCTION, float(stacks) * POISON_REDUCTION_PER_STACK)


func get_poison_factor() -> float:
	return 1.0 - get_poison_reduction()


func get_poison_reduction_percent() -> int:
	return int(round(get_poison_reduction() * 100.0))


func apply_poison_modifier(base_value: int) -> int:
	if base_value <= 0:
		return 0
	if get_status(GameEnums.Status.POISON) <= 0:
		return base_value
	return maxi(0, int(floor(float(base_value) * get_poison_factor())))


func take_damage_detailed(raw_amount: int, final_multiplier: float = 1.0) -> Dictionary:
	if raw_amount <= 0 or not is_alive():
		return {
			"total": 0,
			"blocked": 0,
			"hp_lost": 0,
			"bleed_bonus": 0,
			"vulnerable_bonus": 0,
		}
	var bleed_bonus: int = get_bleed_bonus_damage()
	var after_bleed: int = raw_amount + bleed_bonus
	var after_vuln: int = int(floor(float(after_bleed) * VULNERABLE_MULTIPLIER)) if has_vulnerable() else after_bleed
	var vulnerable_bonus: int = after_vuln - after_bleed
	var total_damage: int = after_vuln
	if absf(final_multiplier - 1.0) > 0.0001:
		total_damage = maxi(0, int(floor(float(after_vuln) * final_multiplier)))

	var blocked: int = mini(block, total_damage)
	block -= blocked
	var remaining: int = total_damage - blocked
	var hp_before: int = hp
	hp = maxi(0, hp - remaining)
	var hp_lost: int = hp_before - hp
	return {
		"total": total_damage,
		"blocked": blocked,
		"hp_lost": hp_lost,
		"bleed_bonus": bleed_bonus,
		"vulnerable_bonus": vulnerable_bonus,
	}


func take_damage(raw_amount: int) -> int:
	var res: Dictionary = take_damage_detailed(raw_amount)
	return int(res.get("hp_lost", 0))


func take_direct_damage(amount: int) -> int:
	if amount <= 0 or not is_alive():
		return 0
	var hp_before: int = hp
	hp = maxi(0, hp - amount)
	return hp_before - hp


func heal(amount: int) -> int:
	if amount <= 0 or not is_alive():
		return 0
	var hp_before: int = hp
	hp = mini(max_hp, hp + amount)
	return hp - hp_before


func refresh_current_intent() -> void:
	if enemy_data == null or enemy_data.intents.is_empty():
		current_intent = {}
		return
	var safe_idx: int = intent_index % enemy_data.intents.size()
	current_intent = enemy_data.intents[safe_idx].duplicate(true)


func advance_intent() -> void:
	if enemy_data == null or enemy_data.intents.is_empty():
		current_intent = {}
		return
	intent_index = (intent_index + 1) % enemy_data.intents.size()
	refresh_current_intent()
