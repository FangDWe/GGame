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
var _control_tweens: Array[Tween] = []
var _transient_nodes: Array[Node] = []
var _modified_controls: Dictionary = {}

var _combo_float_seq: int = 0
var _banner_slot_seq: int = 0
var _proxy_attack_fired_for_card: bool = false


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


## 绑定锚点与角色序列帧动作回调字典（全部可选、全判空）：
## - "get_player_center": () -> Vector2
## - "get_enemy_center": (enemy_idx: int) -> Vector2
## - "get_hand_center": () -> Vector2
## - "get_player_control": () -> Control
## - "get_enemy_control": (enemy_idx: int) -> Control
## - "on_proxy_attack": () -> void          （K-00 替身攻击序列帧）
## - "on_proxy_hit": () -> void             （K-00/第 37 号受击序列帧）
## - "on_hero_cast": () -> void             （第 37 号下令/施法序列帧）
## - "on_enemy_attack": (enemy_idx: int) -> void （敌方/芙洛拉攻击序列帧）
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
	_proxy_attack_fired_for_card = false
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
	_proxy_attack_fired_for_card = false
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
		_proxy_attack_fired_for_card = false
		_restore_all_controls()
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


func _track_control_tween(tw: Tween) -> void:
	_control_tweens.append(tw)
	tw.finished.connect(func() -> void:
		_control_tweens.erase(tw)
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
# 14 类极简科幻战斗中间动画（克制不遮挡立绘 + 触发角色序列帧）
# ==============================================================================

func _play_card_played(evt: Dictionary) -> void:
	_combo_float_seq = 0
	var card_name: String = _dict_str(evt, ["card_name", "name", "text"], "执行指令")
	var element: int = _parse_element(evt.get("element", GameEnums.Element.NONE))
	var target_idx: int = _dict_int(evt, ["target_idx", "enemy_idx", "target"], -1)
	var to_player: bool = _dict_bool(evt, ["to_player", "target_is_player"], target_idx < 0)

	# 触发第 37 号下令序列帧；若指向敌方同步触发 K-00 攻击序列帧
	_trigger_hero_cast()
	_proxy_attack_fired_for_card = not to_player
	if not to_player:
		_trigger_proxy_attack()

	var col: Color = GameEnums.element_color(element)
	var start_pos: Vector2 = _get_hand_center()
	var end_pos: Vector2 = _get_player_center() if to_player else _get_enemy_center(target_idx)

	# 极简指令快闪标签 + 细光点弹道
	var mid_pos: Vector2 = start_pos.lerp(end_pos, 0.30) + Vector2(0.0, -24.0)
	_spawn_floating_pill("◆ %s" % card_name, mid_pos, col, Color(0.96, 0.98, 1.0), 15, 0.38, Vector2(0.0, -18.0))

	var flight_dur: float = 0.18
	_spawn_projectile_orb(start_pos, end_pos, col, 9.0, flight_dur, -42.0)

	_schedule_step_finish(0.22, flight_dur, func() -> void:
		_spawn_ring(end_pos, col, 10.0, 40.0, 2.2, 0.22, 4)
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

	# 序列帧动作回调：我方受击播放 hit，敌方受击若未由 card_played 触发则补播 K-00 攻击
	if to_player:
		_trigger_proxy_hit()
	elif not _proxy_attack_fired_for_card and hit_index <= 0:
		_proxy_attack_fired_for_card = true
		_trigger_proxy_attack()

	var is_combo: bool = hit_count > 1 or hit_index >= 0
	var pos: Vector2 = _get_player_center() if to_player else _get_enemy_center(target_idx)
	var ctrl: Control = _get_player_control() if to_player else _get_enemy_control(target_idx)

	# 连击错位偏移
	var jitter_offset: Vector2 = Vector2.ZERO
	if is_combo:
		var idx_seq: int = hit_index if hit_index >= 0 else _combo_float_seq
		_combo_float_seq += 1
		var side: float = -1.0 if (idx_seq % 2 == 0) else 1.0
		jitter_offset = Vector2(side * (22.0 + float((idx_seq % 3) * 12)), -18.0 - float((idx_seq % 4) * 12))
	else:
		_combo_float_seq = 0
		jitter_offset = Vector2(0.0, -22.0)

	var elem_col: Color = GameEnums.element_color(element)

	if full_blocked:
		var blk_text: String = custom_label if not custom_label.is_empty() else (
			"🛡 护盾格挡 (%d)" % blocked if blocked > 0 else "🛡 护盾格挡"
		)
		_spawn_ring(pos, Color(0.42, 0.86, 1.0), 16.0, 52.0, 2.5, 0.24, 4)
		_flash_control_white(ctrl, Color(1.20, 1.40, 1.55), 0.14)
		_shake_control(ctrl, 3.5, 0.12)
		_spawn_floating_text(blk_text, pos + jitter_offset, Color(0.56, 0.92, 1.0), 21, 0.54, Vector2(0.0, -40.0), 1.18)
		_schedule_step_finish(0.18 if is_combo else 0.20)
		return

	# 克制的受击闪白 + 微抖（不画大块半透明色块遮挡立绘）
	var hit_tint: Color = Color(1.65, 1.48, 1.05) if is_big_hit else Color(1.55, 1.18, 1.18)
	_flash_control_white(ctrl, hit_tint, 0.18 if is_big_hit else 0.13)
	_shake_control(ctrl, 9.0 if is_big_hit else (4.5 if is_combo else 6.0), 0.20 if is_big_hit else 0.14)

	if is_big_hit:
		var big_text: String = custom_label if not custom_label.is_empty() else ("-%d!" % amount)
		_spawn_ring(pos, Color(1.0, 0.86, 0.34), 16.0, 76.0, 3.0, 0.32, 4)
		_spawn_floating_text(big_text, pos + Vector2(0.0, -28.0), Color(1.0, 0.88, 0.32), 36, 0.72, Vector2(0.0, -60.0), 1.42)
		if blocked > 0:
			_spawn_floating_text("🛡 -%d" % blocked, pos + Vector2(44.0, 6.0), Color(0.55, 0.90, 1.0), 15, 0.44, Vector2(0.0, -22.0), 1.08)
		_schedule_step_finish(0.28)
	else:
		var dmg_text: String = custom_label if not custom_label.is_empty() else ("-%d" % amount)
		var dmg_col: Color = Color(1.0, 0.82, 0.44) if is_combo else Color(1.0, 0.40, 0.38)
		var ring_col: Color = elem_col if element != GameEnums.Element.NONE else Color(1.0, 0.92, 0.88)
		var font_sz: int = 24 if is_combo else 28
		_spawn_ring(pos + jitter_offset * 0.25, ring_col, 8.0, 34.0, 2.0, 0.18, 4)
		_spawn_floating_text(dmg_text, pos + jitter_offset, dmg_col, font_sz, 0.52, Vector2(jitter_offset.x * 0.20, -44.0), 1.26)
		if blocked > 0:
			_spawn_floating_text("🛡 -%d" % blocked, pos + Vector2(36.0, 8.0), Color(0.55, 0.90, 1.0), 15, 0.42, Vector2(0.0, -22.0), 1.08)
		_schedule_step_finish(0.17 if is_combo else 0.20)


func _play_block(evt: Dictionary) -> void:
	var amount: int = _dict_int(evt, ["amount", "block", "value"], 0)
	var target_idx: int = _dict_int(evt, ["target_idx", "enemy_idx"], -1)
	var to_player: bool = _dict_bool(evt, ["target_is_player", "to_player", "is_player"], target_idx < 0)
	var custom_label: String = _dict_str(evt, ["label", "text"], "")

	var pos: Vector2 = _get_player_center() if to_player else _get_enemy_center(target_idx)
	var ctrl: Control = _get_player_control() if to_player else _get_enemy_control(target_idx)

	var shield_col := Color(0.38, 0.84, 1.0)
	_spawn_ring(pos, shield_col, 18.0, 62.0, 2.5, 0.28, 4)
	_flash_control_white(ctrl, Color(1.12, 1.28, 1.42), 0.14)

	var txt: String = custom_label if not custom_label.is_empty() else ("🛡 +%d 护盾" % amount)
	_spawn_floating_text(txt, pos + Vector2(0.0, -26.0), Color(0.56, 0.92, 1.0), 23, 0.56, Vector2(0.0, -42.0), 1.22)
	_schedule_step_finish(0.19)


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
		var burst_text: String = custom_text
		if burst_text.is_empty():
			burst_text = "🔥 满层熔毁过热 ×2！" if is_fire else "❄ 满层停机冻结！"
		var ring_col: Color = Color(1.0, 0.50, 0.20) if is_fire else Color(0.38, 0.88, 1.0)
		_spawn_ring(pos, ring_col, 14.0, 82.0, 3.0, 0.36, 4)
		_spawn_ring(pos, Color(0.98, 0.99, 1.0), 8.0, 52.0, 1.8, 0.24, 0)
		_flash_control_white(ctrl, Color(1.50, 1.22, 1.08) if is_fire else Color(1.12, 1.42, 1.55), 0.20)
		_shake_control(ctrl, 7.5, 0.18)
		_spawn_floating_pill(burst_text, pos + Vector2(0.0, -54.0), ring_col, Color(1.0, 0.98, 0.92), 19, 0.78, Vector2(0.0, -34.0))
		_schedule_step_finish(0.32)
	else:
		var charge_text: String = custom_text
		if charge_text.is_empty():
			if is_fire:
				charge_text = "🔥 +%d 过载计数 (%d/%d)" % [delta, current, threshold]
			else:
				charge_text = "❄ +%d 休眠计数 (%d/%d)" % [delta, current, threshold]
		_spawn_ring(pos + Vector2(0.0, -8.0), col, 10.0, 38.0, 2.0, 0.22, 4)
		_spawn_floating_pill(charge_text, pos + Vector2(0.0, -54.0), col, Color(0.95, 0.98, 1.0), 14, 0.56, Vector2(0.0, -28.0))
		_schedule_step_finish(0.20)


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
				txt = "☣ 认知错乱 +%d" % stacks
			GameEnums.Status.BLEED:
				txt = "⚙ 外壳裂解 +%d" % stacks
			GameEnums.Status.BURN:
				txt = "🔥 熔毁过热 +%d" % stacks
			GameEnums.Status.FREEZE:
				txt = "❄ 停机跳过!" if is_freeze_skip else ("❄ 停机冻结 +%d" % stacks if stacks > 1 else "❄ 停机冻结!")
			GameEnums.Status.SILENCE:
				txt = "🔇 指令静默" if stacks <= 1 else "🔇 指令静默 +%d" % stacks
			GameEnums.Status.HALLUCINATION:
				txt = "📡 信号幻觉" if stacks <= 1 else "📡 信号幻觉 +%d" % stacks
			GameEnums.Status.VULNERABLE:
				txt = "🎯 护甲破损 +%d（受击+25%%）" % stacks
			_:
				txt = "%s +%d" % [GameEnums.status_name(status), stacks]

	var ring_radius: float = 52.0 if (is_freeze_skip or is_vulnerable) else 40.0
	_spawn_ring(pos, col, 12.0, ring_radius, 2.2, 0.24, 4 if (is_freeze_skip or is_vulnerable) else 0)
	_flash_control_white(ctrl, Color(1.0 + col.r * 0.35, 1.0 + col.g * 0.35, 1.0 + col.b * 0.35), 0.14)
	if is_freeze_skip:
		_shake_control(ctrl, 4.5, 0.15)
		_spawn_floating_pill(txt, pos + Vector2(0.0, -34.0), col, Color(0.95, 0.99, 1.0), 17, 0.66, Vector2(0.0, -28.0))
		_schedule_step_finish(0.25)
	elif is_vulnerable:
		_shake_control(ctrl, 4.0, 0.14)
		_spawn_floating_pill(txt, pos + Vector2(0.0, -38.0), col, Color(1.0, 0.94, 0.90), 16, 0.68, Vector2(0.0, -32.0))
		_schedule_step_finish(0.22)
	else:
		_spawn_floating_pill(txt, pos + Vector2(0.0, -36.0), col, Color(0.98, 0.99, 1.0), 15, 0.56, Vector2(0.0, -28.0))
		_schedule_step_finish(0.20)


func _play_freeze_transfer(evt: Dictionary) -> void:
	var from_idx: int = _dict_int(evt, ["from_idx", "source_idx"], 0)
	var to_idx: int = _dict_int(evt, ["to_idx", "target_idx"], 0)
	var custom_text: String = _dict_str(evt, ["text", "label"], "❄ 停机协议转移！")

	var start_pos: Vector2 = _get_enemy_center(from_idx)
	var end_pos: Vector2 = _get_enemy_center(to_idx)
	if start_pos.distance_to(end_pos) < 8.0:
		start_pos += Vector2(-90.0, -20.0)

	var ice_col := Color(0.36, 0.88, 1.0)
	var flight_dur: float = 0.24
	_spawn_ring(start_pos, ice_col, 10.0, 42.0, 2.2, 0.22, 4)
	_spawn_beam(start_pos, end_pos, ice_col, Color(0.18, 0.54, 0.78), 0.28)
	_spawn_projectile_orb(start_pos, end_pos, ice_col, 10.0, flight_dur, -56.0)

	_schedule_step_finish(0.32, flight_dur, func() -> void:
		var target_ctrl: Control = _get_enemy_control(to_idx)
		_spawn_ring(end_pos, ice_col, 14.0, 68.0, 2.8, 0.32, 4)
		_flash_control_white(target_ctrl, Color(1.14, 1.44, 1.56), 0.18)
		_shake_control(target_ctrl, 5.5, 0.16)
		_spawn_floating_pill(custom_text, end_pos + Vector2(0.0, -52.0), ice_col, Color(0.96, 1.0, 1.0), 17, 0.72, Vector2(0.0, -32.0))
	)


func _play_water_splash(evt: Dictionary) -> void:
	var source_idx: int = _dict_int(evt, ["source_idx", "from_idx", "origin_idx", "target_idx"], 0)
	var delta: int = _dict_int(evt, ["delta", "amount"], 1)
	var custom_text: String = _dict_str(evt, ["text", "label"], "❄ 休眠溢散 +%d" % delta)
	var raw_targets: Variant = evt.get("target_indices", evt.get("targets", []))

	var origin_pos: Vector2 = _get_enemy_center(source_idx)
	var water_col := Color(0.32, 0.82, 1.0)

	_spawn_ring(origin_pos, water_col, 16.0, 124.0, 2.5, 0.34, 4)
	_spawn_floating_pill(custom_text, origin_pos + Vector2(0.0, -54.0), water_col, Color(0.95, 0.99, 1.0), 15, 0.64, Vector2(0.0, -26.0))

	if raw_targets is Array:
		var arr: Array = raw_targets
		for item: Variant in arr:
			if item is int:
				var tidx: int = item
				var tpos: Vector2 = _get_enemy_center(tidx)
				_spawn_beam(origin_pos, tpos, water_col, Color(0.18, 0.50, 0.75), 0.24)
				_spawn_ring(tpos, water_col, 10.0, 40.0, 2.0, 0.24, 4)
				_spawn_floating_text("❄ +%d" % delta, tpos + Vector2(0.0, -26.0), Color(0.58, 0.94, 1.0), 17, 0.50, Vector2(0.0, -28.0), 1.15)

	_schedule_step_finish(0.26)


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

	var player_pos: Vector2 = _get_player_center()
	_spawn_ring(player_pos, col, 16.0, 56.0, 2.0, 0.28, 4)
	_schedule_step_finish(0.24)


func _play_enemy_action_start(evt: Dictionary) -> void:
	_proxy_attack_fired_for_card = false
	var enemy_idx: int = _dict_int(evt, ["enemy_idx", "target_idx", "idx"], 0)
	var enemy_name: String = _dict_str(evt, ["enemy_name", "name"], "")
	var intent_text: String = _dict_str(evt, ["intent_text", "intent", "label", "text"], "")
	var intent_type: int = _dict_int(evt, ["intent_type"], GameEnums.EnemyIntentType.ATTACK)

	# 触发敌方/芙洛拉序列帧攻击动作
	_trigger_enemy_attack(enemy_idx)

	var pos: Vector2 = _get_enemy_center(enemy_idx)
	var ctrl: Control = _get_enemy_control(enemy_idx)

	var accent: Color = Color(1.0, 0.42, 0.34)
	match intent_type:
		GameEnums.EnemyIntentType.DEFEND:
			accent = Color(0.38, 0.82, 1.0)
		GameEnums.EnemyIntentType.BUFF:
			accent = Color(0.98, 0.78, 0.28)
		GameEnums.EnemyIntentType.DEBUFF:
			accent = Color(0.84, 0.46, 0.96)
		GameEnums.EnemyIntentType.SUMMON:
			accent = Color(0.96, 0.76, 0.26)
		_:
			accent = Color(1.0, 0.42, 0.34)

	_flash_control_white(ctrl, Color(1.22, 1.22, 1.22), 0.16)
	_lunge_control(ctrl, Vector2(-18.0, 0.0), 0.24)
	_spawn_ring(pos, accent, 16.0, 56.0, 2.2, 0.24, 4)

	var callout: String = intent_text
	if callout.is_empty():
		callout = "%s 行动" % (enemy_name if not enemy_name.is_empty() else "敌方单位")
	elif not enemy_name.is_empty() and not callout.contains(enemy_name):
		callout = "%s · %s" % [enemy_name, callout]

	_spawn_floating_pill("◆ %s" % callout, pos + Vector2(0.0, -60.0), accent, Color(1.0, 0.97, 0.92), 14, 0.60, Vector2(0.0, -20.0))
	_schedule_step_finish(0.24)


func _play_burn_tick(evt: Dictionary) -> void:
	var target_idx: int = _dict_int(evt, ["target_idx", "enemy_idx"], 0)
	var to_player: bool = _dict_bool(evt, ["target_is_player", "to_player", "is_player"], target_idx < 0)
	var dmg: int = _dict_int(evt, ["damage", "amount", "value"], 0)
	var doubled: bool = _dict_bool(evt, ["doubled", "is_doubled"], false)
	var custom_text: String = _dict_str(evt, ["text", "label"], "")

	if to_player:
		_trigger_proxy_hit()

	var pos: Vector2 = _get_player_center() if to_player else _get_enemy_center(target_idx)
	var ctrl: Control = _get_player_control() if to_player else _get_enemy_control(target_idx)
	var fire_col := Color(1.0, 0.46, 0.18)

	_flash_control_white(ctrl, Color(1.48, 1.18, 1.05), 0.16)
	_shake_control(ctrl, 6.0 if doubled else 4.0, 0.15)
	_spawn_ring(pos, fire_col, 12.0, 62.0 if doubled else 46.0, 2.4, 0.26, 4)

	var txt: String = custom_text
	if txt.is_empty():
		txt = ("🔥 熔毁过热 ×2 -%d" % dmg) if doubled else ("🔥 熔毁过热 -%d" % dmg)
	_spawn_floating_text(txt, pos + Vector2(0.0, -24.0), Color(1.0, 0.68, 0.28), 24 if doubled else 21, 0.58, Vector2(0.0, -46.0), 1.28)
	_schedule_step_finish(0.22)


func _play_corruption_spawn(evt: Dictionary) -> void:
	var enemy_idx: int = _dict_int(evt, ["enemy_idx", "target_idx", "spawn_idx"], 0)
	var enemy_name: String = _dict_str(evt, ["enemy_name", "name"], "暴走机骸")
	var custom_text: String = _dict_str(evt, ["text", "label"], "⚠ 备份重启 → %s接管参战！" % enemy_name)

	var pos: Vector2 = _get_enemy_center(enemy_idx)
	var purple := Color(0.76, 0.36, 0.98)

	_spawn_screen_flash(Color(0.32, 0.10, 0.48, 0.12), 0.28)
	_spawn_ring(pos, purple, 14.0, 96.0, 3.0, 0.38, 4)
	_spawn_ring(pos, Color(0.92, 0.78, 1.0), 8.0, 62.0, 1.8, 0.28, 0)
	_spawn_center_banner(custom_text, purple, Color(0.98, 0.92, 1.0), 0.88)

	_schedule_step_finish(0.36)


func _play_enemy_summon(evt: Dictionary) -> void:
	var enemy_idx: int = _dict_int(evt, ["enemy_idx", "target_idx", "spawn_idx"], 1)
	var summoner_idx: int = _dict_int(evt, ["summoner_idx", "from_idx", "source_idx"], 0)
	var enemy_name: String = _dict_str(evt, ["enemy_name", "name"], "温室修剪蜂")
	var raw_text: String = _dict_str(evt, ["text", "label"], "")

	_trigger_enemy_attack(summoner_idx)

	var banner_text: String = raw_text
	if banner_text.is_empty():
		banner_text = "◆ 首席园丁部署：%s！" % enemy_name
	elif not banner_text.begins_with("◆") and not banner_text.begins_with("👑"):
		banner_text = "◆ %s" % banner_text

	var start_pos: Vector2 = _get_enemy_center(summoner_idx)
	var end_pos: Vector2 = _get_enemy_center(enemy_idx)
	if start_pos.distance_to(end_pos) < 16.0:
		end_pos = start_pos + Vector2(130.0, 0.0)

	var gold_col := Color(0.96, 0.78, 0.30)
	var dark_gold := Color(0.68, 0.48, 0.16)
	var beam_dur: float = 0.20

	_spawn_ring(start_pos, gold_col, 10.0, 50.0, 2.2, 0.24, 4)
	_spawn_beam(start_pos, end_pos, gold_col, dark_gold, 0.30)
	_spawn_projectile_orb(start_pos, end_pos, gold_col, 9.0, beam_dur, -26.0)
	_spawn_center_banner(banner_text, gold_col, Color(1.0, 0.97, 0.86), 0.88)

	_schedule_step_finish(0.36, beam_dur, func() -> void:
		var spawned_ctrl: Control = _get_enemy_control(enemy_idx)
		_spawn_ring(end_pos, gold_col, 14.0, 88.0, 3.0, 0.36, 4)
		_spawn_ring(end_pos, dark_gold, 8.0, 54.0, 1.8, 0.26, 0)
		_flash_control_white(spawned_ctrl, Color(1.38, 1.30, 1.05), 0.18)
		_shake_control(spawned_ctrl, 4.5, 0.15)
	)


func _play_buff_self(evt: Dictionary) -> void:
	_trigger_hero_cast()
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

	_spawn_ring(player_pos, col, 16.0, 72.0, 2.5, 0.32, 4)
	_flash_control_white(player_ctrl, Color(1.0 + col.r * 0.28, 1.0 + col.g * 0.28, 1.0 + col.b * 0.28), 0.16)
	_spawn_floating_pill(text, player_pos + Vector2(0.0, -54.0), col, Color(1.0, 0.98, 0.92), 16, 0.74, Vector2(0.0, -28.0))

	_schedule_step_finish(0.24)


func _play_ultimate_cast(evt: Dictionary) -> void:
	_trigger_hero_cast()
	_trigger_proxy_attack()
	_proxy_attack_fired_for_card = true

	var target_idx: int = _dict_int(evt, ["target_idx", "enemy_idx"], 0)
	var out_of_turn: bool = _dict_bool(evt, ["out_of_turn", "is_counter"], false)
	var element: int = _parse_element(evt.get("element", GameEnums.Element.WATER))
	var custom_text: String = _dict_str(evt, ["text", "label"], "")
	if custom_text.is_empty():
		custom_text = "⚡ 管理员紧急中断（Override）反制！" if out_of_turn else "⚡ 管理员紧急中断（Override）！"

	var ult_col: Color = GameEnums.element_color(element) if element != GameEnums.Element.NONE else Color(0.28, 0.88, 1.0)
	var player_pos: Vector2 = _get_player_center()
	var target_pos: Vector2 = _get_enemy_center(target_idx)
	var stage_center: Vector2 = _get_stage_center()

	# 克制的全屏淡青扫描波 + 细能量光束 + 顶部极简中断横幅
	_spawn_screen_flash(Color(ult_col.r, ult_col.g, ult_col.b, 0.12), 0.32)
	_spawn_ring(stage_center, ult_col, 24.0, maxf(size.x, 1280.0) * 0.50, 3.2, 0.42, 4)
	_spawn_ring(player_pos, Color(0.84, 0.98, 1.0), 14.0, 74.0, 2.4, 0.30, 4)
	_spawn_beam(player_pos, target_pos, ult_col, Color(0.14, 0.56, 0.78), 0.34)
	_spawn_projectile_orb(player_pos, target_pos, ult_col, 12.0, 0.22, -30.0)
	_spawn_center_banner(custom_text, ult_col, Color(0.96, 0.99, 1.0), 0.90)

	_schedule_step_finish(0.38, 0.22, func() -> void:
		var ctrl: Control = _get_enemy_control(target_idx)
		_spawn_ring(target_pos, ult_col, 16.0, 86.0, 3.2, 0.30, 4)
		_flash_control_white(ctrl, Color(1.18, 1.48, 1.60), 0.14)
		_shake_control(ctrl, 8.5, 0.14)
	)


func _play_generic(evt: Dictionary) -> void:
	var txt: String = _dict_str(evt, ["text", "label", "message"], "")
	if not txt.is_empty():
		_spawn_floating_pill("◆ %s" % txt, _get_stage_center() + Vector2(0.0, -80.0), Color(0.58, 0.76, 0.94), Color.WHITE, 14, 0.50, Vector2(0.0, -20.0))
	_schedule_step_finish(0.14)


# ==============================================================================
# 极简科幻可视化特效构建器（全部 MOUSE_FILTER_IGNORE，克制不遮挡立绘）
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
	orb.size = Vector2(radius * 4.5, radius * 4.5)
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
	var box_side: float = (end_radius + line_width + 14.0) * 2.0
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
	lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.07, 0.96))
	lbl.add_theme_constant_override("outline_size", 6)
	var est_w: float = maxf(180.0, float(text.length()) * float(font_size) * 0.95)
	var est_h: float = float(font_size) * 1.8
	lbl.size = Vector2(est_w, est_h)
	lbl.position = -lbl.size * 0.5
	holder.add_child(lbl)

	var holder_id: int = holder.get_instance_id()
	holder.scale = Vector2(0.62, 0.62)
	var d: float = _dur(duration_sec)
	var pop_d: float = d * 0.22
	var settle_d: float = d * 0.18
	var fade_d: float = maxf(0.05, d - pop_d)

	var tw: Tween = create_tween()
	_track_aux_tween(tw)
	tw.set_parallel(true)
	tw.tween_property(holder, "position", center_pos + drift, d).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "scale", Vector2(pop_scale, pop_scale), pop_d).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "scale", Vector2.ONE, settle_d).set_delay(pop_d).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "modulate:a", 0.0, fade_d * 0.55).set_delay(d * 0.54).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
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
	sb.bg_color = Color(0.05, 0.07, 0.10, 0.84)
	sb.border_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.85)
	sb.border_width_left = 3
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", text_col)
	lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.90))
	lbl.add_theme_constant_override("outline_size", 3)
	panel.add_child(lbl)

	var min_sz: Vector2 = panel.get_combined_minimum_size()
	panel.size = min_sz
	panel.position = -min_sz * 0.5
	holder.add_child(panel)

	var holder_id: int = holder.get_instance_id()
	holder.scale = Vector2(0.84, 0.84)
	var d: float = _dur(duration_sec)
	var tw: Tween = create_tween()
	_track_aux_tween(tw)
	tw.set_parallel(true)
	tw.tween_property(holder, "position", center_pos + drift, d).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "scale", Vector2.ONE, d * 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "modulate:a", 0.0, d * 0.36).set_delay(d * 0.64)
	tw.set_parallel(false)
	tw.tween_callback(func() -> void:
		_free_transient_by_id(holder_id)
	)


