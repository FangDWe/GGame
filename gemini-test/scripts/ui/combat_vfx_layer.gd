class_name CombatVfxLayer
extends Control

signal step_applied(evt: Dictionary)
signal queue_finished()

## 播放倍率（支持 1.0x / 2.0x 或任意正倍率）
var speed_scale: float = 1.0:
	set(value):
		speed_scale = maxf(0.1, value)

var _anchors: Dictionary = {}
var _queue: Array[Dictionary] = []
var _is_playing: bool = false
var _current_evt: Dictionary = {}
var _current_step_applied: bool = false

var _step_tween: Tween = null
var _aux_tweens: Array[Tween] = []
var _transient_nodes: Array[Node] = []
var _modified_controls: Dictionary = {}

var _combo_float_seq: int = 0
var _banner_slot_seq: int = 0


func _init() -> void:
	name = "CombatVfxLayer"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	if _is_playing and _step_tween == null and not _queue.is_empty():
		_play_next()


func _exit_tree() -> void:
	_cleanup_active_visuals()


## 绑定锚点回调字典：
## - "get_player_center": () -> Vector2
## - "get_enemy_center": (enemy_idx: int) -> Vector2
## - "get_hand_center": () -> Vector2
## - "get_player_control": () -> Control
## - "get_enemy_control": (enemy_idx: int) -> Control
func bind_anchors(callbacks: Dictionary) -> void:
	_anchors = callbacks.duplicate()


func enqueue_event(evt: Dictionary) -> void:
	if evt.is_empty():
		return
	_queue.append(evt.duplicate(true))
	if not _is_playing:
		_is_playing = true
		if is_inside_tree():
			_play_next()


func enqueue_events(evts: Array) -> void:
	var added: bool = false
	for item: Variant in evts:
		if item is Dictionary:
			var evt: Dictionary = item as Dictionary
			if not evt.is_empty():
				_queue.append(evt.duplicate(true))
				added = true
	if added and not _is_playing:
		_is_playing = true
		if is_inside_tree():
			_play_next()


func is_playing() -> bool:
	return _is_playing or not _queue.is_empty()


func clear_queue() -> void:
	_queue.clear()
	_current_evt = {}
	_current_step_applied = false
	_is_playing = false
	_combo_float_seq = 0
	_banner_slot_seq = 0
	_cleanup_active_visuals()


func skip_all() -> void:
	var pending_to_apply: Array[Dictionary] = []
	if not _current_evt.is_empty() and not _current_step_applied:
		pending_to_apply.append(_current_evt)
	for evt: Dictionary in _queue:
		pending_to_apply.append(evt)

	_queue.clear()
	_current_evt = {}
	_current_step_applied = false
	_is_playing = false
	_combo_float_seq = 0
	_banner_slot_seq = 0
	_cleanup_active_visuals()

	for evt: Dictionary in pending_to_apply:
		step_applied.emit(evt)
	queue_finished.emit()


# ==============================================================================
# 队列调度核心
# ==============================================================================

func _play_next() -> void:
	if not is_inside_tree():
		return
	if _queue.is_empty():
		_current_evt = {}
		_current_step_applied = false
		_is_playing = false
		_combo_float_seq = 0
		queue_finished.emit()
		return

	_is_playing = true
	_current_evt = _queue.pop_front()
	_current_step_applied = false

	var evt_type: String = _dict_str(_current_evt, ["type", "event_type"], "")
	match evt_type:
		"card_played":
			_play_card_played(_current_evt)
		"damage":
			_play_damage(_current_evt)
		"block":
			_play_block(_current_evt)
		"gauge":
			_play_gauge(_current_evt)
		"status":
			_play_status(_current_evt)
		"freeze_transfer":
			_play_freeze_transfer(_current_evt)
		"water_splash":
			_play_water_splash(_current_evt)
		"engine_trigger":
			_play_engine_trigger(_current_evt)
		"enemy_action_start":
			_play_enemy_action_start(_current_evt)
		"burn_tick":
			_play_burn_tick(_current_evt)
		"corruption_spawn":
			_play_corruption_spawn(_current_evt)
		"enemy_summon":
			_play_enemy_summon(_current_evt)
		"buff_self":
			_play_buff_self(_current_evt)
		"ultimate_cast":
			_play_ultimate_cast(_current_evt)
		_:
			_play_generic(_current_evt)


func _emit_current_step_applied(evt: Dictionary) -> void:
	if not _current_step_applied:
		_current_step_applied = true
		step_applied.emit(evt)


func _schedule_step_finish(step_sec: float, apply_delay_sec: float = 0.0, on_apply: Callable = Callable()) -> void:
	if _step_tween != null and _step_tween.is_valid():
		_step_tween.kill()
	_step_tween = create_tween()
	var evt_ref: Dictionary = _current_evt
	var total_dur: float = _dur(step_sec)
	var apply_dur: float = clampf(_dur(apply_delay_sec), 0.0, total_dur)

	if apply_dur > 0.001:
		_step_tween.tween_interval(apply_dur)
		_step_tween.tween_callback(func() -> void:
			if on_apply.is_valid():
				on_apply.call()
			_emit_current_step_applied(evt_ref)
		)
		var rem: float = maxf(0.01, total_dur - apply_dur)
		_step_tween.tween_interval(rem)
	else:
		if on_apply.is_valid():
			on_apply.call()
		_emit_current_step_applied(evt_ref)
		_step_tween.tween_interval(maxf(0.02, total_dur))

	_step_tween.tween_callback(_on_step_completed)


func _on_step_completed() -> void:
	_step_tween = null
	_play_next()


func _dur(base_sec: float) -> float:
	return maxf(0.025, base_sec / maxf(0.1, speed_scale))


func _cleanup_active_visuals() -> void:
	if _step_tween != null and _step_tween.is_valid():
		_step_tween.kill()
	_step_tween = null

	for tw: Tween in _aux_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_aux_tweens.clear()

	for node: Node in _transient_nodes:
		if is_instance_valid(node):
			node.queue_free()
	_transient_nodes.clear()

	_restore_all_controls()


func _track_aux_tween(tw: Tween) -> void:
	_aux_tweens.append(tw)
	tw.finished.connect(func() -> void:
		_aux_tweens.erase(tw)
	)


func _register_node(node: Node) -> void:
	add_child(node)
	_transient_nodes.append(node)


func _free_transient_by_id(node_id: int) -> void:
	if not is_instance_id_valid(node_id):
		return
	var obj: Object = instance_from_id(node_id)
	if obj is Node:
		var node: Node = obj as Node
		_transient_nodes.erase(node)
		node.queue_free()


# ==============================================================================
# 12 类结构化战斗事件中间动画
# ==============================================================================

func _play_card_played(evt: Dictionary) -> void:
	_combo_float_seq = 0
	var card_name: String = _dict_str(evt, ["card_name", "name", "text"], "出牌")
	var element: int = _parse_element(evt.get("element", GameEnums.Element.NONE))
	var target_idx: int = _dict_int(evt, ["target_idx", "enemy_idx", "target"], -1)
	var to_player: bool = _dict_bool(evt, ["to_player", "target_is_player"], target_idx < 0)

	var col: Color = GameEnums.element_color(element)
	var start_pos: Vector2 = _get_hand_center()
	var end_pos: Vector2 = _get_player_center() if to_player else _get_enemy_center(target_idx)

	# 1. 牌名快闪标签
	var badge_text: String = "【%s】" % card_name
	var mid_pos: Vector2 = start_pos.lerp(end_pos, 0.32) + Vector2(0.0, -28.0)
	_spawn_floating_pill(badge_text, mid_pos, col, Color(0.98, 0.99, 1.0), 17, 0.42, Vector2(0.0, -24.0))

	# 2. 属性色飞卡光球（抛物线飞向目标）
	var flight_dur: float = 0.20
	_spawn_projectile_orb(start_pos, end_pos, col, 16.0, flight_dur, -58.0)

	# 3. 到达时小光环 + 生效回调
	_schedule_step_finish(0.24, flight_dur, func() -> void:
		_spawn_ring(end_pos, col, 14.0, 52.0, 4.0, 0.24, 6)
	)


