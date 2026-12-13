class_name CombatUnit
extends RefCounted

const BLEED_DAMAGE_PER_STACK: int = 2
const POISON_MULTIPLIER: float = 0.75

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


func get_incoming_damage(raw_amount: int) -> int:
	if raw_amount <= 0:
		return 0
	return raw_amount + get_bleed_bonus_damage()


func apply_poison_modifier(base_value: int) -> int:
	if base_value <= 0:
		return 0
	if get_status(GameEnums.Status.POISON) > 0:
		return int(floor(float(base_value) * POISON_MULTIPLIER))
	return base_value


func take_damage(raw_amount: int) -> int:
	if raw_amount <= 0 or not is_alive():
		return 0
	var total_damage: int = get_incoming_damage(raw_amount)
	var blocked: int = mini(block, total_damage)
	block -= blocked
	var remaining: int = total_damage - blocked
	var hp_before: int = hp
	hp = maxi(0, hp - remaining)
	return hp_before - hp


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
