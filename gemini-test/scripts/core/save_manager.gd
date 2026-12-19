class_name SaveManager
extends RefCounted

const SAVE_FILE_PATH: String = "user://ark_saves.json"
const SLOT_COUNT: int = 6
const SAVE_VERSION: int = 1


static func _get_pod_id(slot_idx: int) -> String:
	return "POD-%02d" % (slot_idx + 1)


static func _read_root_dict() -> Dictionary:
	if not FileAccess.file_exists(SAVE_FILE_PATH):
		return {"version": SAVE_VERSION, "slots": {}}
	var file: FileAccess = FileAccess.open(SAVE_FILE_PATH, FileAccess.READ)
	if file == null:
		return {"version": SAVE_VERSION, "slots": {}}
	var text: String = file.get_as_text()
	file.close()
	if text.strip_edges() == "":
		return {"version": SAVE_VERSION, "slots": {}}
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"version": SAVE_VERSION, "slots": {}}
	var root: Dictionary = parsed
	if not root.has("slots") or typeof(root["slots"]) != TYPE_DICTIONARY:
		root["slots"] = {}
	return root


static func _write_root_dict(root: Dictionary) -> bool:
	var file: FileAccess = FileAccess.open(SAVE_FILE_PATH, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(root, "\t"))
	file.close()
	return true


static func _format_timestamp(unix_ts: int) -> String:
	if unix_ts <= 0:
		return ""
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(unix_ts)
	return "%04d-%02d-%02d %02d:%02d" % [
		int(dt.get("year", 2026)),
		int(dt.get("month", 1)),
		int(dt.get("day", 1)),
		int(dt.get("hour", 0)),
		int(dt.get("minute", 0)),
	]


static func _lookup_relic_by_id(relic_id: String) -> Dictionary:
	if relic_id == "":
		return {}
	var core: Dictionary = ContentDB.get_core_relic_by_id(relic_id)
	if not core.is_empty():
		return core.duplicate(true)
	for r: Dictionary in ContentDB.get_all_relics():
		if str(r.get("id", "")) == relic_id:
			return r.duplicate(true)
	return {}


static func _sanitize_json_value(val: Variant) -> Variant:
	match typeof(val):
		TYPE_DICTIONARY:
			var out_d: Dictionary = {}
			for k: Variant in (val as Dictionary).keys():
				out_d[str(k)] = _sanitize_json_value((val as Dictionary)[k])
			return out_d
		TYPE_ARRAY:
			var out_a: Array = []
			for item: Variant in (val as Array):
				out_a.append(_sanitize_json_value(item))
			return out_a
		TYPE_VECTOR2:
			var v2: Vector2 = val
			return {"x": v2.x, "y": v2.y}
		TYPE_VECTOR2I:
			var v2i: Vector2i = val
			return {"x": v2i.x, "y": v2i.y}
		_:
			return val


static func serialize_mesh_map(mesh_map: MeshMap) -> Dictionary:
	if mesh_map == null:
		return {}
	var visited_arr: Array[int] = []
	for nid: int in mesh_map.visited_node_ids:
		visited_arr.append(nid)
	var history_arr: Array[int] = []
	for hid: int in mesh_map.path_history:
		history_arr.append(hid)
	var starts_arr: Array[int] = []
	for sid: int in mesh_map.start_node_ids:
		starts_arr.append(sid)
	return {
		"visited_node_ids": visited_arr,
		"path_history": history_arr,
		"current_node_id": mesh_map.current_node_id,
		"boss_unlock_threshold": mesh_map.boss_unlock_threshold,
		"start_node_ids": starts_arr,
	}


static func _make_empty_slot_summary(slot_idx: int) -> Dictionary:
	return {
		"slot_idx": slot_idx,
		"pod_id": _get_pod_id(slot_idx),
		"empty": true,
		"zone": "空白休眠舱",
		"status": "未写入记忆核心 — 可新建存档",
		"hp": 0,
		"max_hp": 0,
		"gold": 0,
		"deck_count": 0,
		"collection_count": 0,
		"visited_count": 0,
		"weakened_count": 0,
		"equipped_core_name": "",
		"timestamp": 0,
		"timestamp_text": "",
		"raw_data": {},
	}