func _play_damage(evt: Dictionary) -> void:
	var amount: int = _dict_int(evt, ["amount", "damage", "final_damage", "hp_damage", "value"], 0)
	var blocked: int = _dict_int(evt, ["blocked", "block_absorbed", "shield_absorbed"], 0)
	var full_blocked: bool = _dict_bool(evt, ["full_blocked"], amount <= 0 and blocked > 0)
	var target_idx: int = _dict_int(evt, ["target_idx", "enemy_idx"], 0)
	var to_player: bool = _dict_bool(evt, ["target_is_player", "to_player", "is_player"], target_idx < 0)
	var element: int = _parse_element(evt.get("element", GameEnums.Element.NONE))
	var hit_index: int = _dict_int(evt, ["hit_index", "combo_index"], -1)
	var hit_count: int = _dict_int(evt, ["hit_count", "total_hits"], 1)
	var is_big_hit: bool = _dict_bool(evt, ["is_big_hit"], amount >= 15)
	var custom_label: String = _dict_str(evt, ["label", "text"], "")

	var is_combo: bool = hit_count > 1 or hit_index >= 0
	var pos: Vector2 = _get_player_center() if to_player else _get_enemy_center(target_idx)
	var ctrl: Control = _get_player_control() if to_player else _get_enemy_control(target_idx)

	# 连击错位偏移
	var jitter_offset: Vector2 = Vector2.ZERO
	if is_combo:
		var idx_seq: int = hit_index if hit_index >= 0 else _combo_float_seq
		_combo_float_seq += 1
		var side: float = -1.0 if (idx_seq % 2 == 0) else 1.0
		jitter_offset = Vector2(side * (24.0 + float((idx_seq % 3) * 14)), -14.0 - float((idx_seq % 4) * 12))
	else:
		_combo_float_seq = 0
		jitter_offset = Vector2(0.0, -18.0)

	var elem_col: Color = GameEnums.element_color(element)

	if full_blocked:
		var blk_text: String = custom_label if not custom_label.is_empty() else (
			"🛡 格挡 (%d)" % blocked if blocked > 0 else "🛡 格挡"
		)
		_spawn_ring(pos, Color(0.38, 0.82, 1.0), 18.0, 62.0, 4.5, 0.28, 0)
		_flash_target_area(ctrl, pos, Color(0.45, 0.85, 1.0, 0.45), 0.18)
		_shake_control(ctrl, 5.0, 0.14)
		_spawn_floating_text(blk_text, pos + jitter_offset, Color(0.48, 0.90, 1.0), 22, 0.56, Vector2(0.0, -44.0), 1.2)
		_schedule_step_finish(0.18 if is_combo else 0.22)
		return

	# 受击闪光 + 抖动
	var flash_col: Color = Color(1.0, 0.86, 0.35, 0.62) if is_big_hit else Color(1.0, 0.25, 0.25, 0.55)
	if element != GameEnums.Element.NONE and not is_big_hit:
		flash_col = flash_col.lerp(Color(elem_col.r, elem_col.g, elem_col.b, 0.55), 0.35)

	_flash_target_area(ctrl, pos, flash_col, 0.22 if is_big_hit else 0.16)
	_shake_control(ctrl, 14.0 if is_big_hit else (6.5 if is_combo else 9.0), 0.24 if is_big_hit else 0.16)

	if is_big_hit:
		# 木系核爆 / 大数字金色震动飘字 + 双重冲击环
		var big_text: String = custom_label if not custom_label.is_empty() else ("💥 -%d!" % amount)
		_spawn_ring(pos, Color(1.0, 0.84, 0.22), 20.0, 108.0, 6.0, 0.38, 10)
		_spawn_ring(pos, elem_col, 10.0, 74.0, 4.0, 0.30, 6)
		_spawn_floating_text(big_text, pos + Vector2(0.0, -24.0), Color(1.0, 0.88, 0.26), 36, 0.78, Vector2(0.0, -68.0), 1.55)
		if blocked > 0:
			_spawn_floating_text("🛡 格挡 %d" % blocked, pos + Vector2(46.0, 10.0), Color(0.50, 0.88, 1.0), 15, 0.48, Vector2(0.0, -26.0), 1.1)
		_schedule_step_finish(0.32)
	else:
		var dmg_text: String = custom_label if not custom_label.is_empty() else ("-%d" % amount)
		var dmg_col: Color = Color(1.0, 0.78, 0.38) if is_combo else Color(1.0, 0.36, 0.36)
		var font_sz: int = 24 if is_combo else 27
		_spawn_ring(pos + jitter_offset * 0.3, Color(1.0, 0.92, 0.86), 10.0, 44.0, 3.0, 0.20, 4)
		_spawn_floating_text(dmg_text, pos + jitter_offset, dmg_col, font_sz, 0.54, Vector2(jitter_offset.x * 0.25, -48.0), 1.32)
		if blocked > 0:
			_spawn_floating_text("🛡 格挡 %d" % blocked, pos + Vector2(36.0, 12.0), Color(0.50, 0.88, 1.0), 15, 0.46, Vector2(0.0, -24.0), 1.1)
		_schedule_step_finish(0.18 if is_combo else 0.22)


func _play_block(evt: Dictionary) -> void:
	var amount: int = _dict_int(evt, ["amount", "block", "value"], 0)
	var target_idx: int = _dict_int(evt, ["target_idx", "enemy_idx"], -1)
	var to_player: bool = _dict_bool(evt, ["target_is_player", "to_player", "is_player"], target_idx < 0)
	var custom_label: String = _dict_str(evt, ["label", "text"], "")

	var pos: Vector2 = _get_player_center() if to_player else _get_enemy_center(target_idx)
	var ctrl: Control = _get_player_control() if to_player else _get_enemy_control(target_idx)

	var shield_col := Color(0.32, 0.80, 1.0)
	_spawn_ring(pos, shield_col, 22.0, 82.0, 5.0, 0.34, 0)
	_spawn_ring(pos, Color(0.75, 0.95, 1.0), 12.0, 56.0, 3.0, 0.24, 0)
	_flash_target_area(ctrl, pos, Color(0.32, 0.80, 1.0, 0.35), 0.20)

	var txt: String = custom_label if not custom_label.is_empty() else ("🛡 +%d" % amount)
	_spawn_floating_text(txt, pos + Vector2(0.0, -24.0), Color(0.52, 0.92, 1.0), 24, 0.60, Vector2(0.0, -48.0), 1.28)
	_schedule_step_finish(0.20)