func _spawn_engine_banner(text: String, accent_col: Color) -> void:
	var slot: int = _banner_slot_seq % 3
	_banner_slot_seq += 1
	var w: float = size.x if size.x > 10.0 else 1280.0
	var base_pos := Vector2(w * 0.5, 78.0 + float(slot) * 36.0)

	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.position = base_pos + Vector2(0.0, -12.0)
	_register_node(holder)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.11, 0.86)
	sb.border_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.88)
	sb.border_width_left = 4
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 3
	sb.corner_radius_top_right = 3
	sb.corner_radius_bottom_left = 3
	sb.corner_radius_bottom_right = 3
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	panel.add_theme_stylebox_override("panel", sb)

	var display_text: String = text if text.begins_with("◆") else ("◆ %s" % text)
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = display_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.90))
	lbl.add_theme_constant_override("outline_size", 3)
	panel.add_child(lbl)

	var min_sz: Vector2 = panel.get_combined_minimum_size()
	panel.size = min_sz
	panel.position = -min_sz * 0.5
	holder.add_child(panel)

	var holder_id: int = holder.get_instance_id()
	holder.modulate.a = 0.0
	var total_d: float = _dur(0.95)
	var tw: Tween = create_tween()
	_track_aux_tween(tw)
	tw.set_parallel(true)
	tw.tween_property(holder, "position", base_pos, total_d * 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "modulate:a", 1.0, total_d * 0.12)
	tw.tween_property(holder, "position", base_pos + Vector2(0.0, -16.0), total_d * 0.28).set_delay(total_d * 0.72)
	tw.tween_property(holder, "modulate:a", 0.0, total_d * 0.28).set_delay(total_d * 0.72)
	tw.set_parallel(false)
	tw.tween_callback(func() -> void:
		_free_transient_by_id(holder_id)
	)


