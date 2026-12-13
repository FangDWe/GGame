class_name RunState
extends RefCounted

var player_hp: int = 60
var player_max_hp: int = 60
var gold: int = 100
var deck: Array[CardData] = []
var relics: Array[Dictionary] = []
var visited_node_ids: Array[int] = []
var current_node_id: int = -1
var boss_unlock_threshold: int = 5
var boss_weakened_count: int = 0
var boss_defeated: bool = false


func can_challenge_boss() -> bool:
	return visited_node_ids.size() >= boss_unlock_threshold


func heal(amount: int) -> void:
	if amount <= 0:
		return
	player_hp = mini(player_max_hp, player_hp + amount)


func add_card(card: CardData) -> void:
	if card == null:
		return
	deck.append(card.duplicate_card())


func remove_card_at(idx: int) -> void:
	if idx < 0 or idx >= deck.size():
		return
	deck.remove_at(idx)


func has_relic(id: String) -> bool:
	for relic: Dictionary in relics:
		if str(relic.get("id", "")) == id:
			return true
	return false


func add_relic(relic: Dictionary) -> bool:
	if relic.is_empty():
		return false
	var relic_id: String = str(relic.get("id", ""))
	if relic_id == "" or has_relic(relic_id):
		return false
	relics.append(relic.duplicate(true))
	return true


func get_owned_relic_ids() -> Array[String]:
	var ids: Array[String] = []
	for relic: Dictionary in relics:
		var relic_id: String = str(relic.get("id", ""))
		if relic_id != "":
			ids.append(relic_id)
	return ids