static func _build_slot_summary(slot_idx: int, raw: Dictionary) -> Dictionary:
	if raw.is_empty():
		return _make_empty_slot_summary(slot_idx)
	var rs_dict: Dictionary = raw.get("run_state", {}) if typeof(raw.get("run_state", null)) == TYPE_DICTIONARY else {}
	var hp_val: int = int(rs_dict.get("player_hp", raw.get("hp", 60)))
	var max_hp_val: int = int(rs_dict.get("player_max_hp", raw.get("max_hp", 60)))
	var gold_val: int = int(rs_dict.get("gold", raw.get("gold", 0)))

	var active_uids: Array = rs_dict.get("active_card_uids", []) if typeof(rs_dict.get("active_card_uids", null)) == TYPE_ARRAY else []
	var col_arr: Array = rs_dict.get("collection", []) if typeof(rs_dict.get("collection", null)) == TYPE_ARRAY else []
	var deck_cnt: int = active_uids.size() if not active_uids.is_empty() else int(raw.get("deck_count", col_arr.size()))

	var visited_arr: Array = rs_dict.get("visited_node_ids", []) if typeof(rs_dict.get("visited_node_ids", null)) == TYPE_ARRAY else []
	var visited_cnt: int = visited_arr.size()
	var weakened_cnt: int = int(rs_dict.get("boss_weakened_count", raw.get("weakened_count", 0)))
	var threshold: int = int(rs_dict.get("boss_unlock_threshold", 5))
	var boss_defeated: bool = bool(rs_dict.get("boss_defeated", false))

	var core_id: String = str(rs_dict.get("equipped_core_relic_id", ""))
	var core_name: String = str(raw.get("equipped_core_name", ""))
	if core_id != "":
		var core_info: Dictionary = ContentDB.get_core_relic_by_id(core_id)
		if not core_info.is_empty():
			core_name = str(core_info.get("name", core_name))
	if core_name == "":
		core_name = "未装配核心"

	var status_str: String = str(raw.get("status", ""))
	if status_str == "":
		if boss_defeated:
			status_str = "层主已清除 · 协议稳定"
		elif visited_cnt >= threshold:
			status_str = "权限已解锁 · 可挑战层主 (削弱 %d)" % weakened_cnt
		else:
			status_str = "已探索 %d/%d 节点 · 削弱 %d 次" % [visited_cnt, threshold, weakened_cnt]

	var ts: int = int(raw.get("timestamp", 0))
	return {
		"slot_idx": slot_idx,
		"pod_id": _get_pod_id(slot_idx),
		"empty": false,
		"zone": str(raw.get("zone", "第 1 层 · 仿真生态温室")),
		"status": status_str,
		"hp": hp_val,
		"max_hp": max_hp_val,
		"gold": gold_val,
		"deck_count": deck_cnt,
		"collection_count": col_arr.size(),
		"visited_count": visited_cnt,
		"weakened_count": weakened_cnt,
		"equipped_core_name": core_name,
		"timestamp": ts,
		"timestamp_text": _format_timestamp(ts),
		"raw_data": raw.duplicate(true),
	}


static func load_all_slots() -> Array[Dictionary]:
	var root: Dictionary = _read_root_dict()
	var slots_dict: Dictionary = root.get("slots", {})
	var result: Array[Dictionary] = []
	for i: int in range(SLOT_COUNT):
		var key: String = str(i)
		if slots_dict.has(key) and typeof(slots_dict[key]) == TYPE_DICTIONARY:
			result.append(_build_slot_summary(i, slots_dict[key]))
		else:
			result.append(_make_empty_slot_summary(i))
	return result