func _spawn_center_banner(text: String, accent_col: Color, text_col: Color, duration_sec: float) -> void:
	var w: float = size.x if size.x > 10.0 else 1280.0
	var center := Vector2(w * 0.5, 118.0)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.position = center
	_register_node(holder)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.11, 0.90)
	sb.border_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.92)
	sb.border_width_left = 4
	sb.border_width_right = 4
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 20)
	lbl.add_theme_color_override("font_color", text_col)
	lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.06, 0.92))
	lbl.add_theme_constant_override("outline_size", 4)
	panel.add_child(lbl)

	var min_sz: Vector2 = panel.get_combined_minimum_size()
	panel.size = min_sz
	panel.position = -min_sz * 0.5
	holder.add_child(panel)

	var holder_id: int = holder.get_instance_id()
	holder.scale = Vector2(0.88, 0.88)
	var d: float = _dur(duration_sec)
	var tw: Tween = create_tween()
	_track_aux_tween(tw)
	tw.set_parallel(true)
	tw.tween_property(holder, "scale", Vector2.ONE, d * 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "position", center + Vector2(0.0, -18.0), d * 0.28).set_delay(d * 0.72)
	tw.tween_property(holder, "modulate:a", 0.0, d * 0.28).set_delay(d * 0.72)
	tw.set_parallel(false)
	tw.tween_callback(func() -> void:
		_free_transient_by_id(holder_id)
	)