func _play_gauge(evt: Dictionary) -> void:
	var element: int = _parse_element(evt.get("element", GameEnums.Element.WATER))
	var target_idx: int = _dict_int(evt, ["target_idx", "enemy_idx"], 0)
	var delta: int = _dict_int(evt, ["delta", "added", "amount"], 1)
	var current: int = _dict_int(evt, ["current", "value", "gauge"], 0)
	var threshold: int = maxi(1, _dict_int(evt, ["threshold", "max", "limit"], 4))
	var triggered: bool = _dict_bool(evt, ["triggered", "is_triggered", "burst"], false)
	var custom_text: String = _dict_str(evt, ["trigger_text", "text"], "")

	var pos: Vector2 = _get_enemy_center(target_idx)
	var ctrl: Control = _get_enemy_control(target_idx)
	var is_fire: bool = (element == GameEnums.Element.FIRE)
	var col: Color = GameEnums.element_color(GameEnums.Element.FIRE if is_fire else GameEnums.Element.WATER)

	if triggered:
		# 满层爆裂环 + 大号醒目提示
		var burst_text: String = custom_text
		if burst_text.is_empty():
			burst_text = "🔥 满层引燃 ×2！" if is_fire else "❄ 满层冻结！"
		var ring_col: Color = Color(1.0, 0.48, 0.16) if is_fire else Color(0.38, 0.88, 1.0)
		_spawn_ring(pos, ring_col, 16.0, 118.0, 6.5, 0.44, 12)
		_spawn_ring(pos, Color(1.0, 0.96, 0.82), 10.0, 74.0, 4.0, 0.30, 8)
		_flash_target_area(ctrl, pos, Color(ring_col.r, ring_col.g, ring_col.b, 0.58), 0.28)
		_shake_control(ctrl, 11.0, 0.24)
		_spawn_floating_pill(burst_text, pos + Vector2(0.0, -52.0), ring_col, Color(1.0, 0.98, 0.90), 22, 0.88, Vector2(0.0, -42.0))
		_schedule_step_finish(0.38)
	else:
		var charge_text: String = custom_text
		if charge_text.is_empty():
			if is_fire:
				charge_text = "🔥 +%d 火计数 (%d/%d)" % [delta, current, threshold]
			else:
				charge_text = "💧 +%d 水计数 (%d/%d)" % [delta, current, threshold]
		_spawn_ring(pos + Vector2(0.0, -10.0), col, 12.0, 48.0, 3.0, 0.26, 4)
		_spawn_floating_pill(charge_text, pos + Vector2(0.0, -56.0), col, Color(0.96, 0.98, 1.0), 15, 0.62, Vector2(0.0, -32.0))
		_schedule_step_finish(0.22)


func _play_status(evt: Dictionary) -> void:
	var status: int = _parse_status(evt.get("status", GameEnums.Status.POISON))
	var stacks: int = _dict_int(evt, ["stacks", "amount", "delta", "value"], 1)
	var target_idx: int = _dict_int(evt, ["target_idx", "enemy_idx"], 0)
	var to_player: bool = _dict_bool(evt, ["target_is_player", "to_player", "is_player"], target_idx < 0)
	var action: String = _dict_str(evt, ["action", "mode"], "apply")
	var custom_text: String = _dict_str(evt, ["text", "label"], "")

	var pos: Vector2 = _get_player_center() if to_player else _get_enemy_center(target_idx)
	var ctrl: Control = _get_player_control() if to_player else _get_enemy_control(target_idx)

	var col: Color = _status_color(status)
	var txt: String = custom_text
	var is_freeze_skip: bool = (status == GameEnums.Status.FREEZE and (action == "skip" or txt.contains("跳过")))
	var is_vulnerable: bool = (status == GameEnums.Status.VULNERABLE)
	if txt.is_empty():
		match status:
			GameEnums.Status.POISON:
				txt = "☠ 中毒 +%d" % stacks
			GameEnums.Status.BLEED:
				txt = "🩸 流血 +%d" % stacks
			GameEnums.Status.BURN:
				txt = "🔥 燃烧 +%d" % stacks
			GameEnums.Status.FREEZE:
				txt = "❄ 冻结跳过!" if is_freeze_skip else ("❄ 冻结 +%d" % stacks if stacks > 1 else "❄ 冻结!")
			GameEnums.Status.SILENCE:
				txt = "🔇 沉默" if stacks <= 1 else "🔇 沉默 +%d" % stacks
			GameEnums.Status.HALLUCINATION:
				txt = "🌀 幻觉" if stacks <= 1 else "🌀 幻觉 +%d" % stacks
			GameEnums.Status.VULNERABLE:
				txt = "🎯 易伤 +%d（受伤+25%%）" % stacks
			_:
				txt = "%s +%d" % [GameEnums.status_name(status), stacks]

	var ring_radius: float = 60.0 if (is_freeze_skip or is_vulnerable) else 48.0
	var ring_rays: int = 6 if (is_freeze_skip or is_vulnerable) else 0
	_spawn_ring(pos, col, 14.0, ring_radius, 4.0, 0.28, ring_rays)
	_flash_target_area(ctrl, pos, Color(col.r, col.g, col.b, 0.42 if is_vulnerable else 0.36), 0.20 if is_vulnerable else 0.18)
	if is_freeze_skip:
		_shake_control(ctrl, 6.0, 0.18)
		_spawn_floating_pill(txt, pos + Vector2(0.0, -34.0), col, Color(0.95, 0.99, 1.0), 19, 0.72, Vector2(0.0, -34.0))
		_schedule_step_finish(0.28)
	elif is_vulnerable:
		_shake_control(ctrl, 5.0, 0.16)
		_spawn_floating_pill(txt, pos + Vector2(0.0, -40.0), col, Color(1.0, 0.94, 0.88), 18, 0.74, Vector2(0.0, -38.0))
		_schedule_step_finish(0.24)
	else:
		_spawn_floating_pill(txt, pos + Vector2(0.0, -36.0), col, Color(0.98, 0.99, 1.0), 16, 0.62, Vector2(0.0, -34.0))
		_schedule_step_finish(0.22)


func _play_freeze_transfer(evt: Dictionary) -> void:
	var from_idx: int = _dict_int(evt, ["from_idx", "source_idx"], 0)
	var to_idx: int = _dict_int(evt, ["to_idx", "target_idx"], 0)
	var custom_text: String = _dict_str(evt, ["text", "label"], "❄ 冻结转移！")

	var start_pos: Vector2 = _get_enemy_center(from_idx)
	var end_pos: Vector2 = _get_enemy_center(to_idx)
	if start_pos.distance_to(end_pos) < 8.0:
		start_pos += Vector2(-90.0, -24.0)

	var ice_col := Color(0.32, 0.86, 1.0)
	var flight_dur: float = 0.26
	_spawn_ring(start_pos, ice_col, 10.0, 56.0, 4.0, 0.24, 6)
	_spawn_projectile_orb(start_pos, end_pos, ice_col, 18.0, flight_dur, -88.0)

	_schedule_step_finish(0.36, flight_dur, func() -> void:
		var target_ctrl: Control = _get_enemy_control(to_idx)
		_spawn_ring(end_pos, ice_col, 16.0, 96.0, 5.5, 0.38, 10)
		_flash_target_area(target_ctrl, end_pos, Color(0.32, 0.86, 1.0, 0.55), 0.24)
		_shake_control(target_ctrl, 8.0, 0.20)
		_spawn_floating_pill(custom_text, end_pos + Vector2(0.0, -54.0), ice_col, Color(0.96, 1.0, 1.0), 20, 0.80, Vector2(0.0, -38.0))
	)


func _play_water_splash(evt: Dictionary) -> void:
	var source_idx: int = _dict_int(evt, ["source_idx", "from_idx", "origin_idx", "target_idx"], 0)
	var delta: int = _dict_int(evt, ["delta", "amount"], 1)
	var custom_text: String = _dict_str(evt, ["text", "label"], "💧 寒气扩散 +%d" % delta)
	var raw_targets: Variant = evt.get("target_indices", evt.get("targets", []))

	var origin_pos: Vector2 = _get_enemy_center(source_idx)
	var water_col := Color(0.24, 0.76, 1.0)

	# 双层水蓝波纹扩散
	_spawn_ring(origin_pos, water_col, 18.0, 165.0, 5.0, 0.42, 0)
	_spawn_ring(origin_pos, Color(0.65, 0.92, 1.0), 10.0, 118.0, 3.0, 0.34, 8)
	_spawn_floating_pill(custom_text, origin_pos + Vector2(0.0, -58.0), water_col, Color(0.95, 0.99, 1.0), 17, 0.72, Vector2(0.0, -32.0))

	if raw_targets is Array:
		var arr: Array = raw_targets
		for item: Variant in arr:
			if item is int:
				var tidx: int = item
				var tpos: Vector2 = _get_enemy_center(tidx)
				_spawn_projectile_orb(origin_pos, tpos, water_col, 10.0, 0.18, -32.0)
				_spawn_ring(tpos, water_col, 12.0, 54.0, 3.5, 0.30, 4)
				_spawn_floating_text("💧 +%d" % delta, tpos + Vector2(0.0, -28.0), Color(0.55, 0.92, 1.0), 18, 0.56, Vector2(0.0, -32.0), 1.2)

	_schedule_step_finish(0.30)