static func save_run(
	slot_idx: int,
	run_state: RunState,
	map_data: Dictionary,
	zone_label: String = "第 1 层 · 仿真生态温室"
) -> bool:
	if slot_idx < 0 or slot_idx >= SLOT_COUNT or run_state == null:
		return false

	run_state.get_active_deck()

	var col_serialized: Array[Dictionary] = []
	for card: CardData in run_state.collection:
		if card == null:
			continue
		col_serialized.append({
			"uid": card.uid,
			"id": card.id,
			"upgraded": card.upgraded,
		})

	var active_uids: Array[int] = []
	for uid: int in run_state.active_card_uids:
		active_uids.append(uid)

	var relic_ids: Array[String] = []
	var relics_fallback: Array[Dictionary] = []
	for r: Dictionary in run_state.relics:
		var rid: String = str(r.get("id", ""))
		if rid != "":
			relic_ids.append(rid)
		relics_fallback.append(_sanitize_json_value(r))

	var visited_ids: Array[int] = []
	for nid: int in run_state.visited_node_ids:
		visited_ids.append(nid)

	var core_name: String = "未装配核心"
	if run_state.equipped_core_relic_id != "":
		var core_info: Dictionary = ContentDB.get_core_relic_by_id(run_state.equipped_core_relic_id)
		if not core_info.is_empty():
			core_name = str(core_info.get("name", core_name))

	var status_str: String = ""
	if run_state.boss_defeated:
		status_str = "层主已清除 · 协议稳定"
	elif visited_ids.size() >= run_state.boss_unlock_threshold:
		status_str = "权限已解锁 · 可挑战层主 (削弱 %d)" % run_state.boss_weakened_count
	else:
		status_str = "已探索 %d/%d 节点 · 削弱 %d 次" % [
			visited_ids.size(),
			run_state.boss_unlock_threshold,
			run_state.boss_weakened_count,
		]

	var safe_map_data: Dictionary = {}
	if not map_data.is_empty():
		safe_map_data = _sanitize_json_value(map_data)
	else:
		safe_map_data = {
			"visited_node_ids": visited_ids.duplicate(),
			"path_history": visited_ids.duplicate(),
			"current_node_id": run_state.current_node_id,
			"boss_unlock_threshold": run_state.boss_unlock_threshold,
		}

	var now_ts: int = int(Time.get_unix_time_from_system())
	var slot_payload: Dictionary = {
		"version": SAVE_VERSION,
		"slot_idx": slot_idx,
		"pod_id": _get_pod_id(slot_idx),
		"zone": zone_label,
		"status": status_str,
		"equipped_core_name": core_name,
		"timestamp": now_ts,
		"run_state": {
			"player_hp": run_state.player_hp,
			"player_max_hp": run_state.player_max_hp,
			"gold": run_state.gold,
			"deck_size_mode": run_state.deck_size_mode,
			"starting_relic_chosen": run_state.starting_relic_chosen,
			"equipped_core_relic_id": run_state.equipped_core_relic_id,
			"visited_node_ids": visited_ids,
			"current_node_id": run_state.current_node_id,
			"boss_unlock_threshold": run_state.boss_unlock_threshold,
			"boss_weakened_count": run_state.boss_weakened_count,
			"boss_defeated": run_state.boss_defeated,
			"next_card_uid": run_state._next_card_uid,
			"hp_curse_deducted": run_state._hp_curse_deducted,
			"collection": col_serialized,
			"active_card_uids": active_uids,
			"relic_ids": relic_ids,
			"relics_fallback": relics_fallback,
		},
		"map_data": safe_map_data,
	}

	var root: Dictionary = _read_root_dict()
	var slots_dict: Dictionary = root.get("slots", {})
	slots_dict[str(slot_idx)] = slot_payload
	root["version"] = SAVE_VERSION
	root["slots"] = slots_dict
	return _write_root_dict(root)


static func load_run_data(slot_idx: int) -> Dictionary:
	if slot_idx < 0 or slot_idx >= SLOT_COUNT:
		return {}
	var root: Dictionary = _read_root_dict()
	var slots_dict: Dictionary = root.get("slots", {})
	var key: String = str(slot_idx)
	if slots_dict.has(key) and typeof(slots_dict[key]) == TYPE_DICTIONARY:
		return (slots_dict[key] as Dictionary).duplicate(true)
	return {}