func _flash_control_white(ctrl: Control, flash_modulate: Color, duration_sec: float) -> void:
	if not is_instance_valid(ctrl) or not ctrl.is_inside_tree():
		return
	var ctrl_id: int = ctrl.get_instance_id()
	var base_mod: Color = _snapshot_control_modulate(ctrl)
	var d: float = _dur(duration_sec)
	var tw: Tween = create_tween()
	_track_control_tween(tw)
	tw.tween_callback(func() -> void:
		_set_control_modulate_by_id(ctrl_id, flash_modulate)
	)
	tw.tween_method(func(t: float) -> void:
		_set_control_modulate_by_id(ctrl_id, flash_modulate.lerp(base_mod, t))
	, 0.0, 1.0, d).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		_restore_control_modulate_by_id(ctrl_id)
	)


func _shake_control(ctrl: Control, intensity: float, duration_sec: float) -> void:
	if not is_instance_valid(ctrl) or not ctrl.is_inside_tree():
		return
	var ctrl_id: int = ctrl.get_instance_id()
	var base_pos: Vector2 = _snapshot_control_pos(ctrl)
	var step_d: float = _dur(duration_sec) / 4.0
	var tw: Tween = create_tween()
	_track_control_tween(tw)
	tw.tween_callback(func() -> void:
		_set_control_pos_by_id(ctrl_id, base_pos + Vector2(intensity, -intensity * 0.20))
	)
	tw.tween_interval(step_d)
	tw.tween_callback(func() -> void:
		_set_control_pos_by_id(ctrl_id, base_pos + Vector2(-intensity * 0.80, intensity * 0.16))
	)
	tw.tween_interval(step_d)
	tw.tween_callback(func() -> void:
		_set_control_pos_by_id(ctrl_id, base_pos + Vector2(intensity * 0.35, 0.0))
	)
	tw.tween_interval(step_d)
	tw.tween_callback(func() -> void:
		_restore_control_pos_by_id(ctrl_id)
	)


