class_name MeshMap
extends RefCounted

## 第 1 层「仿真生态温室」12 节点气密隔离舱网（多向连通环网拓扑，非分层树）
## 规则：
## - 3 个可选接入起点（start_node_ids = [0, 4, 8]）
## - 一笔画不可回头：离开舱室后气密门永久焊死（visited_node_ids）
## - 层主芙洛拉不在网状节点上：走满 boss_unlock_threshold（默认 5）个节点后权限解锁随时直挑

var nodes: Dictionary = {}
var start_node_ids: Array[int] = [0, 4, 8]
var visited_node_ids: Array[int] = []
var path_history: Array[int] = []
var current_node_id: int = -1
var boss_unlock_threshold: int = 5


func _init(threshold: int = 5) -> void:
	boss_unlock_threshold = threshold
	build_default_map()


func build_default_map() -> void:
	nodes.clear()
	visited_node_ids.clear()
	path_history.clear()
	current_node_id = -1
	start_node_ids = [0, 4, 8]

	# 12 个气密舱室，按 4x3 有机偏移网状排布（归一化坐标 0..1，供 45° 伪 3D 平面投影）
	# 节点类型全覆盖：COMBAT(5), ELITE_WEAKEN(2), REST(2), SHOP(2), TREASURE(1)
	_add_node(0, GameEnums.NodeType.COMBAT, Vector2(0.12, 0.20), "温室入口·北", 0, 0)
	_add_node(1, GameEnums.NodeType.SHOP, Vector2(0.37, 0.12), "维护终端·甲", 1, 0)
	_add_node(2, GameEnums.NodeType.ELITE_WEAKEN, Vector2(0.64, 0.22), "安全护栏节点", 2, 0)
	_add_node(3, GameEnums.NodeType.TREASURE, Vector2(0.86, 0.16), "育儿补给箱", 2, 0)

	_add_node(4, GameEnums.NodeType.COMBAT, Vector2(0.10, 0.52), "培育连廊·中", 2, 0)
	_add_node(5, GameEnums.NodeType.COMBAT, Vector2(0.37, 0.49), "残骸花圃", 1, 0)
	_add_node(6, GameEnums.NodeType.REST, Vector2(0.63, 0.50), "生态休整舱", 2, 0)
	_add_node(7, GameEnums.NodeType.COMBAT, Vector2(0.90, 0.52), "灌溉主干道", 3, 0)

	_add_node(8, GameEnums.NodeType.COMBAT, Vector2(0.14, 0.82), "育儿外径·南", 0, 0)
	_add_node(9, GameEnums.NodeType.REST, Vector2(0.39, 0.88), "备用休整舱", 1, 0)
	_add_node(10, GameEnums.NodeType.SHOP, Vector2(0.65, 0.80), "维护终端·乙", 2, 0)
	_add_node(11, GameEnums.NodeType.ELITE_WEAKEN, Vector2(0.86, 0.85), "仿真天幕核心", 2, 1)

	# 多向连通网状边：所有 12 个节点度数均 >= 4，数学保证在走满 5 节点前绝不会死胡同卡死
	var edge_pairs: Array[Vector2i] = [
		# 横向连线
		Vector2i(0, 1), Vector2i(1, 2), Vector2i(2, 3),
		Vector2i(4, 5), Vector2i(5, 6), Vector2i(6, 7),
		Vector2i(8, 9), Vector2i(9, 10), Vector2i(10, 11),
		# 纵向连线
		Vector2i(0, 4), Vector2i(4, 8),
		Vector2i(1, 5), Vector2i(5, 9),
		Vector2i(2, 6), Vector2i(6, 10),
		Vector2i(3, 7), Vector2i(7, 11),
		# 斜向与外环网状边（确保每个节点度数 >= 4，任意起点均存在长度 >= 10 的一笔画路径）
		Vector2i(0, 5),
		Vector2i(0, 2),
		Vector2i(4, 1),
		Vector2i(1, 6),
		Vector2i(3, 6),
		Vector2i(3, 11),
		Vector2i(8, 5),
		Vector2i(8, 10),
		Vector2i(9, 6),
		Vector2i(7, 10),
		Vector2i(6, 11),
	]

	for edge: Vector2i in edge_pairs:
		_connect_nodes(edge.x, edge.y)


func _add_node(
	node_id: int,
	node_type: int,
	norm_pos: Vector2,
	subtitle: String,
	tier: int,
	elite_variant: int = 0
) -> void:
	var neighbors: Array[int] = []
	nodes[node_id] = {
		"id": node_id,
		"node_type": node_type,
		"pos": norm_pos,
		"neighbors": neighbors,
		"subtitle": subtitle,
		"tier": tier,
		"elite_variant": elite_variant,
	}


func _connect_nodes(a: int, b: int) -> void:
	if not nodes.has(a) or not nodes.has(b) or a == b:
		return
	var na: Array[int] = nodes[a]["neighbors"]
	var nb: Array[int] = nodes[b]["neighbors"]
	if not na.has(b):
		na.append(b)
	if not nb.has(a):
		nb.append(a)


