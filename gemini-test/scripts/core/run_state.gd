class_name RunState
extends RefCounted

const DECK_SIZE_SMALL: int = 15
const DECK_SIZE_LARGE: int = 20
const ENERGY_DECK_BONUS: int = 3
const ENERGY_HP_PENALTY: int = 20
const MIN_PLAYER_MAX_HP: int = 10

var player_hp: int = 60
var player_max_hp: int = 60
var gold: int = 100
var collection: Array[CardData] = []
var active_card_uids: Array[int] = []
var deck_size_mode: int = DECK_SIZE_LARGE
var deck: Array[CardData] = []
var relics: Array[Dictionary] = []
var starting_relic_chosen: bool = false
var equipped_core_relic_id: String = ""
var visited_node_ids: Array[int] = []
var current_node_id: int = -1
var boss_unlock_threshold: int = 5
var boss_weakened_count: int = 0
var boss_defeated: bool = false

var _next_card_uid: int = 1
var _hp_curse_deducted: int = 0


func _allocate_uid() -> int:
	var assigned: int = _next_card_uid
	_next_card_uid += 1
	return assigned


func _ensure_collection_synced() -> void:
	if collection.is_empty() and not deck.is_empty():
		var imported: Array[CardData] = deck.duplicate()
		init_starter_collection(imported)


func _sync_deck_from_active() -> void:
	var active_list: Array[CardData] = []
	var valid_uids: Array[int] = []
	for uid: int in active_card_uids:
		var found: CardData = get_card_by_uid(uid)
		if found != null:
			active_list.append(found)
			valid_uids.append(uid)
	active_card_uids = valid_uids
	deck = active_list


func init_starter_collection(cards: Array[CardData]) -> void:
	collection = []
	active_card_uids = []
	deck = []
	_next_card_uid = 1
	var limit: int = get_effective_deck_limit()
	for c: CardData in cards:
		if c == null:
			continue
		var copy: CardData = c.duplicate_card()
		copy.uid = _allocate_uid()
		collection.append(copy)
		if active_card_uids.size() < limit:
			active_card_uids.append(copy.uid)
	_sync_deck_from_active()


func can_challenge_boss() -> bool:
	return visited_node_ids.size() >= boss_unlock_threshold


func heal(amount: int) -> void:
	if amount <= 0:
		return
	player_hp = mini(player_max_hp, player_hp + amount)


func add_card(card: CardData) -> void:
	if card == null:
		return
	_ensure_collection_synced()
	var copy: CardData = card.duplicate_card()
	copy.uid = _allocate_uid()
	collection.append(copy)
	if active_card_uids.size() < get_effective_deck_limit():
		active_card_uids.append(copy.uid)
	_sync_deck_from_active()


func remove_card_at(_idx: int) -> void:
	# v2.0/v3.0 取消删牌机制，保留空实现以兼容旧调用，所有获得卡牌永久留在收藏池中
	pass


func get_effective_deck_limit() -> int:
	var base_limit: int = DECK_SIZE_SMALL if deck_size_mode <= DECK_SIZE_SMALL else DECK_SIZE_LARGE
	if has_relic("energy_deck_curse"):
		base_limit += ENERGY_DECK_BONUS
	return base_limit


func get_effective_max_energy() -> int:
	return 4 if not get_equipped_energy_relic().is_empty() else 3


func get_effective_turn_draw() -> int:
	return 4 if has_relic("energy_draw_curse") else 5


func set_deck_size_mode(mode: int) -> void:
	_ensure_collection_synced()
	var normalized: int = DECK_SIZE_SMALL if mode <= DECK_SIZE_SMALL else DECK_SIZE_LARGE
	deck_size_mode = normalized
	var limit: int = get_effective_deck_limit()
	if active_card_uids.size() > limit:
		active_card_uids = active_card_uids.slice(0, limit)
	_sync_deck_from_active()


func get_min_active_deck_size() -> int:
	_ensure_collection_synced()
	return mini(DECK_SIZE_SMALL, collection.size())


func is_card_active(uid: int) -> bool:
	_ensure_collection_synced()
	return active_card_uids.has(uid)


func get_card_by_uid(uid: int) -> CardData:
	for c: CardData in collection:
		if c.uid == uid:
			return c
	return null


func get_owned_unique_card_ids() -> Array[String]:
	_ensure_collection_synced()
	var ids: Array[String] = []
	for c: CardData in collection:
		if c.is_unique and c.id != "" and not ids.has(c.id):
			ids.append(c.id)
	return ids