func _play_engine_trigger(evt: Dictionary) -> void:
	var engine_id: String = _dict_str(evt, ["engine_id", "id"], "")
	var element: int = _parse_element(evt.get("element", _infer_engine_element(engine_id)))
	var title: String = _dict_str(evt, ["title"], "")
	var text: String = _dict_str(evt, ["text", "detail", "summary", "message"], "")
	if text.is_empty():
		text = _default_engine_text(engine_id)
	elif not title.is_empty() and not text.begins_with(title):
		text = "%s：%s" % [title, text]

	var col: Color = GameEnums.element_color(element)
	_spawn_engine_banner(text, col)

	# 给玩家区一个温和的属性能量环，建立策略反馈联系
	var player_pos: Vector2 = _get_player_center()
	_spawn_ring(player_pos, col, 18.0, 74.0, 3.5, 0.34, 6)

	_schedule_step_finish(0.28)


func _play_enemy_action_start(evt: Dictionary) -> void:
	var enemy_idx: int = _dict_int(evt, ["enemy_idx", "target_idx", "idx"], 0)
	var enemy_name: String = _dict_str(evt, ["enemy_name", "name"], "")
	var intent_text: String = _dict_str(evt, ["intent_text", "intent", "label", "text"], "")
	var intent_type: int = _dict_int(evt, ["intent_type"], GameEnums.EnemyIntentType.ATTACK)

	var pos: Vector2 = _get_enemy_center(enemy_idx)
	var ctrl: Control = _get_enemy_control(enemy_idx)

	var accent: Color = Color(1.0, 0.38, 0.30)
	match intent_type:
		GameEnums.EnemyIntentType.DEFEND:
			accent = Color(0.36, 0.80, 1.0)
		GameEnums.EnemyIntentType.BUFF:
			accent = Color(0.98, 0.78, 0.24)
		GameEnums.EnemyIntentType.DEBUFF:
			accent = Color(0.84, 0.42, 0.96)
		GameEnums.EnemyIntentType.SUMMON:
			accent = Color(0.96, 0.74, 0.22)
		_:
			accent = Color(1.0, 0.40, 0.30)

	# 敌方卡片高亮脉冲 + 短暂前冲位移（向左冲向玩家）
	_flash_target_area(ctrl, pos, Color(accent.r, accent.g, accent.b, 0.48), 0.26)
	_lunge_control(ctrl, Vector2(-24.0, 0.0), 0.26)
	_spawn_ring(pos, accent, 20.0, 78.0, 4.0, 0.30, 0)

	var callout: String = intent_text
	if callout.is_empty():
		callout = "%s 行动！" % (enemy_name if not enemy_name.is_empty() else "敌方")
	elif not enemy_name.is_empty() and not callout.contains(enemy_name):
		callout = "%s · %s" % [enemy_name, callout]

	_spawn_floating_pill(callout, pos + Vector2(0.0, -64.0), accent, Color(1.0, 0.97, 0.92), 16, 0.68, Vector2(0.0, -24.0))
	_schedule_step_finish(0.28)


func _play_burn_tick(evt: Dictionary) -> void:
	var target_idx: int = _dict_int(evt, ["target_idx", "enemy_idx"], 0)
	var to_player: bool = _dict_bool(evt, ["target_is_player", "to_player", "is_player"], target_idx < 0)
	var dmg: int = _dict_int(evt, ["damage", "amount", "value"], 0)
	var doubled: bool = _dict_bool(evt, ["doubled", "is_doubled"], false)
	var custom_text: String = _dict_str(evt, ["text", "label"], "")

	var pos: Vector2 = _get_player_center() if to_player else _get_enemy_center(target_idx)
	var ctrl: Control = _get_player_control() if to_player else _get_enemy_control(target_idx)
	var fire_col := Color(1.0, 0.42, 0.14)

	_flash_target_area(ctrl, pos, Color(1.0, 0.38, 0.10, 0.56), 0.22)
	_shake_control(ctrl, 8.0 if doubled else 5.5, 0.18)
	_spawn_ring(pos, fire_col, 14.0, 80.0 if doubled else 58.0, 5.0, 0.32, 8)

	var txt: String = custom_text
	if txt.is_empty():
		txt = ("🔥 燃烧 ×2 -%d" % dmg) if doubled else ("🔥 燃烧 -%d" % dmg)
	_spawn_floating_text(txt, pos + Vector2(0.0, -24.0), Color(1.0, 0.68, 0.24), 25 if doubled else 22, 0.64, Vector2(0.0, -52.0), 1.35)
	_schedule_step_finish(0.24)


func _play_corruption_spawn(evt: Dictionary) -> void:
	var enemy_idx: int = _dict_int(evt, ["enemy_idx", "target_idx", "spawn_idx"], 0)
	var enemy_name: String = _dict_str(evt, ["enemy_name", "name"], "腐化僵尸")
	var custom_text: String = _dict_str(evt, ["text", "label"], "☠ 腐化异变 → %s参战！" % enemy_name)

	var pos: Vector2 = _get_enemy_center(enemy_idx)
	var purple := Color(0.68, 0.22, 0.96)
	var dark_purple := Color(0.36, 0.08, 0.54)

	# 全屏短暂暗紫闪烁 + 双重腐化冲击波
	_spawn_screen_flash(Color(0.36, 0.08, 0.52, 0.32), 0.36)
	_spawn_ring(pos, purple, 18.0, 148.0, 7.0, 0.48, 12)
	_spawn_ring(pos, dark_purple, 10.0, 96.0, 5.0, 0.36, 8)
	_spawn_center_banner(custom_text, purple, Color(0.98, 0.88, 1.0), 0.96)

	_schedule_step_finish(0.40)


func _play_enemy_summon(evt: Dictionary) -> void:
	var enemy_idx: int = _dict_int(evt, ["enemy_idx", "target_idx", "spawn_idx"], 1)
	var summoner_idx: int = _dict_int(evt, ["summoner_idx", "from_idx", "source_idx"], 0)
	var enemy_name: String = _dict_str(evt, ["enemy_name", "name"], "深渊爪牙")
	var raw_text: String = _dict_str(evt, ["text", "label"], "")

	var banner_text: String = raw_text
	if banner_text.is_empty():
		banner_text = "👑 Boss 召唤：%s！" % enemy_name
	elif not banner_text.contains("👑"):
		banner_text = "👑 %s" % banner_text

	var start_pos: Vector2 = _get_enemy_center(summoner_idx)
	var end_pos: Vector2 = _get_enemy_center(enemy_idx)
	if start_pos.distance_to(end_pos) < 16.0:
		end_pos = start_pos + Vector2(140.0, 0.0)

	var gold_col := Color(0.96, 0.74, 0.22)
	var dark_gold := Color(0.74, 0.42, 0.12)
	var beam_dur: float = 0.22

	# 召唤者起手法阵 + 暗金召唤光束飞向新随从位置
	_spawn_ring(start_pos, gold_col, 12.0, 68.0, 4.5, 0.28, 8)
	_spawn_beam(start_pos, end_pos, gold_col, dark_gold, 0.34)
	_spawn_projectile_orb(start_pos, end_pos, gold_col, 16.0, beam_dur, -34.0)
	_spawn_screen_flash(Color(0.82, 0.58, 0.12, 0.20), 0.34)
	_spawn_center_banner(banner_text, gold_col, Color(1.0, 0.96, 0.80), 0.96)

	_schedule_step_finish(0.38, beam_dur, func() -> void:
		var spawned_ctrl: Control = _get_enemy_control(enemy_idx)
		_spawn_ring(end_pos, gold_col, 18.0, 134.0, 6.5, 0.44, 12)
		_spawn_ring(end_pos, dark_gold, 10.0, 88.0, 4.5, 0.34, 8)
		_flash_target_area(spawned_ctrl, end_pos, Color(0.96, 0.74, 0.22, 0.52), 0.26)
		_shake_control(spawned_ctrl, 6.0, 0.18)
	)


