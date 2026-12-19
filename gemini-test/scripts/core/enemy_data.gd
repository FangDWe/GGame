class_name EnemyData
extends RefCounted

var id: String = ""
var enemy_name: String = ""
var max_hp: int = 20
var is_boss: bool = false
var is_elite_weaken: bool = false
var is_zombie: bool = false
var sprite_key: String = ""
var anim_prefix: String = ""
var intents: Array[Dictionary] = []


func duplicate_enemy() -> EnemyData:
	var copy: EnemyData = EnemyData.new()
	copy.id = id
	copy.enemy_name = enemy_name
	copy.max_hp = max_hp
	copy.is_boss = is_boss
	copy.is_elite_weaken = is_elite_weaken
	copy.is_zombie = is_zombie
	copy.sprite_key = sprite_key
	copy.anim_prefix = anim_prefix
	copy.intents = []
	for intent: Dictionary in intents:
		copy.intents.append(intent.duplicate(true))
	return copy