func _lunge_control(ctrl: Control, offset: Vector2, duration_sec: float) -> void:
	if not is_instance_valid(ctrl) or not ctrl.is_inside_tree():
		return
	var ctrl_id: int = ctrl.get_instance_id()
	var base_pos: Vector2 = _snapshot_control_pos(ctrl)
	var d: float = _dur(duration_sec)
	var tw: Tween = create_tween()
	_track_control_tween(tw)
	tw.tween_method(func(t: float) -> void:
		_set_control_pos_by_id(ctrl_id, base_pos.lerp(base_pos + offset, t))
	, 0.0, 1.0, d * 0.40).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(t: float) -> void:
		_set_control_pos_by_id(ctrl_id, (base_pos + offset).lerp(base_pos, t))
	, 0.0, 1.0, d * 0.60).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		_restore_control_pos_by_id(ctrl_id)
	)


func _set_control_pos_by_id(ctrl_id: int, new_pos: Vector2) -> void:
	if not is_instance_id_valid(ctrl_id):
		return
	var obj: Object = instance_from_id(ctrl_id)
	if obj is Control:
		(obj as Control).position = new_pos


func _set_control_modulate_by_id(ctrl_id: int, new_mod: Color) -> void:
	if not is_instance_id_valid(ctrl_id):
		return
	var obj: Object = instance_from_id(ctrl_id)
	if obj is Control:
		(obj as Control).modulate = new_mod