func _play_buff_self(evt: Dictionary) -> void:
	var buff_id: String = _dict_str(evt, ["buff_id", "id", "card_id"], "")
	var element: int = _parse_element(evt.get("element", _infer_buff_element(buff_id)))
	var title: String = _dict_str(evt, ["title"], "")
	var text: String = _dict_str(evt, ["text", "label", "detail", "summary", "message"], "")
	var value: int = _dict_int(evt, ["value", "amount", "stacks"], 0)
	if text.is_empty():
		text = _default_buff_text(buff_id, value)
	elif not title.is_empty() and not text.begins_with(title):
		text = "%s：%s" % [title, text]

	var col: Color = _infer_buff_color(buff_id, element)
	var player_pos: Vector2 = _get_player_center()
	var player_ctrl: Control = _get_player_control()

	# 玩家周身双层强化光环 + 柔和光闪 + 醒目中文浮标
	_spawn_ring(player_pos, col, 20.0, 96.0, 5.0, 0.38, 10)
	_spawn_ring(player_pos, Color(1.0, 0.96, 0.84), 12.0, 62.0, 3.0, 0.26, 6)
	_flash_target_area(player_ctrl, player_pos, Color(col.r, col.g, col.b, 0.38), 0.24)
	_spawn_floating_pill(text, player_pos + Vector2(0.0, -56.0), col, Color(1.0, 0.98, 0.90), 18, 0.84, Vector2(0.0, -34.0))

	_schedule_step_finish(0.28)


func _play_ultimate_cast(evt: Dictionary) -> void:
	var target_idx: int = _dict_int(evt, ["target_idx", "enemy_idx"], 0)
	var out_of_turn: bool = _dict_bool(evt, ["out_of_turn", "is_counter"], false)
	var element: int = _parse_element(evt.get("element", GameEnums.Element.WATER))
	var custom_text: String = _dict_str(evt, ["text", "label"], "")
	if custom_text.is_empty():
		custom_text = "⚡ 回合外职业大招反制！" if out_of_turn else "⚡ 职业大招释放！"

	var ult_col: Color = GameEnums.element_color(element) if element != GameEnums.Element.NONE else Color(0.22, 0.86, 1.0)
	var player_pos: Vector2 = _get_player_center()
	var target_pos: Vector2 = _get_enemy_center(target_idx)
	var stage_center: Vector2 = _get_stage_center()

	# 冰蓝全屏能量波 + 屏幕光闪 + 中心大横幅 + 玩家射向目标的强能量球
	_spawn_screen_flash(Color(ult_col.r, ult_col.g, ult_col.b, 0.34), 0.42)
	_spawn_ring(stage_center, ult_col, 30.0, maxf(size.x, 1280.0) * 0.65, 8.0, 0.52, 16)
	_spawn_ring(player_pos, Color(0.82, 0.98, 1.0), 16.0, 110.0, 5.5, 0.38, 8)
	_spawn_projectile_orb(player_pos, target_pos, ult_col, 24.0, 0.24, -46.0)
	_spawn_center_banner(custom_text, ult_col, Color(1.0, 0.98, 0.82), 0.98)

	_schedule_step_finish(0.42, 0.24, func() -> void:
		var ctrl: Control = _get_enemy_control(target_idx)
		_spawn_ring(target_pos, ult_col, 18.0, 126.0, 6.5, 0.40, 12)
		_flash_target_area(ctrl, target_pos, Color(ult_col.r, ult_col.g, ult_col.b, 0.60), 0.26)
		_shake_control(ctrl, 12.0, 0.24)
	)


func _play_generic(evt: Dictionary) -> void:
	var txt: String = _dict_str(evt, ["text", "label", "message"], "")
	if not txt.is_empty():
		_spawn_floating_pill(txt, _get_stage_center() + Vector2(0.0, -80.0), Color(0.55, 0.72, 0.95), Color.WHITE, 16, 0.56, Vector2(0.0, -24.0))
	_schedule_step_finish(0.14)


# ==============================================================================
# 可视化特效构建器（全部 MOUSE_FILTER_IGNORE，零外部资源依赖）
# ==============================================================================

func _spawn_projectile_orb(
	start_pos: Vector2,
	end_pos: Vector2,
	col: Color,
	radius: float,
	duration_sec: float,
	arc_height: float
) -> void:
	var orb := _VfxOrb.new()
	orb.orb_color = col
	orb.orb_radius = radius
	orb.size = Vector2(radius * 4.0, radius * 4.0)
	orb.position = start_pos - orb.size * 0.5
	_register_node(orb)

	var orb_id: int = orb.get_instance_id()
	var mid_ctrl: Vector2 = start_pos.lerp(end_pos, 0.5) + Vector2(0.0, arc_height)
	var d: float = _dur(duration_sec)
	var tw: Tween = create_tween()
	_track_aux_tween(tw)
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(t: float) -> void:
		if not is_instance_id_valid(orb_id):
			return
		var obj: Object = instance_from_id(orb_id)
		if not (obj is Control):
			return
		var cur_orb: Control = obj as Control
		var a: Vector2 = start_pos.lerp(mid_ctrl, t)
		var b: Vector2 = mid_ctrl.lerp(end_pos, t)
		var cur: Vector2 = a.lerp(b, t)
		cur_orb.position = cur - cur_orb.size * 0.5
		cur_orb.set("progress", t)
	, 0.0, 1.0, d)
	tw.tween_callback(func() -> void:
		_free_transient_by_id(orb_id)
	)


func _spawn_ring(
	center: Vector2,
	col: Color,
	start_radius: float,
	end_radius: float,
	line_width: float,
	duration_sec: float,
	rays: int
) -> void:
	var ring := _VfxRing.new()
	ring.ring_color = col
	ring.start_radius = start_radius
	ring.end_radius = end_radius
	ring.line_width = line_width
	ring.ray_count = rays
	var box_side: float = (end_radius + line_width + 16.0) * 2.0
	ring.size = Vector2(box_side, box_side)
	ring.position = center - ring.size * 0.5
	_register_node(ring)

	var ring_id: int = ring.get_instance_id()
	var d: float = _dur(duration_sec)
	var tw: Tween = create_tween()
	_track_aux_tween(tw)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "progress", 1.0, d)
	tw.tween_callback(func() -> void:
		_free_transient_by_id(ring_id)
	)


func _spawn_screen_flash(col: Color, duration_sec: float) -> void:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.color = col
	_register_node(rect)

	var rect_id: int = rect.get_instance_id()
	var d: float = _dur(duration_sec)
	var tw: Tween = create_tween()
	_track_aux_tween(tw)
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(rect, "color:a", 0.0, d)
	tw.tween_callback(func() -> void:
		_free_transient_by_id(rect_id)
	)