func toggle_card_in_deck(uid: int) -> bool:
	_ensure_collection_synced()
	var card: CardData = get_card_by_uid(uid)
	if card == null:
		return false
	var idx: int = active_card_uids.find(uid)
	if idx >= 0:
		# 允许在编辑期间移出至至少 1 张，以便在满上限状态下先移出再换入新卡
		if active_card_uids.size() <= 1:
			return false
		active_card_uids.remove_at(idx)
		_sync_deck_from_active()
		return true
	if active_card_uids.size() >= get_effective_deck_limit():
		return false
	active_card_uids.append(uid)
	_sync_deck_from_active()
	return true


func can_confirm_deck() -> bool:
	_ensure_collection_synced()
	var min_size: int = get_min_active_deck_size()
	var max_size: int = get_effective_deck_limit()
	return active_card_uids.size() >= min_size and active_card_uids.size() <= max_size


func get_active_deck() -> Array[CardData]:
	_ensure_collection_synced()
	_sync_deck_from_active()
	var result: Array[CardData] = []
	for c: CardData in deck:
		result.append(c)
	return result


func has_relic(id: String) -> bool:
	for relic: Dictionary in relics:
		if str(relic.get("id", "")) == id:
			return true
	return false


func get_owned_core_relics() -> Array[Dictionary]:
	var owned: Array[Dictionary] = []
	for relic: Dictionary in relics:
		if bool(relic.get("is_core", false)):
			owned.append(relic.duplicate(true))
	return owned


func equip_core_relic(relic_id: String) -> bool:
	if relic_id == "" or not has_relic(relic_id):
		return false
	var core_info: Dictionary = ContentDB.get_core_relic_by_id(relic_id)
	if core_info.is_empty():
		return false
	equipped_core_relic_id = relic_id
	return true


func has_active_core_relic(relic_id: String) -> bool:
	if relic_id == "":
		return false
	return equipped_core_relic_id == relic_id and has_relic(relic_id)


func get_equipped_energy_relic() -> Dictionary:
	for relic: Dictionary in relics:
		if bool(relic.get("is_energy_relic", false)):
			return relic.duplicate(true)
	return {}


func _remove_existing_energy_relic() -> void:
	for i: int in range(relics.size() - 1, -1, -1):
		var r: Dictionary = relics[i]
		if bool(r.get("is_energy_relic", false)):
			var old_id: String = str(r.get("id", ""))
			relics.remove_at(i)
			if old_id == "energy_hp_curse" and _hp_curse_deducted > 0:
				player_max_hp += _hp_curse_deducted
				_hp_curse_deducted = 0
			elif old_id == "energy_deck_curse":
				var new_limit: int = get_effective_deck_limit()
				if active_card_uids.size() > new_limit:
					active_card_uids = active_card_uids.slice(0, new_limit)
					_sync_deck_from_active()


func add_relic(relic: Dictionary) -> bool:
	if relic.is_empty():
		return false
	var relic_id: String = str(relic.get("id", ""))
	if relic_id == "" or has_relic(relic_id):
		return false

	var is_energy: bool = bool(relic.get("is_energy_relic", false))
	if is_energy:
		_remove_existing_energy_relic()

	relics.append(relic.duplicate(true))

	if is_energy:
		if relic_id == "energy_hp_curse":
			var new_max: int = maxi(MIN_PLAYER_MAX_HP, player_max_hp - ENERGY_HP_PENALTY)
			_hp_curse_deducted = player_max_hp - new_max
			player_max_hp = new_max
			player_hp = mini(player_hp, player_max_hp)
	elif bool(relic.get("is_core", false)) and equipped_core_relic_id == "":
		equipped_core_relic_id = relic_id

	return true


func choose_starting_relic(relic_id: String) -> bool:
	var relic: Dictionary = ContentDB.get_core_relic_by_id(relic_id)
	if relic.is_empty():
		return false
	add_relic(relic)
	equipped_core_relic_id = relic_id
	starting_relic_chosen = true
	return true


func get_owned_relic_ids() -> Array[String]:
	var ids: Array[String] = []
	for relic: Dictionary in relics:
		var relic_id: String = str(relic.get("id", ""))
		if relic_id != "":
			ids.append(relic_id)
	return ids


func get_unowned_core_relics() -> Array[Dictionary]:
	var unowned: Array[Dictionary] = []
	for relic: Dictionary in ContentDB.get_core_relics():
		var rid: String = str(relic.get("id", ""))
		if rid != "" and not has_relic(rid):
			unowned.append(relic.duplicate(true))
	return unowned


func get_shop_core_relic_offers(max_count: int = 2) -> Array[Dictionary]:
	var unowned: Array[Dictionary] = get_unowned_core_relics()
	if unowned.is_empty():
		return []
	unowned.shuffle()
	var take: int = mini(maxi(0, max_count), unowned.size())
	var offers: Array[Dictionary] = []
	for i: int in range(take):
		offers.append(unowned[i].duplicate(true))
	return offers