func _ensure_control_snapshot(ctrl: Control) -> Dictionary:
	var cid: int = ctrl.get_instance_id()
	if not _modified_controls.has(cid):
		_modified_controls[cid] = {
			"pos": ctrl.position,
			"modulate": ctrl.modulate,
			"pos_refs": 0,
			"mod_refs": 0,
		}
	return _modified_controls[cid] as Dictionary


func _snapshot_control_pos(ctrl: Control) -> Vector2:
	var entry: Dictionary = _ensure_control_snapshot(ctrl)
	entry["pos_refs"] = int(entry["pos_refs"]) + 1
	return entry["pos"] as Vector2


func _snapshot_control_modulate(ctrl: Control) -> Color:
	var entry: Dictionary = _ensure_control_snapshot(ctrl)
	entry["mod_refs"] = int(entry["mod_refs"]) + 1
	return entry["modulate"] as Color


func _restore_control_pos_by_id(cid: int) -> void:
	if not _modified_controls.has(cid):
		return
	var entry: Dictionary = _modified_controls[cid] as Dictionary
	var refs: int = maxi(0, int(entry["pos_refs"]) - 1)
	entry["pos_refs"] = refs
	if refs == 0 and is_instance_id_valid(cid):
		var obj: Object = instance_from_id(cid)
		if obj is Control:
			(obj as Control).position = entry["pos"] as Vector2
	if int(entry["pos_refs"]) == 0 and int(entry["mod_refs"]) == 0:
		_modified_controls.erase(cid)