func _spawn_floating_text(
	text: String,
	center_pos: Vector2,
	font_col: Color,
	font_size: int,
	duration_sec: float,
	drift: Vector2,
	pop_scale: float
) -> void:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.position = center_pos
	_register_node(holder)

	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", font_col)
	lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.08, 0.96))
	lbl.add_theme_constant_override("outline_size", 6)
	var est_w: float = maxf(180.0, float(text.length()) * float(font_size) * 0.95)
	var est_h: float = float(font_size) * 1.8
	lbl.size = Vector2(est_w, est_h)
	lbl.position = -lbl.size * 0.5
	holder.add_child(lbl)

	var holder_id: int = holder.get_instance_id()
	holder.scale = Vector2(0.55, 0.55)
	var d: float = _dur(duration_sec)
	var pop_d: float = d * 0.24
	var settle_d: float = d * 0.20
	var fade_d: float = maxf(0.05, d - pop_d)

	var tw: Tween = create_tween()
	_track_aux_tween(tw)
	tw.set_parallel(true)
	tw.tween_property(holder, "position", center_pos + drift, d).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "scale", Vector2(pop_scale, pop_scale), pop_d).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "scale", Vector2.ONE, settle_d).set_delay(pop_d).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "modulate:a", 0.0, fade_d * 0.55).set_delay(d * 0.52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.set_parallel(false)
	tw.tween_callback(func() -> void:
		_free_transient_by_id(holder_id)
	)


func _spawn_floating_pill(
	text: String,
	center_pos: Vector2,
	accent_col: Color,
	text_col: Color,
	font_size: int,
	duration_sec: float,
	drift: Vector2
) -> void:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.position = center_pos
	_register_node(holder)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.09, 0.14, 0.92)
	sb.border_color = accent_col
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	panel.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", text_col)
	lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.9))
	lbl.add_theme_constant_override("outline_size", 3)
	panel.add_child(lbl)

	var min_sz: Vector2 = panel.get_combined_minimum_size()
	panel.size = min_sz
	panel.position = -min_sz * 0.5
	holder.add_child(panel)

	var holder_id: int = holder.get_instance_id()
	holder.scale = Vector2(0.76, 0.76)
	var d: float = _dur(duration_sec)
	var tw: Tween = create_tween()
	_track_aux_tween(tw)
	tw.set_parallel(true)
	tw.tween_property(holder, "position", center_pos + drift, d).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "scale", Vector2(1.06, 1.06), d * 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "scale", Vector2.ONE, d * 0.18).set_delay(d * 0.22)
	tw.tween_property(holder, "modulate:a", 0.0, d * 0.36).set_delay(d * 0.64)
	tw.set_parallel(false)
	tw.tween_callback(func() -> void:
		_free_transient_by_id(holder_id)
	)


func _spawn_engine_banner(text: String, accent_col: Color) -> void:
	var slot: int = _banner_slot_seq % 3
	_banner_slot_seq += 1
	var w: float = size.x if size.x > 10.0 else 1280.0
	var base_pos := Vector2(w * 0.5, 96.0 + float(slot) * 46.0)

	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.position = base_pos + Vector2(0.0, -18.0)
	_register_node(holder)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.11, 0.18, 0.95)
	sb.border_color = accent_col
	sb.border_width_left = 6
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.shadow_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.32)
	sb.shadow_size = 8
	panel.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.97, 0.88))
	lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.92))
	lbl.add_theme_constant_override("outline_size", 4)
	panel.add_child(lbl)

	var min_sz: Vector2 = panel.get_combined_minimum_size()
	panel.size = min_sz
	panel.position = -min_sz * 0.5
	holder.add_child(panel)

	var holder_id: int = holder.get_instance_id()
	holder.scale = Vector2(0.84, 0.84)
	holder.modulate.a = 0.0
	var total_d: float = _dur(1.05)
	var tw: Tween = create_tween()
	_track_aux_tween(tw)
	tw.set_parallel(true)
	tw.tween_property(holder, "position", base_pos, total_d * 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "scale", Vector2.ONE, total_d * 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "modulate:a", 1.0, total_d * 0.12)
	tw.tween_property(holder, "position", base_pos + Vector2(0.0, -24.0), total_d * 0.28).set_delay(total_d * 0.72)
	tw.tween_property(holder, "modulate:a", 0.0, total_d * 0.28).set_delay(total_d * 0.72)
	tw.set_parallel(false)
	tw.tween_callback(func() -> void:
		_free_transient_by_id(holder_id)
	)


func _spawn_center_banner(text: String, accent_col: Color, text_col: Color, duration_sec: float) -> void:
	var center: Vector2 = _get_stage_center() + Vector2(0.0, -110.0)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.position = center
	_register_node(holder)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.09, 0.16, 0.96)
	sb.border_color = accent_col
	sb.border_width_left = 4
	sb.border_width_right = 4
	sb.border_width_top = 3
	sb.border_width_bottom = 3
	sb.corner_radius_top_left = 14
	sb.corner_radius_top_right = 14
	sb.corner_radius_bottom_left = 14
	sb.corner_radius_bottom_right = 14
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	sb.shadow_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.45)
	sb.shadow_size = 14
	panel.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 24)
	lbl.add_theme_color_override("font_color", text_col)
	lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.95))
	lbl.add_theme_constant_override("outline_size", 5)
	panel.add_child(lbl)

	var min_sz: Vector2 = panel.get_combined_minimum_size()
	panel.size = min_sz
	panel.position = -min_sz * 0.5
	holder.add_child(panel)

	var holder_id: int = holder.get_instance_id()
	holder.scale = Vector2(0.65, 0.65)
	var d: float = _dur(duration_sec)
	var tw: Tween = create_tween()
	_track_aux_tween(tw)
	tw.set_parallel(true)
	tw.tween_property(holder, "scale", Vector2(1.08, 1.08), d * 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "scale", Vector2.ONE, d * 0.14).set_delay(d * 0.20)
	tw.tween_property(holder, "position", center + Vector2(0.0, -28.0), d * 0.30).set_delay(d * 0.70)
	tw.tween_property(holder, "modulate:a", 0.0, d * 0.30).set_delay(d * 0.70)
	tw.set_parallel(false)
	tw.tween_callback(func() -> void:
		_free_transient_by_id(holder_id)
	)


func _flash_target_area(ctrl: Control, fallback_center: Vector2, flash_col: Color, duration_sec: float) -> void:
	var rect_box := Rect2(fallback_center - Vector2(96.0, 110.0), Vector2(192.0, 220.0))
	if is_instance_valid(ctrl) and ctrl.is_inside_tree():
		var gr: Rect2 = ctrl.get_global_rect()
		if gr.size.x > 4.0 and gr.size.y > 4.0:
			rect_box = Rect2(_to_local_pos(gr.position), gr.size)

	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = rect_box.position
	panel.size = rect_box.size
	var sb := StyleBoxFlat.new()
	sb.bg_color = flash_col
	sb.border_color = Color(flash_col.r, flash_col.g, flash_col.b, minf(1.0, flash_col.a + 0.35))
	sb.border_width_left = 3
	sb.border_width_right = 3
	sb.border_width_top = 3
	sb.border_width_bottom = 3
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10
	sb.corner_radius_bottom_right = 10
	panel.add_theme_stylebox_override("panel", sb)
	_register_node(panel)

	var panel_id: int = panel.get_instance_id()
	var d: float = _dur(duration_sec)
	var tw: Tween = create_tween()
	_track_aux_tween(tw)
	tw.tween_property(panel, "modulate:a", 0.0, d).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		_free_transient_by_id(panel_id)
	)


func _shake_control(ctrl: Control, intensity: float, duration_sec: float) -> void:
	if not is_instance_valid(ctrl) or not ctrl.is_inside_tree():
		return
	var ctrl_id: int = ctrl.get_instance_id()
	var base_pos: Vector2 = _snapshot_control(ctrl)
	var step_d: float = _dur(duration_sec) / 4.0
	var tw: Tween = create_tween()
	_track_aux_tween(tw)
	tw.tween_callback(func() -> void:
		_set_control_pos_by_id(ctrl_id, base_pos + Vector2(intensity, -intensity * 0.25))
	)
	tw.tween_interval(step_d)
	tw.tween_callback(func() -> void:
		_set_control_pos_by_id(ctrl_id, base_pos + Vector2(-intensity * 0.85, intensity * 0.2))
	)
	tw.tween_interval(step_d)
	tw.tween_callback(func() -> void:
		_set_control_pos_by_id(ctrl_id, base_pos + Vector2(intensity * 0.45, 0.0))
	)
	tw.tween_interval(step_d)
	tw.tween_callback(func() -> void:
		_restore_control_by_id(ctrl_id)
	)