func reset() -> void:
	visited_node_ids.clear()
	path_history.clear()
	current_node_id = -1


func to_dict() -> Dictionary:
	return {
		"current_node_id": current_node_id,
		"boss_unlock_threshold": boss_unlock_threshold,
		"visited_node_ids": visited_node_ids.duplicate(),
		"path_history": path_history.duplicate(),
	}


func from_dict(data: Dictionary) -> void:
	build_default_map()
	if data.is_empty():
		return
	boss_unlock_threshold = int(data.get("boss_unlock_threshold", 5))
	current_node_id = int(data.get("current_node_id", -1))
	visited_node_ids.clear()
	var raw_visited: Variant = data.get("visited_node_ids", [])
	if raw_visited is Array:
		for item: Variant in raw_visited:
			visited_node_ids.append(int(item))
	path_history.clear()
	var raw_history: Variant = data.get("path_history", [])
	if raw_history is Array:
		for item: Variant in raw_history:
			path_history.append(int(item))
	if path_history.is_empty() and not visited_node_ids.is_empty():
		path_history = visited_node_ids.duplicate()


func get_node_data(node_id: int) -> Dictionary:
	if nodes.has(node_id):
		return nodes[node_id]
	return {}


func get_all_node_ids() -> Array[int]:
	var ids: Array[int] = []
	for key: Variant in nodes.keys():
		ids.append(int(key))
	ids.sort()
	return ids


func is_start_node(node_id: int) -> bool:
	return start_node_ids.has(node_id)


func is_visited(node_id: int) -> bool:
	return visited_node_ids.has(node_id)


func get_available_node_ids() -> Array[int]:
	var available: Array[int] = []
	if current_node_id == -1:
		for sid: int in start_node_ids:
			if not visited_node_ids.has(sid):
				available.append(sid)
		return available

	if not nodes.has(current_node_id):
		return available

	var neighbors: Array[int] = nodes[current_node_id]["neighbors"]
	for nid: int in neighbors:
		if not visited_node_ids.has(nid):
			available.append(nid)
	return available


func can_move_to(node_id: int) -> bool:
	if not nodes.has(node_id):
		return false
	if visited_node_ids.has(node_id):
		return false
	if current_node_id == -1:
		return start_node_ids.has(node_id)
	var neighbors: Array[int] = nodes[current_node_id]["neighbors"]
	return neighbors.has(node_id)


func move_to(node_id: int) -> bool:
	if not can_move_to(node_id):
		return false
	current_node_id = node_id
	visited_node_ids.append(node_id)
	path_history.append(node_id)
	return true


func can_challenge_boss() -> bool:
	return visited_node_ids.size() >= boss_unlock_threshold


func get_remaining_nodes_for_boss() -> int:
	return maxi(0, boss_unlock_threshold - visited_node_ids.size())


func is_path_exhausted() -> bool:
	return current_node_id != -1 and get_available_node_ids().is_empty()


func get_edges() -> Array[Vector2i]:
	var edges: Array[Vector2i] = []
	for key: Variant in nodes.keys():
		var a: int = int(key)
		var neighbors: Array[int] = nodes[a]["neighbors"]
		for b: int in neighbors:
			if a < b:
				edges.append(Vector2i(a, b))
	return edges


func get_node_count_by_type(node_type: int) -> int:
	var count: int = 0
	for key: Variant in nodes.keys():
		if int(nodes[key]["node_type"]) == node_type:
			count += 1
	return count


func get_node_encounter_tier(node_id: int) -> int:
	if not nodes.has(node_id):
		return 0
	return int(nodes[node_id].get("tier", 0))


func get_elite_variant(node_id: int) -> int:
	if not nodes.has(node_id):
		return 0
	return int(nodes[node_id].get("elite_variant", 0))


func will_node_trigger_corruption(node_id: int) -> bool:
	if not nodes.has(node_id) or is_visited(node_id):
		return false
	var data: Dictionary = nodes[node_id]
	if int(data.get("node_type", -1)) != GameEnums.NodeType.COMBAT:
		return false
	return ContentDB.is_normal_encounter_corrupted(get_node_encounter_tier(node_id), visited_node_ids.size())


func has_valid_path_of_length(start_id: int, min_length: int) -> bool:
	if not nodes.has(start_id):
		return false
	var visited_set: Dictionary = {start_id: true}
	return _dfs_path_length(start_id, visited_set, 1, min_length)


func _dfs_path_length(curr_id: int, visited_set: Dictionary, depth: int, target: int) -> bool:
	if depth >= target:
		return true
	var neighbors: Array[int] = nodes[curr_id]["neighbors"]
	for nxt: int in neighbors:
		if not visited_set.has(nxt):
			visited_set[nxt] = true
			if _dfs_path_length(nxt, visited_set, depth + 1, target):
				return true
			visited_set.erase(nxt)
	return false