func _restore_control_modulate_by_id(cid: int) -> void:
	if not _modified_controls.has(cid):
		return
	var entry: Dictionary = _modified_controls[cid] as Dictionary
	var refs: int = maxi(0, int(entry["mod_refs"]) - 1)
	entry["mod_refs"] = refs
	if refs == 0 and is_instance_id_valid(cid):
		var obj: Object = instance_from_id(cid)
		if obj is Control:
			(obj as Control).modulate = entry["modulate"] as Color
	if int(entry["pos_refs"]) == 0 and int(entry["mod_refs"]) == 0:
		_modified_controls.erase(cid)


func _restore_all_controls() -> void:
	for tw: Tween in _control_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_control_tweens.clear()

	for cid_var: Variant in _modified_controls.keys():
		if cid_var is int:
			var cid: int = cid_var as int
			var entry: Dictionary = _modified_controls[cid] as Dictionary
			if is_instance_id_valid(cid):
				var obj: Object = instance_from_id(cid)
				if obj is Control:
					var ctrl: Control = obj as Control
					ctrl.position = entry["pos"] as Vector2
					ctrl.modulate = entry["modulate"] as Color
	_modified_controls.clear()


# ==============================================================================
# 角色序列帧动作回调触发器（全判空，不阻塞无头测试）
# ==============================================================================

func _trigger_proxy_attack() -> void:
	var cb: Variant = _anchors.get("on_proxy_attack", null)
	if cb is Callable and (cb as Callable).is_valid():
		(cb as Callable).call()


func _trigger_proxy_hit() -> void:
	var cb: Variant = _anchors.get("on_proxy_hit", null)
	if cb is Callable and (cb as Callable).is_valid():
		(cb as Callable).call()


func _trigger_hero_cast() -> void:
	var cb: Variant = _anchors.get("on_hero_cast", null)
	if cb is Callable and (cb as Callable).is_valid():
		(cb as Callable).call()


func _trigger_enemy_attack(enemy_idx: int) -> void:
	var cb: Variant = _anchors.get("on_enemy_attack", null)
	if cb is Callable and (cb as Callable).is_valid():
		var c: Callable = cb as Callable
		if c.get_argument_count() == 0:
			c.call()
		else:
			c.call(enemy_idx)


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
	return Vector2(center.x * 0.42, center.y * 0.88)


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
	return Vector2(center.x * (1.22 + float(clamped_idx) * 0.22), center.y * 0.84)


func _get_hand_center() -> Vector2:
	var cb: Variant = _anchors.get("get_hand_center", null)
	if cb is Callable and (cb as Callable).is_valid():
		var res: Variant = (cb as Callable).call()
		if res is Vector2 and (res as Vector2) != Vector2.ZERO:
			return _to_local_pos(res as Vector2)
	var center: Vector2 = _get_stage_center()
	return Vector2(center.x * 0.86, center.y * 1.66)


# ==============================================================================
# 字典字段解析与科幻世界观语义映射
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
			"WATER", "水", "休眠", "休眠协议":
				return GameEnums.Element.WATER
			"WOOD", "木", "病毒", "逻辑病毒":
				return GameEnums.Element.WOOD
			"FIRE", "火", "过载", "热过载":
				return GameEnums.Element.FIRE
			"PHYSICAL", "物理", "拆解", "结构拆解":
				return GameEnums.Element.PHYSICAL
	return GameEnums.Element.NONE


func _parse_status(val: Variant) -> int:
	if val is int:
		return val as int
	if val is String:
		var s: String = (val as String).to_upper()
		match s:
			"FREEZE", "冻结", "停机冻结":
				return GameEnums.Status.FREEZE
			"SILENCE", "沉默", "指令静默":
				return GameEnums.Status.SILENCE
			"HALLUCINATION", "幻觉", "信号幻觉":
				return GameEnums.Status.HALLUCINATION
			"POISON", "中毒", "认知错乱":
				return GameEnums.Status.POISON
			"BURN", "燃烧", "熔毁过热":
				return GameEnums.Status.BURN
			"BLEED", "流血", "外壳裂解":
				return GameEnums.Status.BLEED
			"VULNERABLE", "易伤", "护甲破损":
				return GameEnums.Status.VULNERABLE
	return GameEnums.Status.POISON