static func delete_slot(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= SLOT_COUNT:
		return
	var root: Dictionary = _read_root_dict()
	var slots_dict: Dictionary = root.get("slots", {})
	var key: String = str(slot_idx)
	if slots_dict.has(key):
		slots_dict.erase(key)
		root["slots"] = slots_dict
		_write_root_dict(root)


static func find_first_empty_slot() -> int:
	var slots: Array[Dictionary] = load_all_slots()
	for s: Dictionary in slots:
		if bool(s.get("empty", true)):
			return int(s.get("slot_idx", 0))
	return 0


static func get_latest_occupied_slot() -> int:
	var slots: Array[Dictionary] = load_all_slots()
	var best_idx: int = -1
	var best_ts: int = -1
	for s: Dictionary in slots:
		if bool(s.get("empty", true)):
			continue
		var ts: int = int(s.get("timestamp", 0))
		if best_idx == -1 or ts > best_ts:
			best_ts = ts
			best_idx = int(s.get("slot_idx", 0))
	return best_idx


static func restore_run_state(save_data: Dictionary) -> RunState:
	var rs: RunState = RunState.new()
	if save_data.is_empty():
		rs.init_starter_collection(ContentDB.create_starter_deck())
		return rs

	var rs_dict: Dictionary = save_data.get("run_state", save_data) if typeof(save_data.get("run_state", null)) == TYPE_DICTIONARY else save_data
	rs.player_max_hp = maxi(RunState.MIN_PLAYER_MAX_HP, int(rs_dict.get("player_max_hp", 60)))
	rs.player_hp = clampi(int(rs_dict.get("player_hp", rs.player_max_hp)), 0, rs.player_max_hp)
	rs.gold = maxi(0, int(rs_dict.get("gold", 100)))
	rs.deck_size_mode = int(rs_dict.get("deck_size_mode", RunState.DECK_SIZE_LARGE))
	rs.starting_relic_chosen = bool(rs_dict.get("starting_relic_chosen", false))
	rs.equipped_core_relic_id = str(rs_dict.get("equipped_core_relic_id", ""))
	rs.current_node_id = int(rs_dict.get("current_node_id", -1))
	rs.boss_unlock_threshold = maxi(1, int(rs_dict.get("boss_unlock_threshold", 5)))
	rs.boss_weakened_count = maxi(0, int(rs_dict.get("boss_weakened_count", 0)))
	rs.boss_defeated = bool(rs_dict.get("boss_defeated", false))
	rs._hp_curse_deducted = maxi(0, int(rs_dict.get("hp_curse_deducted", 0)))

	var visited_typed: Array[int] = []
	var raw_visited: Variant = rs_dict.get("visited_node_ids", [])
	if typeof(raw_visited) == TYPE_ARRAY:
		for item: Variant in (raw_visited as Array):
			visited_typed.append(int(item))
	rs.visited_node_ids = visited_typed

	# 恢复遗物（直接写入数组避免重复扣除 energy_hp_curse 最大生命）
	rs.relics = []
	var raw_relic_ids: Variant = rs_dict.get("relic_ids", [])
	var raw_relics_fb: Variant = rs_dict.get("relics_fallback", [])
	if typeof(raw_relic_ids) == TYPE_ARRAY and not (raw_relic_ids as Array).is_empty():
		var ids_arr: Array = raw_relic_ids
		for idx: int in range(ids_arr.size()):
			var rid: String = str(ids_arr[idx])
			var resolved: Dictionary = _lookup_relic_by_id(rid)
			if resolved.is_empty() and typeof(raw_relics_fb) == TYPE_ARRAY and idx < (raw_relics_fb as Array).size():
				var fb: Variant = (raw_relics_fb as Array)[idx]
				if typeof(fb) == TYPE_DICTIONARY:
					resolved = (fb as Dictionary).duplicate(true)
			if not resolved.is_empty():
				rs.relics.append(resolved)
	elif typeof(raw_relics_fb) == TYPE_ARRAY:
		for fb_item: Variant in (raw_relics_fb as Array):
			if typeof(fb_item) == TYPE_DICTIONARY:
				rs.relics.append((fb_item as Dictionary).duplicate(true))

	# 恢复收藏池与激活牌库
	rs.collection = []
	var max_uid: int = 0
	var raw_col: Variant = rs_dict.get("collection", [])
	if typeof(raw_col) == TYPE_ARRAY:
		for entry_var: Variant in (raw_col as Array):
			if typeof(entry_var) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = entry_var
			var cid: String = str(entry.get("id", ""))
			if cid == "":
				continue
			var card: CardData = ContentDB.get_card_by_id(cid)
			if card == null:
				continue
			if bool(entry.get("upgraded", false)):
				card.upgrade()
			var cuid: int = int(entry.get("uid", max_uid + 1))
			card.uid = cuid
			max_uid = maxi(max_uid, cuid)
			rs.collection.append(card)

	var saved_next_uid: int = int(rs_dict.get("next_card_uid", max_uid + 1))
	rs._next_card_uid = maxi(max_uid + 1, saved_next_uid)

	var active_typed: Array[int] = []
	var raw_active: Variant = rs_dict.get("active_card_uids", [])
	if typeof(raw_active) == TYPE_ARRAY:
		for uid_var: Variant in (raw_active as Array):
			active_typed.append(int(uid_var))
	rs.active_card_uids = active_typed
	rs._sync_deck_from_active()

	if rs.collection.is_empty():
		rs.init_starter_collection(ContentDB.create_starter_deck())

	return rs


static func restore_mesh_map(save_data: Dictionary, mesh_map: MeshMap) -> void:
	if mesh_map == null or save_data.is_empty():
		return
	var map_dict: Dictionary = save_data.get("map_data", {}) if typeof(save_data.get("map_data", null)) == TYPE_DICTIONARY else {}
	var rs_dict: Dictionary = save_data.get("run_state", {}) if typeof(save_data.get("run_state", null)) == TYPE_DICTIONARY else {}

	mesh_map.reset()
	mesh_map.boss_unlock_threshold = maxi(1, int(map_dict.get("boss_unlock_threshold", rs_dict.get("boss_unlock_threshold", 5))))
	mesh_map.current_node_id = int(map_dict.get("current_node_id", rs_dict.get("current_node_id", -1)))

	var visited_typed: Array[int] = []
	var raw_visited: Variant = map_dict.get("visited_node_ids", rs_dict.get("visited_node_ids", []))
	if typeof(raw_visited) == TYPE_ARRAY:
		for v: Variant in (raw_visited as Array):
			visited_typed.append(int(v))
	mesh_map.visited_node_ids = visited_typed

	var history_typed: Array[int] = []
	var raw_history: Variant = map_dict.get("path_history", visited_typed)
	if typeof(raw_history) == TYPE_ARRAY:
		for h: Variant in (raw_history as Array):
			history_typed.append(int(h))
	mesh_map.path_history = history_typed