func _lunge_control(ctrl: Control, offset: Vector2, duration_sec: float) -> void:
	if not is_instance_valid(ctrl) or not ctrl.is_inside_tree():
		return
	var ctrl_id: int = ctrl.get_instance_id()
	var base_pos: Vector2 = _snapshot_control(ctrl)
	var d: float = _dur(duration_sec)
	var tw: Tween = create_tween()
	_track_aux_tween(tw)
	tw.tween_method(func(t: float) -> void:
		_set_control_pos_by_id(ctrl_id, base_pos.lerp(base_pos + offset, t))
	, 0.0, 1.0, d * 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(t: float) -> void:
		_set_control_pos_by_id(ctrl_id, (base_pos + offset).lerp(base_pos, t))
	, 0.0, 1.0, d * 0.58).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		_restore_control_by_id(ctrl_id)
	)


func _set_control_pos_by_id(ctrl_id: int, new_pos: Vector2) -> void:
	if not is_instance_id_valid(ctrl_id):
		return
	var obj: Object = instance_from_id(ctrl_id)
	if obj is Control:
		(obj as Control).position = new_pos


func _snapshot_control(ctrl: Control) -> Vector2:
	var cid: int = ctrl.get_instance_id()
	if not _modified_controls.has(cid):
		_modified_controls[cid] = {
			"pos": ctrl.position,
			"modulate": ctrl.modulate,
		}
	var entry: Dictionary = _modified_controls[cid]
	return entry["pos"] as Vector2


func _restore_control_by_id(cid: int) -> void:
	if not _modified_controls.has(cid):
		return
	var entry: Dictionary = _modified_controls[cid]
	_modified_controls.erase(cid)
	if is_instance_id_valid(cid):
		var obj: Object = instance_from_id(cid)
		if obj is Control:
			var ctrl: Control = obj as Control
			ctrl.position = entry["pos"] as Vector2
			ctrl.modulate = entry["modulate"] as Color


func _restore_all_controls() -> void:
	for cid_var: Variant in _modified_controls.keys():
		if cid_var is int:
			var cid: int = cid_var as int
			var entry: Dictionary = _modified_controls[cid]
			if is_instance_id_valid(cid):
				var obj: Object = instance_from_id(cid)
				if obj is Control:
					var ctrl: Control = obj as Control
					ctrl.position = entry["pos"] as Vector2
					ctrl.modulate = entry["modulate"] as Color
	_modified_controls.clear()


# ==============================================================================
# 锚点安全解析（全判空 + 屏幕比例兜底）
# ==============================================================================

func _get_stage_center() -> Vector2:
	if size.x > 10.0 and size.y > 10.0:
		return size * 0.5
	return Vector2(640.0, 360.0)


func _to_local_pos(global_or_local: Vector2) -> Vector2:
	if is_inside_tree():
		return global_or_local - global_position
	return global_or_local


func _get_player_control() -> Control:
	var cb: Variant = _anchors.get("get_player_control", null)
	if cb is Callable and (cb as Callable).is_valid():
		var res: Variant = (cb as Callable).call()
		if is_instance_valid(res) and res is Control:
			return res as Control
	return null


func _get_enemy_control(enemy_idx: int) -> Control:
	if enemy_idx < 0:
		return null
	var cb: Variant = _anchors.get("get_enemy_control", null)
	if cb is Callable and (cb as Callable).is_valid():
		var res: Variant = (cb as Callable).call(enemy_idx)
		if is_instance_valid(res) and res is Control:
			return res as Control
	return null


func _get_player_center() -> Vector2:
	var cb: Variant = _anchors.get("get_player_center", null)
	if cb is Callable and (cb as Callable).is_valid():
		var res: Variant = (cb as Callable).call()
		if res is Vector2 and (res as Vector2) != Vector2.ZERO:
			return _to_local_pos(res as Vector2)
	var ctrl: Control = _get_player_control()
	if is_instance_valid(ctrl) and ctrl.is_inside_tree():
		var gr: Rect2 = ctrl.get_global_rect()
		if gr.size.x > 4.0 and gr.size.y > 4.0:
			return _to_local_pos(gr.get_center())
	var center: Vector2 = _get_stage_center()
	return Vector2(center.x * 0.34, center.y * 0.88)


func _get_enemy_center(enemy_idx: int) -> Vector2:
	var cb: Variant = _anchors.get("get_enemy_center", null)
	if cb is Callable and (cb as Callable).is_valid() and enemy_idx >= 0:
		var res: Variant = (cb as Callable).call(enemy_idx)
		if res is Vector2 and (res as Vector2) != Vector2.ZERO:
			return _to_local_pos(res as Vector2)
	var ctrl: Control = _get_enemy_control(enemy_idx)
	if is_instance_valid(ctrl) and ctrl.is_inside_tree():
		var gr: Rect2 = ctrl.get_global_rect()
		if gr.size.x > 4.0 and gr.size.y > 4.0:
			return _to_local_pos(gr.get_center())
	var center: Vector2 = _get_stage_center()
	var clamped_idx: int = clampi(enemy_idx, 0, 3)
	return Vector2(center.x * (1.12 + float(clamped_idx) * 0.24), center.y * 0.84)


func _get_hand_center() -> Vector2:
	var cb: Variant = _anchors.get("get_hand_center", null)
	if cb is Callable and (cb as Callable).is_valid():
		var res: Variant = (cb as Callable).call()
		if res is Vector2 and (res as Vector2) != Vector2.ZERO:
			return _to_local_pos(res as Vector2)
	var center: Vector2 = _get_stage_center()
	return Vector2(center.x * 0.78, center.y * 1.66)


# ==============================================================================
# 字典字段解析与语义映射辅助
# ==============================================================================

func _dict_int(d: Dictionary, keys: Array[String], fallback: int) -> int:
	for k: String in keys:
		if d.has(k):
			var v: Variant = d[k]
			if v is int:
				return v as int
			if v is float:
				return int(v as float)
	return fallback


func _dict_str(d: Dictionary, keys: Array[String], fallback: String) -> String:
	for k: String in keys:
		if d.has(k):
			var v: Variant = d[k]
			if v is String:
				var s: String = v as String
				if not s.is_empty():
					return s
	return fallback


func _dict_bool(d: Dictionary, keys: Array[String], fallback: bool) -> bool:
	for k: String in keys:
		if d.has(k):
			var v: Variant = d[k]
			if v is bool:
				return v as bool
	return fallback


func _parse_element(val: Variant) -> int:
	if val is int:
		return val as int
	if val is String:
		var s: String = (val as String).to_upper()
		match s:
			"WATER", "水":
				return GameEnums.Element.WATER
			"WOOD", "木":
				return GameEnums.Element.WOOD
			"FIRE", "火":
				return GameEnums.Element.FIRE
			"PHYSICAL", "物理":
				return GameEnums.Element.PHYSICAL
	return GameEnums.Element.NONE


func _parse_status(val: Variant) -> int:
	if val is int:
		return val as int
	if val is String:
		var s: String = (val as String).to_upper()
		match s:
			"FREEZE", "冻结":
				return GameEnums.Status.FREEZE
			"SILENCE", "沉默":
				return GameEnums.Status.SILENCE
			"HALLUCINATION", "幻觉":
				return GameEnums.Status.HALLUCINATION
			"POISON", "中毒":
				return GameEnums.Status.POISON
			"BURN", "燃烧":
				return GameEnums.Status.BURN
			"BLEED", "流血":
				return GameEnums.Status.BLEED
			"VULNERABLE", "易伤":
				return GameEnums.Status.VULNERABLE
	return GameEnums.Status.POISON