func _status_color(status: int) -> Color:
	match status:
		GameEnums.Status.FREEZE:
			return Color(0.36, 0.88, 1.0)
		GameEnums.Status.POISON:
			return Color(0.34, 0.90, 0.46)
		GameEnums.Status.BURN:
			return Color(1.0, 0.48, 0.20)
		GameEnums.Status.BLEED:
			return Color(0.96, 0.34, 0.38)
		GameEnums.Status.SILENCE:
			return Color(0.76, 0.58, 0.98)
		GameEnums.Status.HALLUCINATION:
			return Color(0.94, 0.46, 0.86)
		GameEnums.Status.VULNERABLE:
			return Color(1.0, 0.42, 0.56)
		_:
			return Color(0.78, 0.84, 0.90)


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
			return "🔥 过载过牌协议生效"
		"fire_power":
			return "🔥 过载协议生效"
		"water_draw":
			return "💧 休眠过牌协议生效"
		"water_power":
			return "💧 休眠协议生效"
		"wood_draw":
			return "🌿 病毒过牌协议生效"
		"wood_power":
			return "🌿 病毒协议生效"
		"physical_draw":
			return "⚙ 拆解过牌协议生效"
		"physical_power":
			return "⚙ 拆解收割协议生效"
		_:
			return "常驻协议生效"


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
	if low.contains("double_next") or low.contains("double_attack") or low.contains("energy"):
		return Color(1.0, 0.86, 0.28)
	if element != GameEnums.Element.NONE:
		return GameEnums.element_color(element)
	return Color(1.0, 0.84, 0.30)


func _default_buff_text(buff_id: String, value: int) -> String:
	var low: String = buff_id.to_lower()
	if low.contains("double_next") or low.contains("double_attack"):
		return "⚡ 下次攻击伤害×2！"
	if low.contains("blaze") or low.contains("fire_double"):
		return "🔥 本回合过载/熔毁×2！"
	if low.contains("bark") or low.contains("flat_dr"):
		var dr: int = value if value > 0 else 2
		return "🌿 本回合受击 -%d" % dr
	if low.contains("energy"):
		return "⚡ 能量 +%d" % (value if value > 0 else 2)
	return "◆ 系统增益生效"


# ==============================================================================
# 极简几何 2D 矢量图元（无浑浊色块，不遮挡手绘背景与角色立绘）
# ==============================================================================

class _VfxOrb extends Control:
	var orb_color: Color = Color(0.35, 0.86, 1.0)
	var orb_radius: float = 9.0
	var progress: float = 0.0:
		set(value):
			progress = value
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var pulse: float = 1.0 + 0.12 * sin(progress * PI)
		var r: float = orb_radius * pulse
		# 外细光环 + 精致菱形核心（呼应 ui_clean_ref.png）
		draw_arc(c, r * 1.45, 0.0, TAU, 24, Color(orb_color.r, orb_color.g, orb_color.b, 0.45), 1.5, true)
		var pts := PackedVector2Array([
			c + Vector2(0.0, -r),
			c + Vector2(r * 0.78, 0.0),
			c + Vector2(0.0, r),
			c + Vector2(-r * 0.78, 0.0),
		])
		draw_colored_polygon(pts, orb_color)
		draw_circle(c, r * 0.34, Color(1.0, 1.0, 1.0, 0.96))


class _VfxRing extends Control:
	var ring_color: Color = Color(0.35, 0.86, 1.0)
	var start_radius: float = 12.0
	var end_radius: float = 56.0
	var line_width: float = 2.4
	var ray_count: int = 0
	var progress: float = 0.0:
		set(value):
			progress = clampf(value, 0.0, 1.0)
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var alpha: float = clampf(1.0 - progress * 0.94, 0.0, 1.0)
		var cur_r: float = lerpf(start_radius, end_radius, progress)
		var cur_w: float = maxf(1.0, line_width * (1.0 - progress * 0.45))

		var outer_col := Color(ring_color.r, ring_color.g, ring_color.b, alpha * 0.88)
		draw_arc(c, cur_r, 0.0, TAU, 40, outer_col, cur_w, true)

		# 简洁十字/菱形刻度线（不填充浑浊色块）
		if ray_count > 0:
			var tick_col := Color(
				minf(1.0, ring_color.r + 0.25),
				minf(1.0, ring_color.g + 0.25),
				minf(1.0, ring_color.b + 0.25),
				alpha * 0.82
			)
			for i: int in range(ray_count):
				var ang: float = TAU * float(i) / float(ray_count)
				var p0: Vector2 = c + Vector2(cos(ang), sin(ang)) * (cur_r * 0.84)
				var p1: Vector2 = c + Vector2(cos(ang), sin(ang)) * (cur_r * 1.12)
				draw_line(p0, p1, tick_col, maxf(1.2, cur_w * 0.72), true)


class _VfxBeam extends Control:
	var start_pos: Vector2 = Vector2.ZERO
	var end_pos: Vector2 = Vector2.ZERO
	var core_color: Color = Color(0.96, 0.78, 0.30)
	var outer_color: Color = Color(0.68, 0.48, 0.16)
	var progress: float = 0.0:
		set(value):
			progress = clampf(value, 0.0, 1.0)
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var head_t: float = minf(1.0, progress * 1.70)
		var tail_t: float = maxf(0.0, (progress - 0.32) / 0.68)
		if head_t <= tail_t:
			return
		var alpha: float = clampf(1.0 - maxf(0.0, (progress - 0.52) / 0.48), 0.0, 1.0)
		var p_tail: Vector2 = start_pos.lerp(end_pos, tail_t)
		var p_head: Vector2 = start_pos.lerp(end_pos, head_t)
		# 纤细精准的科幻光束（不遮挡角色）
		draw_line(p_tail, p_head, Color(outer_color.r, outer_color.g, outer_color.b, alpha * 0.32), 6.5, true)
		draw_line(p_tail, p_head, Color(core_color.r, core_color.g, core_color.b, alpha * 0.86), 2.6, true)
		draw_line(p_tail, p_head, Color(1.0, 0.99, 0.92, alpha * 0.95), 1.2, true)
		draw_circle(p_head, 5.0 * alpha, Color(core_color.r, core_color.g, core_color.b, alpha * 0.72))
		draw_circle(p_head, 2.4 * alpha, Color(1.0, 0.99, 0.94, alpha))