func _status_color(status: int) -> Color:
	match status:
		GameEnums.Status.FREEZE:
			return Color(0.32, 0.86, 1.0)
		GameEnums.Status.POISON:
			return Color(0.30, 0.88, 0.40)
		GameEnums.Status.BURN:
			return Color(1.0, 0.44, 0.16)
		GameEnums.Status.BLEED:
			return Color(0.96, 0.26, 0.34)
		GameEnums.Status.SILENCE:
			return Color(0.76, 0.56, 0.98)
		GameEnums.Status.HALLUCINATION:
			return Color(0.95, 0.42, 0.86)
		GameEnums.Status.VULNERABLE:
			return Color(1.0, 0.36, 0.56)
		_:
			return Color(0.78, 0.82, 0.90)


func _infer_engine_element(engine_id: String) -> int:
	var low: String = engine_id.to_lower()
	if low.begins_with("water"):
		return GameEnums.Element.WATER
	if low.begins_with("fire"):
		return GameEnums.Element.FIRE
	if low.begins_with("wood"):
		return GameEnums.Element.WOOD
	if low.begins_with("physical") or low.begins_with("phys"):
		return GameEnums.Element.PHYSICAL
	return GameEnums.Element.NONE


func _default_engine_text(engine_id: String) -> String:
	match engine_id:
		"fire_draw":
			return "🔥 火过牌引擎生效！"
		"fire_power":
			return "🔥 火能力引擎生效！"
		"water_draw":
			return "💧 水过牌引擎生效！"
		"water_power":
			return "💧 水能力引擎生效！"
		"wood_draw":
			return "🌿 木过牌引擎生效！"
		"wood_power":
			return "🌿 木能力引擎生效！"
		"physical_draw":
			return "🩸 物理过牌引擎生效！"
		"physical_power":
			return "🩸 物理收割引擎生效！"
		_:
			return "✦ 属性策略引擎生效！"


func _infer_buff_element(buff_id: String) -> int:
	var low: String = buff_id.to_lower()
	if low.contains("fire") or low.contains("blaze") or low.contains("burn"):
		return GameEnums.Element.FIRE
	if low.contains("wood") or low.contains("bark") or low.contains("flat_dr"):
		return GameEnums.Element.WOOD
	if low.contains("water") or low.contains("frost") or low.contains("ice"):
		return GameEnums.Element.WATER
	if low.contains("phys") or low.contains("bleed"):
		return GameEnums.Element.PHYSICAL
	return GameEnums.Element.NONE


func _infer_buff_color(buff_id: String, element: int) -> Color:
	var low: String = buff_id.to_lower()
	if low.contains("double_next") or low.contains("energy"):
		return Color(1.0, 0.86, 0.24)
	if element != GameEnums.Element.NONE:
		return GameEnums.element_color(element)
	return Color(1.0, 0.84, 0.28)


func _default_buff_text(buff_id: String, value: int) -> String:
	var low: String = buff_id.to_lower()
	if low.contains("double_next"):
		return "⚡ 下次攻击伤害×2！"
	if low.contains("blaze") or low.contains("fire_double"):
		return "🔥 本回合火/燃翻倍！"
	if low.contains("bark") or low.contains("flat_dr"):
		var dr: int = value if value > 0 else 2
		return "🌿 本回合受击 -%d" % dr
	if low.contains("energy"):
		return "⚡ 能量 +%d" % (value if value > 0 else 2)
	return "✨ 自身强化生效！"


func _spawn_beam(
	start_pos: Vector2,
	end_pos: Vector2,
	core_col: Color,
	outer_col: Color,
	duration_sec: float
) -> void:
	var beam := _VfxBeam.new()
	beam.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	beam.start_pos = start_pos
	beam.end_pos = end_pos
	beam.core_color = core_col
	beam.outer_color = outer_col
	_register_node(beam)

	var beam_id: int = beam.get_instance_id()
	var d: float = _dur(duration_sec)
	var tw: Tween = create_tween()
	_track_aux_tween(tw)
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(beam, "progress", 1.0, d)
	tw.tween_callback(func() -> void:
		_free_transient_by_id(beam_id)
	)


# ==============================================================================
# 轻量级纯代码 2D 矢量图元（无外部图片依赖）
# ==============================================================================

class _VfxOrb extends Control:
	var orb_color: Color = Color(0.3, 0.8, 1.0)
	var orb_radius: float = 16.0
	var progress: float = 0.0:
		set(value):
			progress = value
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var pulse: float = 1.0 + 0.14 * sin(progress * PI)
		var r: float = orb_radius * pulse
		draw_circle(c, r * 1.75, Color(orb_color.r, orb_color.g, orb_color.b, 0.22))
		draw_circle(c, r * 1.25, Color(orb_color.r, orb_color.g, orb_color.b, 0.48))
		draw_circle(c, r * 0.85, orb_color)
		draw_circle(c, r * 0.42, Color(1.0, 1.0, 1.0, 0.95))


class _VfxRing extends Control:
	var ring_color: Color = Color(0.3, 0.8, 1.0)
	var start_radius: float = 14.0
	var end_radius: float = 72.0
	var line_width: float = 4.0
	var ray_count: int = 0
	var progress: float = 0.0:
		set(value):
			progress = clampf(value, 0.0, 1.0)
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var alpha: float = clampf(1.0 - progress * 0.92, 0.0, 1.0)
		var cur_r: float = lerpf(start_radius, end_radius, progress)
		var cur_w: float = maxf(1.0, line_width * (1.0 - progress * 0.55))

		var outer_col := Color(ring_color.r, ring_color.g, ring_color.b, alpha * 0.9)
		var fill_col := Color(ring_color.r, ring_color.g, ring_color.b, alpha * 0.16)
		draw_circle(c, cur_r * 0.92, fill_col)
		draw_arc(c, cur_r, 0.0, TAU, 40, outer_col, cur_w, true)

		if ray_count > 0:
			var ray_col := Color(
				minf(1.0, ring_color.r + 0.25),
				minf(1.0, ring_color.g + 0.25),
				minf(1.0, ring_color.b + 0.25),
				alpha * 0.85
			)
			for i: int in range(ray_count):
				var ang: float = TAU * float(i) / float(ray_count) + progress * 0.35
				var p0: Vector2 = c + Vector2(cos(ang), sin(ang)) * (cur_r * 0.68)
				var p1: Vector2 = c + Vector2(cos(ang), sin(ang)) * (cur_r * 1.18)
				draw_line(p0, p1, ray_col, maxf(1.5, cur_w * 0.65), true)


class _VfxBeam extends Control:
	var start_pos: Vector2 = Vector2.ZERO
	var end_pos: Vector2 = Vector2.ZERO
	var core_color: Color = Color(0.96, 0.74, 0.22)
	var outer_color: Color = Color(0.74, 0.42, 0.12)
	var progress: float = 0.0:
		set(value):
			progress = clampf(value, 0.0, 1.0)
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var head_t: float = minf(1.0, progress * 1.65)
		var tail_t: float = maxf(0.0, (progress - 0.35) / 0.65)
		if head_t <= tail_t:
			return
		var alpha: float = clampf(1.0 - maxf(0.0, (progress - 0.55) / 0.45), 0.0, 1.0)
		var p_tail: Vector2 = start_pos.lerp(end_pos, tail_t)
		var p_head: Vector2 = start_pos.lerp(end_pos, head_t)
		draw_line(p_tail, p_head, Color(outer_color.r, outer_color.g, outer_color.b, alpha * 0.38), 20.0, true)
		draw_line(p_tail, p_head, Color(core_color.r, core_color.g, core_color.b, alpha * 0.85), 9.0, true)
		draw_line(p_tail, p_head, Color(1.0, 0.98, 0.86, alpha * 0.95), 3.5, true)
		draw_circle(p_head, 12.0 * alpha, Color(core_color.r, core_color.g, core_color.b, alpha * 0.65))
		draw_circle(p_head, 5.5 * alpha, Color(1.0, 0.99, 0.92, alpha))
