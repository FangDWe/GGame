class_name CombatEngine
extends RefCounted

signal state_changed()
signal log_added(msg: String)
signal ult_window_changed(active: bool, info_text: String)
signal battle_ended(victory: bool)
signal action_event(evt: Dictionary)

const HAND_LIMIT: int = 10
const DRAW_PER_TURN: int = 5
const OPENER_DRAW_WINDOW: int = 10
const SILENCED_ENEMY_ATTACK_DAMAGE: int = 5
const ULT_BLOCK_GAIN: int = 12
const ULT_WATER_DAMAGE: int = 10
const ULT_FREEZE_STACKS: int = 1
const MAX_CONSECUTIVE_FROZEN_SKIPS: int = 5
const DEFAULT_GAUGE_THRESHOLD: int = 4
const CORE_RELIC_GAUGE_THRESHOLD: int = 3
const FIRE_GAUGE_BURN_STACKS: int = 2
const WATER_GAUGE_FREEZE_STACKS: int = 1
const MAX_GAUGE_RECURSION_DEPTH: int = 6
const MAX_ALIVE_ENEMIES_FOR_SUMMON: int = 3
const SUMMON_FULL_FALLBACK_BLOCK: int = 10

var player: CombatUnit = null
var enemies: Array[CombatUnit] = []
var draw_pile: Array[CardData] = []
var hand: Array[CardData] = []
var discard_pile: Array[CardData] = []
var exhaust_pile: Array[CardData] = []

var energy: int = 3
var max_energy: int = 3
var turn_draw_count: int = DRAW_PER_TURN
var ult_charge: int = 0
var ult_max: int = 5
var battle_event: int = GameEnums.BattleEvent.NONE
var encounter_title: String = ""
var turn_number: int = 0
var phase: String = "PLAYER_TURN"
var combat_log: Array[String] = []

# 常驻协议激活状态、临时回合增益与结构化动画事件流
var active_engines: Dictionary = {}
var physical_bleed_counter: int = 0
var recent_events: Array[Dictionary] = []

var player_flat_dr: int = 0
var fire_double_this_turn: bool = false
var next_attack_double: bool = false

var _run_state: RunState = null
var _element_core_used_this_turn: bool = false
var _enemy_had_bleed_at_turn_start: Dictionary = {}
var _consecutive_frozen_skips: int = 0
var _burn_block_earned_this_enemy_turn: int = 0


func start_battle(run_state: RunState, encounter: Dictionary) -> void:
	_run_state = run_state
	_element_core_used_this_turn = false
	_enemy_had_bleed_at_turn_start = {}
	_consecutive_frozen_skips = 0
	_burn_block_earned_this_enemy_turn = 0
	active_engines = {}
	physical_bleed_counter = 0
	recent_events = []
	player_flat_dr = 0
	fire_double_this_turn = false
	next_attack_double = false

	var p_hp: int = run_state.player_hp if run_state != null else 60
	var p_max_hp: int = run_state.player_max_hp if run_state != null else 60
	player = CombatUnit.create_player("第 37 号 / K-00", p_hp, p_max_hp)

	enemies = []
	var raw_enemies: Array = encounter.get("enemies", [])
	for item: Variant in raw_enemies:
		if item is EnemyData:
			var ed: EnemyData = item as EnemyData
			enemies.append(CombatUnit.create_enemy(ed))

	draw_pile = []
	hand = []
	discard_pile = []
	exhaust_pile = []
	combat_log = []

	if run_state != null:
		var active_deck: Array[CardData] = run_state.get_active_deck()
		_build_initial_draw_pile(active_deck)

	max_energy = run_state.get_effective_max_energy() if run_state != null else 3
	turn_draw_count = run_state.get_effective_turn_draw() if run_state != null else DRAW_PER_TURN
	energy = max_energy
	ult_max = 5
	ult_charge = 0
	battle_event = int(encounter.get("event", GameEnums.BattleEvent.NONE))
	encounter_title = str(encounter.get("title", "舱室遭遇"))
	turn_number = 0
	phase = "PLAYER_TURN"

	_add_log("=== 遭遇开始：%s ===" % encounter_title)
	var weaken_summary: String = str(encounter.get("weaken_summary", ""))
	if weaken_summary != "":
		_add_log(weaken_summary)
	if battle_event == GameEnums.BattleEvent.CORRUPTION:
		_add_log("【备份重启】残骸将被失控网络接管，非机骸敌方被击毁后将重启为【暴走机骸】继续战斗！")

	_start_player_turn(false)
	_apply_battle_start_relics()
	_snapshot_enemy_bleed_at_turn_start()
	state_changed.emit()


func _build_initial_draw_pile(active_deck: Array[CardData]) -> void:
	# 【优先加载】洗牌算法：由于 _draw_cards 使用 pop_back() 从数组尾部抽牌，
	# 抽牌堆尾部前 10 张即开局最先读入的 10 条指令。
	var openers: Array[CardData] = []
	var others: Array[CardData] = []
	for card: CardData in active_deck:
		if card == null:
			continue
		var copy: CardData = card.duplicate_card()
		if copy.is_opener:
			openers.append(copy)
		else:
			others.append(copy)

	openers.shuffle()
	others.shuffle()

	var total: int = openers.size() + others.size()
	var window_size: int = mini(OPENER_DRAW_WINDOW, total)

	draw_pile = []
	if openers.size() <= window_size:
		var fill_count: int = window_size - openers.size()
		var front_window: Array[CardData] = []
		for op: CardData in openers:
			front_window.append(op)
		for i: int in range(fill_count):
			front_window.append(others[i])
		front_window.shuffle()

		for j: int in range(fill_count, others.size()):
			draw_pile.append(others[j])
		for fc: CardData in front_window:
			draw_pile.append(fc)
	else:
		for o: CardData in others:
			draw_pile.append(o)
		for op: CardData in openers:
			draw_pile.append(op)


func get_water_threshold() -> int:
	return CORE_RELIC_GAUGE_THRESHOLD if _has_active_core_relic("core_water") else DEFAULT_GAUGE_THRESHOLD


func get_fire_threshold() -> int:
	return CORE_RELIC_GAUGE_THRESHOLD if _has_active_core_relic("core_fire") else DEFAULT_GAUGE_THRESHOLD


func has_engine(engine_id: String) -> bool:
	return bool(active_engines.get(engine_id, false))


func get_active_engine_ids() -> Array[String]:
	var ids: Array[String] = []
	for key: Variant in active_engines.keys():
		if bool(active_engines[key]):
			ids.append(str(key))
	return ids


func clear_recent_events() -> void:
	recent_events.clear()


func can_play_card(hand_idx: int) -> bool:
	if phase != "PLAYER_TURN":
		return false
	if player == null or not player.is_alive():
		return false
	if hand_idx < 0 or hand_idx >= hand.size():
		return false
	var card: CardData = hand[hand_idx]
	if card == null:
		return false
	if card.cost > energy:
		return false
	if player.get_status(GameEnums.Status.SILENCE) > 0 and not card.is_basic_attack:
		return false
	return true


func play_card(hand_idx: int, target_enemy_idx: int = 0) -> bool:
	if not can_play_card(hand_idx):
		return false

	var card: CardData = hand[hand_idx]
	var has_enemy_effect: bool = (
		card.damage > 0
		or (card.element_gauge_add > 0 and (card.element == GameEnums.Element.WATER or card.element == GameEnums.Element.FIRE))
		or (card.apply_status >= 0 and card.status_stacks > 0 and not card.apply_to_self)
	)
	var needs_enemy_target: bool = (not card.target_all and has_enemy_effect)
	var resolved_target_idx: int = -1
	if needs_enemy_target:
		resolved_target_idx = _resolve_valid_enemy_index(target_enemy_idx)
		if resolved_target_idx == -1:
			return false

	hand.remove_at(hand_idx)
	energy -= card.cost

	var elem_label: String = ""
	if card.element != GameEnums.Element.NONE:
		elem_label = "[%s]" % GameEnums.element_short_name(card.element)
	_add_log("执行指令 %s【%s】（消耗 %d 能量）" % [elem_label, card.card_name, card.cost])

	var card_target_idx: int = resolved_target_idx
	if card.target_all and has_enemy_effect:
		card_target_idx = get_first_alive_enemy_index()
	var card_to_player: bool = (not has_enemy_effect) or card_target_idx < 0
	_emit_action_event({
		"type": "card_played",
		"card_name": card.card_name,
		"element": card.element,
		"target_idx": card_target_idx,
		"to_player": card_to_player,
	})

	# 0. 属性专属常驻协议激活
	if card.is_engine_card and card.engine_id != "":
		active_engines[card.engine_id] = true
		var eng_name: String = GameEnums.engine_name(card.engine_id)
		_add_log("载入常驻协议【%s】（%s）！" % [card.card_name, eng_name])
		_emit_action_event({
			"type": "engine_trigger",
			"engine_id": card.engine_id,
			"element": card.element,
			"title": eng_name,
			"text": "载入【%s】！" % card.card_name,
		})

	# 0.5 临时回合增益指令（过载倍频 / 缓冲隔离层 / 功率倍增）
	if card.double_burn_and_fire_turn:
		fire_double_this_turn = true
		_add_log("【过载倍频】本回合施加熔毁过热层数与过载计数翻倍！")
		_emit_action_event({
			"type": "buff_self",
			"buff_id": "fire_double",
			"element": GameEnums.Element.FIRE,
			"text": "🔥 本回合过载/熔毁×2！",
		})
	if card.flat_damage_reduction_turn > 0:
		player_flat_dr += card.flat_damage_reduction_turn
		_add_log("【缓冲隔离层】本回合每次受敌伤害额外 -%d（当前累计 -%d）！" % [
			card.flat_damage_reduction_turn,
			player_flat_dr,
		])
		_emit_action_event({
			"type": "buff_self",
			"buff_id": "flat_dr",
			"element": GameEnums.Element.WOOD,
			"text": "🌿 本回合受击 -%d" % player_flat_dr,
		})
	if card.double_next_attack:
		next_attack_double = true
		_add_log("【功率倍增】本回合下一次攻击伤害翻倍！")
		_emit_action_event({
			"type": "buff_self",
			"buff_id": "double_attack",
			"element": GameEnums.Element.NONE,
			"text": "⚡ 下次攻击伤害×2！",
		})

	# 1. 获得护盾（受认知错乱影响）
	if card.block > 0:
		_grant_player_block(card.block, false)

	# 2. 获得能量
	if card.energy_gain > 0:
		energy += card.energy_gain
		_add_log("回复 %d 点能量（当前能量 %d）" % [card.energy_gain, energy])

	# 3. 对自身施加状态
	var applied_any_status: bool = false
	if card.apply_status >= 0 and card.status_stacks > 0 and card.apply_to_self:
		player.add_status(card.apply_status, card.status_stacks)
		applied_any_status = true
		_add_log("我方获得 %d 层【%s】" % [card.status_stacks, GameEnums.status_name(card.apply_status)])
		_emit_action_event({
			"type": "status",
			"status": card.apply_status,
			"stacks": card.status_stacks,
			"target_idx": -1,
			"target_is_player": true,
			"action": "apply",
		})

	# 4. 伤害、休眠/过载计数与对敌方状态结算（消费功率倍增标记）
	var is_elemental_attack: bool = (card.element != GameEnums.Element.NONE and (card.damage > 0 or card.element_gauge_add > 0))
	var use_double_attack: bool = (card.damage > 0 and next_attack_double)
	if use_double_attack:
		next_attack_double = false

	if card.target_all and has_enemy_effect:
		var alive_snapshot: Array[CombatUnit] = _get_alive_enemies()
		for target_unit: CombatUnit in alive_snapshot:
			if not target_unit.is_alive():
				continue
			if _resolve_card_effects_on_enemy(card, target_unit, use_double_attack):
				applied_any_status = true
			if _check_battle_end():
				break
	elif needs_enemy_target:
		var actual_target_idx: int = resolved_target_idx
		var hallucination_deflected: bool = false

		if card.damage > 0 and player.get_status(GameEnums.Status.HALLUCINATION) > 0:
			var alive_indices: Array[int] = _get_alive_enemy_indices()
			if alive_indices.size() > 1:
				actual_target_idx = alive_indices[randi() % alive_indices.size()]
				_add_log("【信号幻觉】传感器受扰，攻击随机锁定了 %s！" % enemies[actual_target_idx].unit_name)
			elif alive_indices.size() == 1:
				if randf() < 0.5:
					hallucination_deflected = true
					var base_self_dmg: int = player.apply_poison_modifier(card.damage)
					var self_dmg: int = mini(3, maxi(1, base_self_dmg / 2))
					var self_res: Dictionary = player.take_damage_detailed(self_dmg)
					var self_lost: int = int(self_res.get("hp_lost", 0))
					var self_blk: int = int(self_res.get("blocked", 0))
					_add_log("【信号幻觉】攻击偏斜打空，反伤自身 %d 点伤害（扣血 %d）！" % [self_dmg, self_lost])
					_emit_action_event({
						"type": "damage",
						"target_idx": -1,
						"target_is_player": true,
						"amount": self_lost,
						"total_damage": int(self_res.get("total", self_dmg)),
						"blocked": self_blk,
						"full_blocked": (self_lost <= 0 and self_blk > 0),
						"element": card.element,
						"is_big_hit": false,
					})
				else:
					_add_log("【信号幻觉】强行校准锁定，攻击仍命中 %s！" % enemies[actual_target_idx].unit_name)

		if not hallucination_deflected:
			var target_unit: CombatUnit = enemies[actual_target_idx]
			if _resolve_card_effects_on_enemy(card, target_unit, use_double_attack):
				applied_any_status = true

	# 5. 管理员紧急中断充能（协议攻击/计数或施加异常 +1；协议谐振器每回合首张属性指令额外 +1）
	if is_elemental_attack or applied_any_status:
		_add_ult_charge(1, "协议/异常充能")
	if _has_relic("element_core") and not _element_core_used_this_turn:
		if card.element != GameEnums.Element.NONE:
			_element_core_used_this_turn = true
			_add_ult_charge(1, "模块【协议谐振器】")

	# 6. 指令去向：常驻协议/单次消耗移出循环，其余入弃牌堆
	if card.is_engine_card or card.card_type == GameEnums.CardType.POWER:
		exhaust_pile.append(card)
	elif card.exhaust:
		exhaust_pile.append(card)
		_add_log("【%s】已单次消耗移出本场战斗" % card.card_name)
	else:
		discard_pile.append(card)

	# 7. 检查胜负
	if _check_battle_end():
		return true

	# 8. 指令自带抽牌
	if card.draw_count > 0:
		_draw_cards(card.draw_count)

	state_changed.emit()
	return true


func can_cast_ultimate() -> bool:
	if player == null or not player.is_alive():
		return false
	if ult_charge < ult_max:
		return false
	if phase != "PLAYER_TURN" and phase != "ENEMY_ULT_WINDOW":
		return false
	return _has_alive_enemies()


func cast_ultimate(target_enemy_idx: int = 0) -> bool:
	if not can_cast_ultimate():
		return false

	var resolved_idx: int = _resolve_valid_enemy_index(target_enemy_idx)
	if resolved_idx == -1:
		return false

	var was_ult_window: bool = (phase == "ENEMY_ULT_WINDOW")
	var target: CombatUnit = enemies[resolved_idx]

	ult_charge = 0
	player.block += ULT_BLOCK_GAIN

	_emit_action_event({
		"type": "ultimate_cast",
		"target_idx": resolved_idx,
		"out_of_turn": was_ult_window,
		"element": GameEnums.Element.WATER,
		"text": "⚡ 管理员紧急中断（Override）反制！" if was_ult_window else "⚡ 管理员紧急中断（Override）！",
	})
	_emit_action_event({
		"type": "block",
		"target_idx": -1,
		"target_is_player": true,
		"amount": ULT_BLOCK_GAIN,
	})

	var dmg_res: Dictionary = target.take_damage_detailed(ULT_WATER_DAMAGE)
	var total_incoming: int = int(dmg_res.get("total", ULT_WATER_DAMAGE))
	var bleed_bonus: int = int(dmg_res.get("bleed_bonus", 0))
	var hp_lost: int = int(dmg_res.get("hp_lost", 0))
	var blocked: int = int(dmg_res.get("blocked", 0))

	_emit_action_event({
		"type": "damage",
		"target_idx": resolved_idx,
		"target_is_player": false,
		"amount": hp_lost,
		"total_damage": total_incoming,
		"blocked": blocked,
		"full_blocked": (hp_lost <= 0 and blocked > 0),
		"element": GameEnums.Element.WATER,
		"is_big_hit": total_incoming >= 15,
	})

	var mode_tag: String = "（回合外抢断！）" if was_ult_window else ""
	var bleed_tag: String = "（外壳裂解 +%d）" % bleed_bonus if bleed_bonus > 0 else ""
	_add_log("⚡ 触发【管理员紧急中断（Override）】%s！拉起隔离力场 +%d 护盾，对 %s 造成 %d 点休眠协议伤害%s（扣血 %d）" % [
		mode_tag,
		ULT_BLOCK_GAIN,
		target.unit_name,
		total_incoming,
		bleed_tag,
		hp_lost,
	])

	if target.is_alive():
		_apply_freeze_to_enemy(target, ULT_FREEZE_STACKS, 0, false)
	else:
		_on_enemy_killed(target)

	if _check_battle_end():
		return true

	state_changed.emit()
	return true


func end_player_turn() -> void:
	if phase != "PLAYER_TURN":
		return

	fire_double_this_turn = false
	next_attack_double = false

	_discard_hand()
	_process_player_turn_end_statuses()
	if _check_battle_end():
		return

	_decay_enemy_bleed_after_player_turn()

	if _has_alive_enemies() and ult_charge >= ult_max:
		phase = "ENEMY_ULT_WINDOW"
		var info_text: String = _build_ult_window_info()
		_add_log("⚡ 管理员紧急中断（Override）反制窗口开启！%s" % info_text)
		ult_window_changed.emit(true, info_text)
		state_changed.emit()
		return

	proceed_enemy_turn()


func proceed_enemy_turn() -> void:
	if phase == "VICTORY" or phase == "DEFEAT" or phase == "ENEMY_TURN":
		return

	if phase == "ENEMY_ULT_WINDOW":
		ult_window_changed.emit(false, "")

	phase = "ENEMY_TURN"
	_burn_block_earned_this_enemy_turn = 0
	_add_log("--- 敌方行动周期（第 %d 回合）---" % turn_number)

	var player_had_bleed_before: bool = player.get_status(GameEnums.Status.BLEED) > 0
	var acting_enemies: Array[CombatUnit] = enemies.duplicate()

	for enemy: CombatUnit in acting_enemies:
		if not enemy.is_alive():
			continue
		if phase == "VICTORY" or phase == "DEFEAT":
			break

		var enemy_idx: int = _find_enemy_index(enemy)
		enemy.clear_block()

		if enemy.get_status(GameEnums.Status.FREEZE) > 0:
			enemy.dec_status(GameEnums.Status.FREEZE, 1)
			enemy.was_frozen_this_cycle = true
			_add_log("【停机冻结】%s 处于停机状态，跳过本回合行动！（剩余停机冻结: %d）" % [
				enemy.unit_name,
				enemy.get_status(GameEnums.Status.FREEZE),
			])
			_emit_action_event({
				"type": "status",
				"status": GameEnums.Status.FREEZE,
				"stacks": 1,
				"target_idx": enemy_idx,
				"target_is_player": false,
				"action": "skip",
				"text": "❄ 停机冻结跳过!",
			})
		else:
			_execute_enemy_intent(enemy)
			if _check_battle_end():
				return

		enemy.advance_intent()

		# 敌方回合末熔毁过热 DoT（受过载协议 ×2 与过载过牌 0.5 废热转盾影响）
		if enemy.is_alive() and enemy.get_status(GameEnums.Status.BURN) > 0:
			var burn_stacks: int = enemy.get_status(GameEnums.Status.BURN)
			var doubled: bool = has_engine("fire_power")
			var burn_dmg: int = burn_stacks * (2 if doubled else 1)
			var burn_lost: int = enemy.take_direct_damage(burn_dmg)
			enemy.dec_status(GameEnums.Status.BURN, 1)

			var mult_note: String = "（过载协议 ×2）" if doubled else ""
			_add_log("【熔毁过热】%s 受到 %d 点过热熔毁伤害%s（剩余熔毁过热: %d）" % [
				enemy.unit_name,
				burn_dmg,
				mult_note,
				enemy.get_status(GameEnums.Status.BURN),
			])
			_emit_action_event({
				"type": "burn_tick",
				"target_idx": enemy_idx,
				"target_is_player": false,
				"damage": burn_dmg,
				"hp_lost": burn_lost,
				"doubled": doubled,
			})
			if doubled:
				_emit_action_event({
					"type": "engine_trigger",
					"engine_id": "fire_power",
					"element": GameEnums.Element.FIRE,
					"text": "🔥 过载协议：熔毁伤害 ×2 (-%d)" % burn_dmg,
				})

			# 过载过牌（废热回收回路）：敌方受熔毁过热伤害时，我方获得 burn_dmg * 0.5 护盾
			if has_engine("fire_draw") and player.is_alive():
				var gained_blk: int = maxi(1, int(floor(float(burn_dmg) * 0.5)))
				player.block += gained_blk
				_burn_block_earned_this_enemy_turn += gained_blk
				_add_log("【过载过牌】敌方受熔毁伤害 %d，废热回收获得 %d 点护盾（当前护盾 %d）" % [
					burn_dmg,
					gained_blk,
					player.block,
				])
				_emit_action_event({
					"type": "block",
					"target_idx": -1,
					"target_is_player": true,
					"amount": gained_blk,
				})
				_emit_action_event({
					"type": "engine_trigger",
					"engine_id": "fire_draw",
					"element": GameEnums.Element.FIRE,
					"text": "🔥 过载过牌：废热转盾 +%d🛡" % gained_blk,
				})

			if not enemy.is_alive():
				_on_enemy_killed(enemy)
			if _check_battle_end():
				return

		# 敌方回合末衰减常规状态（认知错乱每回合不衰减，护甲破损/指令静默/信号幻觉各衰减 1 层）
		if enemy.is_alive():
			enemy.dec_status(GameEnums.Status.SILENCE, 1)
			enemy.dec_status(GameEnums.Status.HALLUCINATION, 1)
			enemy.dec_status(GameEnums.Status.VULNERABLE, 1)

	if player_had_bleed_before and player.is_alive():
		player.dec_status(GameEnums.Status.BLEED, 1)

	if _check_battle_end():
		return

	_start_player_turn(true)


func get_alive_enemy_count() -> int:
	var count: int = 0
	for enemy: CombatUnit in enemies:
		if enemy.is_alive():
			count += 1
	return count


func get_first_alive_enemy_index() -> int:
	return _resolve_valid_enemy_index(0)


func get_effective_intent_text(enemy: CombatUnit) -> String:
	if enemy == null or not enemy.is_alive():
		return "已击毁"
	if enemy.get_status(GameEnums.Status.FREEZE) > 0:
		return "【停机冻结】下回合跳过"
	var intent: Dictionary = enemy.current_intent
	if intent.is_empty():
		return "待机"
	var intent_type: int = int(intent.get("type", GameEnums.EnemyIntentType.ATTACK))
	if enemy.get_status(GameEnums.Status.SILENCE) > 0 and intent_type != GameEnums.EnemyIntentType.ATTACK:
		var silenced_dmg: int = _calc_enemy_attack_damage_against_player(enemy, SILENCED_ENEMY_ATTACK_DAMAGE)
		return "【指令静默】基础攻击 %d" % silenced_dmg
	var label: String = str(intent.get("label", "行动"))
	if intent_type == GameEnums.EnemyIntentType.SUMMON:
		if get_alive_enemy_count() >= MAX_ALIVE_ENEMIES_FOR_SUMMON:
			return "满员转护盾 +%d" % enemy.apply_poison_modifier(SUMMON_FULL_FALLBACK_BLOCK)
		return "👑 " + label
	var poison_stacks: int = enemy.get_status(GameEnums.Status.POISON)
	if poison_stacks > 0:
		var pct: int = enemy.get_poison_reduction_percent()
		if intent_type == GameEnums.EnemyIntentType.ATTACK and has_engine("wood_power"):
			return "%s（错乱-%d%%×病毒-50%%）" % [label, pct]
		return "%s（错乱-%d%%）" % [label, pct]
	return label


func _start_player_turn(emit_update: bool) -> void:
	turn_number += 1
	phase = "PLAYER_TURN"

	# 下回合开始清零缓冲隔离层等回合减伤与临时增幅
	player_flat_dr = 0
	fire_double_this_turn = false
	next_attack_double = false

	# 保留本轮敌方回合由【过载过牌】废热转化的剩余护盾，其余上回合常规护盾清零
	var carry_block: int = mini(player.block, _burn_block_earned_this_enemy_turn)
	player.clear_block()
	player.block = carry_block
	_burn_block_earned_this_enemy_turn = 0

	energy = max_energy
	_element_core_used_this_turn = false
	_snapshot_enemy_bleed_at_turn_start()

	# 我方回合开始被停机冻结（保留防死锁保护）
	if player.get_status(GameEnums.Status.FREEZE) > 0:
		player.dec_status(GameEnums.Status.FREEZE, 1)
		_reset_enemies_frozen_cycle_flag()
		_add_log("【停机冻结】第 %d 回合：我方系统停机，跳过本回合行动！（剩余停机冻结: %d）" % [
			turn_number,
			player.get_status(GameEnums.Status.FREEZE),
		])
		_emit_action_event({
			"type": "status",
			"status": GameEnums.Status.FREEZE,
			"stacks": 1,
			"target_idx": -1,
			"target_is_player": true,
			"action": "skip",
			"text": "❄ 我方停机跳过!",
		})
		_process_player_turn_end_statuses()
		if _check_battle_end():
			return
		_decay_enemy_bleed_after_player_turn()
		_consecutive_frozen_skips += 1
		if _consecutive_frozen_skips <= MAX_CONSECUTIVE_FROZEN_SKIPS:
			proceed_enemy_turn()
			return
		_add_log("系统强制重启解除连续停机限制，恢复行动！")

	_consecutive_frozen_skips = 0
	# 注意：回合开始不清空手牌，确保敌方回合【过载过牌】抽到的指令得以保留
	_add_log("--- 第 %d 回合：我方指令周期（能量 %d/%d，抽牌 %d）---" % [turn_number, energy, max_energy, turn_draw_count])
	_draw_cards(turn_draw_count)

	# 休眠过牌（休眠同步缓存）：下回合开始时，场上每有 1 名当前仍停机或本轮刚解除停机的存活敌方，额外抽 2 张指令
	if turn_number > 1 and has_engine("water_draw"):
		var frozen_cnt: int = 0
		for enemy: CombatUnit in enemies:
			if enemy.is_alive() and (enemy.get_status(GameEnums.Status.FREEZE) > 0 or enemy.was_frozen_this_cycle):
				frozen_cnt += 1
		if frozen_cnt > 0:
			var extra_draw: int = frozen_cnt * 2
			_draw_cards(extra_draw)
			_add_log("【休眠过牌】场上 %d 名停机/刚重启敌方，额外抽 %d 张指令！" % [frozen_cnt, extra_draw])
			_emit_action_event({
				"type": "engine_trigger",
				"engine_id": "water_draw",
				"element": GameEnums.Element.WATER,
				"text": "💧 休眠过牌：停机计数抽 +%d 指令" % extra_draw,
			})

	_reset_enemies_frozen_cycle_flag()

	if emit_update:
		state_changed.emit()


func _reset_enemies_frozen_cycle_flag() -> void:
	for enemy: CombatUnit in enemies:
		enemy.was_frozen_this_cycle = false


func _apply_battle_start_relics() -> void:
	if _run_state == null:
		return
	if _has_relic("iron_shell"):
		player.block += 6
		_add_log("模块【应急力场壳】触发：开局获得 6 点护盾")
		_emit_action_event({
			"type": "block",
			"target_idx": -1,
			"target_is_player": true,
			"amount": 6,
		})
	if _has_relic("serrated_edge"):
		_add_log("模块【工业锯齿刃】触发：全体敌方施加外壳裂解")
		for enemy: CombatUnit in enemies:
			if enemy.is_alive():
				_apply_bleed_to_enemy(enemy, 2)
	if _has_relic("frost_lantern"):
		_add_ult_charge(2, "模块【低温预充电容】")


func _grant_player_block(base_block: int, ignore_poison: bool = false) -> int:
	if base_block <= 0:
		return 0
	var blk: int = base_block if ignore_poison else player.apply_poison_modifier(base_block)
	player.block += blk
	if blk < base_block:
		_add_log("我方获得 %d 点护盾（认知错乱削弱 -%d%%，原 %d）" % [
			blk,
			player.get_poison_reduction_percent(),
			base_block,
		])
	else:
		_add_log("我方获得 %d 点护盾（当前护盾 %d）" % [blk, player.block])
	if blk > 0:
		_emit_action_event({
			"type": "block",
			"target_idx": -1,
			"target_is_player": true,
			"amount": blk,
		})
	return blk


func _resolve_card_effects_on_enemy(card: CardData, target: CombatUnit, use_double_attack: bool = false) -> bool:
	var applied_status: bool = false
	var target_had_high_poison: bool = target.get_status(GameEnums.Status.POISON) > 10
	var target_was_frozen: bool = target.get_status(GameEnums.Status.FREEZE) > 0
	var target_had_bleed: bool = target.get_status(GameEnums.Status.BLEED) > 0
	var target_burn_before: int = target.get_status(GameEnums.Status.BURN)
	var target_idx_before: int = _find_enemy_index(target)
	var did_deal_damage: bool = false

	# 热过载指令【废热盾击】：按目标当前熔毁过热层数获得护盾
	if card.burn_scale_block > 0 and target_burn_before > 0:
		var burn_blk: int = target_burn_before * card.burn_scale_block
		_grant_player_block(burn_blk, false)

	# 多段伤害与休眠/过载每段计数结算
	if card.damage > 0:
		var hits: int = maxi(1, card.hit_count)
		for hit_idx: int in range(hits):
			if not target.is_alive():
				break
			did_deal_damage = true
			_deal_player_card_hit_to_enemy(card, target, hit_idx, hits, use_double_attack)
			if target.is_alive() and card.element_gauge_add > 0:
				if card.element == GameEnums.Element.WATER or card.element == GameEnums.Element.FIRE:
					_add_element_gauge(target, card.element, card.element_gauge_add, 0)
					applied_status = true
	elif card.element_gauge_add > 0 and target.is_alive():
		if card.element == GameEnums.Element.WATER or card.element == GameEnums.Element.FIRE:
			_add_element_gauge(target, card.element, card.element_gauge_add, 0)
			applied_status = true

	# 休眠协议指令【休眠溢散】：目标处于停机冻结时，对全体存活敌方施加休眠计数
	if card.frozen_splash_water > 0 and target_was_frozen:
		var alive_all: Array[CombatUnit] = _get_alive_enemies()
		var alive_indices: Array[int] = _get_alive_enemy_indices()
		if not alive_all.is_empty():
			_add_log("【休眠溢散】目标处于停机冻结，对全体 %d 名敌方施加 +%d 休眠计数！" % [
				alive_all.size(),
				card.frozen_splash_water,
			])
			_emit_action_event({
				"type": "water_splash",
				"source_idx": target_idx_before,
				"target_indices": alive_indices,
				"delta": card.frozen_splash_water,
				"text": "💧 休眠溢散 +%d" % card.frozen_splash_water,
			})
			for unit: CombatUnit in alive_all:
				if unit.is_alive():
					_add_element_gauge(unit, GameEnums.Element.WATER, card.frozen_splash_water, 0)
			applied_status = true

	# 结构拆解指令【弱点穿刺】：命中外壳裂解敌方返还本次出牌能量并额外施加 1 层外壳裂解
	if did_deal_damage and card.refund_on_bleed and target_had_bleed:
		energy += card.cost
		_add_log("【弱点穿刺】命中外壳裂解目标：返还 %d 点能量（当前能量 %d）并额外施加 1 层外壳裂解！" % [
			card.cost,
			energy,
		])
		_emit_action_event({
			"type": "engine_trigger",
			"engine_id": "blood_lunge",
			"element": GameEnums.Element.PHYSICAL,
			"text": "🩸 弱点穿刺：退还 +%d⚡ +1裂解" % card.cost,
		})
		if target.is_alive():
			_apply_bleed_to_enemy(target, 1)
		applied_status = true

	# 病毒过牌（悖论数据汲取）：攻击认知错乱层数 > 10 的敌方时，每张攻击指令命中该目标抽 1 张指令
	if did_deal_damage and target_had_high_poison and has_engine("wood_draw"):
		_draw_cards(1)
		_add_log("【病毒过牌】攻击认知错乱 >10 层的 %s，抽 1 张指令！" % target.unit_name)
		_emit_action_event({
			"type": "engine_trigger",
			"engine_id": "wood_draw",
			"element": GameEnums.Element.WOOD,
			"text": "🌿 病毒过牌：+1指令",
		})

	# 指令直接附着异常状态
	if card.apply_status >= 0 and card.status_stacks > 0 and not card.apply_to_self:
		if target.is_alive():
			_apply_status_to_enemy(target, card.apply_status, card.status_stacks, 0)
		applied_status = true

	# 病毒协议（全域逻辑覆写）：我方所有攻击指令额外施加 1 层认知错乱
	if did_deal_damage and has_engine("wood_power") and target.is_alive():
		_apply_poison_to_enemy(target, 1)
		_emit_action_event({
			"type": "engine_trigger",
			"engine_id": "wood_power",
			"element": GameEnums.Element.WOOD,
			"text": "🌿 病毒协议：攻击注入认知错乱",
		})
		applied_status = true

	return applied_status


func _deal_player_card_hit_to_enemy(
	card: CardData,
	target: CombatUnit,
	hit_idx: int,
	total_hits: int,
	use_double_attack: bool = false
) -> void:
	var base_dmg: int = card.damage
	var notes: Array[String] = []

	var target_poison: int = target.get_status(GameEnums.Status.POISON)
	if card.poison_scale_per_stack > 0 and target_poison > 0:
		var poison_bonus: int = target_poison * card.poison_scale_per_stack
		base_dmg += poison_bonus
		notes.append("错乱核爆 +%d" % poison_bonus)

	var target_burn: int = target.get_status(GameEnums.Status.BURN)
	if card.burn_scale_damage > 0 and target_burn > 0:
		var burn_bonus: int = target_burn * card.burn_scale_damage
		base_dmg += burn_bonus
		notes.append("熔毁增伤 +%d" % burn_bonus)

	if card.synergy_status >= 0 and card.synergy_bonus_damage > 0:
		if target.get_status(card.synergy_status) > 0:
			base_dmg += card.synergy_bonus_damage
			notes.append("触发【%s】联动 +%d" % [GameEnums.status_name(card.synergy_status), card.synergy_bonus_damage])

	var after_poison: int = player.apply_poison_modifier(base_dmg)
	if after_poison < base_dmg:
		notes.append("认知错乱 -%d%%" % player.get_poison_reduction_percent())

	var final_outgoing: int = after_poison
	if has_engine("wood_power") and target_poison > 0 and final_outgoing > 0:
		var boosted: int = int(floor(float(final_outgoing) * (1.0 + float(target_poison) * 0.05)))
		if boosted > final_outgoing:
			notes.append("病毒协议 +%d%%" % (target_poison * 5))
			final_outgoing = boosted

	var dmg_mult: float = 2.0 if use_double_attack else 1.0
	var dmg_res: Dictionary = target.take_damage_detailed(final_outgoing, dmg_mult)
	var total_incoming: int = int(dmg_res.get("total", final_outgoing))
	var bleed_bonus: int = int(dmg_res.get("bleed_bonus", 0))
	var vuln_bonus: int = int(dmg_res.get("vulnerable_bonus", 0))
	var hp_lost: int = int(dmg_res.get("hp_lost", 0))
	var blocked: int = int(dmg_res.get("blocked", 0))
	var is_big_hit: bool = (total_incoming >= 15 or hp_lost >= 15)

	if bleed_bonus > 0:
		notes.append("外壳裂解 +%d" % bleed_bonus)
	if vuln_bonus > 0:
		notes.append("护甲破损 +25%%")
	if use_double_attack:
		notes.append("功率倍增 ×2")

	var hit_tag: String = "（第%d/%d段）" % [hit_idx + 1, total_hits] if total_hits > 1 else ""
	var note_str: String = "（%s）" % "，".join(notes) if not notes.is_empty() else ""
	_add_log("对 %s 造成 %d 点伤害%s%s（扣血 %d，剩余护盾 %d，HP %d/%d）" % [
		target.unit_name,
		total_incoming,
		hit_tag,
		note_str,
		hp_lost,
		target.block,
		target.hp,
		target.max_hp,
	])

	_emit_action_event({
		"type": "damage",
		"target_idx": _find_enemy_index(target),
		"target_is_player": false,
		"amount": hp_lost,
		"total_damage": total_incoming,
		"blocked": blocked,
		"full_blocked": (hp_lost <= 0 and blocked > 0),
		"element": card.element,
		"hit_index": hit_idx if total_hits > 1 else -1,
		"hit_count": total_hits,
		"is_big_hit": is_big_hit,
	})

	if not target.is_alive():
		_on_enemy_killed(target)


func _add_element_gauge(enemy: CombatUnit, element: int, delta: int, trigger_depth: int = 0) -> void:
	if enemy == null or not enemy.is_alive() or delta <= 0:
		return
	var enemy_idx: int = _find_enemy_index(enemy)

	if element == GameEnums.Element.WATER:
		var threshold: int = get_water_threshold()
		enemy.water_gauge += delta
		if enemy.water_gauge >= threshold:
			while enemy.water_gauge >= threshold and enemy.is_alive():
				enemy.water_gauge -= threshold
				_add_log("【休眠计数满】%s 休眠计数达 %d，触发 %d 层【停机冻结】！（溢出保留 %d/%d）" % [
					enemy.unit_name,
					threshold,
					WATER_GAUGE_FREEZE_STACKS,
					enemy.water_gauge,
					threshold,
				])
				_emit_action_event({
					"type": "gauge",
					"element": GameEnums.Element.WATER,
					"target_idx": enemy_idx,
					"delta": delta,
					"current": enemy.water_gauge,
					"threshold": threshold,
					"triggered": true,
				})
				_apply_freeze_to_enemy(enemy, WATER_GAUGE_FREEZE_STACKS, trigger_depth, false)
		else:
			_add_log("%s 休眠计数 +%d（%d/%d）" % [enemy.unit_name, delta, enemy.water_gauge, threshold])
			_emit_action_event({
				"type": "gauge",
				"element": GameEnums.Element.WATER,
				"target_idx": enemy_idx,
				"delta": delta,
				"current": enemy.water_gauge,
				"threshold": threshold,
				"triggered": false,
			})
	elif element == GameEnums.Element.FIRE:
		var effective_delta: int = delta * 2 if (fire_double_this_turn and phase == "PLAYER_TURN") else delta
		var threshold: int = get_fire_threshold()
		enemy.fire_gauge += effective_delta
		if enemy.fire_gauge >= threshold:
			while enemy.fire_gauge >= threshold and enemy.is_alive():
				enemy.fire_gauge -= threshold
				_add_log("【过载计数满】%s 过载计数达 %d，触发 %d 层【熔毁过热】！（溢出保留 %d/%d）" % [
					enemy.unit_name,
					threshold,
					FIRE_GAUGE_BURN_STACKS,
					enemy.fire_gauge,
					threshold,
				])
				_emit_action_event({
					"type": "gauge",
					"element": GameEnums.Element.FIRE,
					"target_idx": enemy_idx,
					"delta": effective_delta,
					"current": enemy.fire_gauge,
					"threshold": threshold,
					"triggered": true,
				})
				_apply_burn_to_enemy(enemy, FIRE_GAUGE_BURN_STACKS)
		else:
			var amp_tag: String = "（过载倍频 ×2）" if effective_delta > delta else ""
			_add_log("%s 过载计数 +%d%s（%d/%d）" % [enemy.unit_name, effective_delta, amp_tag, enemy.fire_gauge, threshold])
			_emit_action_event({
				"type": "gauge",
				"element": GameEnums.Element.FIRE,
				"target_idx": enemy_idx,
				"delta": effective_delta,
				"current": enemy.fire_gauge,
				"threshold": threshold,
				"triggered": false,
			})


func _apply_status_to_enemy(enemy: CombatUnit, status_id: int, stacks: int, trigger_depth: int = 0) -> void:
	if enemy == null or not enemy.is_alive() or status_id < 0 or stacks <= 0:
		return
	match status_id:
		GameEnums.Status.FREEZE:
			_apply_freeze_to_enemy(enemy, stacks, trigger_depth, false)
		GameEnums.Status.BURN:
			_apply_burn_to_enemy(enemy, stacks)
		GameEnums.Status.POISON:
			_apply_poison_to_enemy(enemy, stacks)
		GameEnums.Status.BLEED:
			_apply_bleed_to_enemy(enemy, stacks)
		_:
			enemy.add_status(status_id, stacks)
			var unit_word: String = "回合" if status_id == GameEnums.Status.VULNERABLE else "层"
			_add_log("%s 获得 %d %s【%s】" % [
				enemy.unit_name,
				stacks,
				unit_word,
				GameEnums.status_name(status_id),
			])
			_emit_action_event({
				"type": "status",
				"status": status_id,
				"stacks": stacks,
				"target_idx": _find_enemy_index(enemy),
				"target_is_player": false,
				"action": "apply",
			})


func _apply_freeze_to_enemy(enemy: CombatUnit, stacks: int, trigger_depth: int = 0, from_transfer: bool = false) -> void:
	if enemy == null or not enemy.is_alive() or stacks <= 0:
		return
	var was_already_frozen: bool = enemy.get_status(GameEnums.Status.FREEZE) > 0
	enemy.add_status(GameEnums.Status.FREEZE, stacks)
	var enemy_idx: int = _find_enemy_index(enemy)
	_add_log("%s 获得 %d 层【停机冻结】" % [enemy.unit_name, stacks])
	_emit_action_event({
		"type": "status",
		"status": GameEnums.Status.FREEZE,
		"stacks": stacks,
		"target_idx": enemy_idx,
		"target_is_player": false,
		"action": "apply",
	})

	# 休眠过牌（休眠同步缓存）：每有 1 名敌方进入停机冻结（含停机转移），立刻抽 1 张指令并回复 1 点能量
	if has_engine("water_draw") and (not was_already_frozen or from_transfer):
		energy += 1
		_draw_cards(1)
		_add_log("【休眠过牌】%s 进入停机冻结：抽 1 张指令并回复 1 点能量（当前能量 %d）！" % [enemy.unit_name, energy])
		_emit_action_event({
			"type": "engine_trigger",
			"engine_id": "water_draw",
			"element": GameEnums.Element.WATER,
			"text": "💧 休眠过牌：+1指令 +1⚡",
		})

	# 休眠协议（低温溢出协议）：敌方被停机冻结时，周围其他存活敌方 +1 休眠计数（含防无限递归深度限制）
	if has_engine("water_power") and trigger_depth < MAX_GAUGE_RECURSION_DEPTH and (not was_already_frozen or from_transfer):
		var splash_targets: Array[CombatUnit] = []
		var splash_indices: Array[int] = []
		for i: int in range(enemies.size()):
			var other: CombatUnit = enemies[i]
			if other != enemy and other.is_alive():
				splash_targets.append(other)
				splash_indices.append(i)
		if not splash_targets.is_empty():
			_add_log("【休眠协议】%s 停机引发休眠溢出，周围 %d 名敌方 +1 休眠计数！" % [enemy.unit_name, splash_targets.size()])
			_emit_action_event({
				"type": "water_splash",
				"source_idx": enemy_idx,
				"target_indices": splash_indices,
				"delta": 1,
				"text": "💧 休眠溢出 +1",
			})
			_emit_action_event({
				"type": "engine_trigger",
				"engine_id": "water_power",
				"element": GameEnums.Element.WATER,
				"text": "💧 休眠协议：周围敌方 +1 休眠计数",
			})
			for other: CombatUnit in splash_targets:
				if other.is_alive():
					_add_element_gauge(other, GameEnums.Element.WATER, 1, trigger_depth + 1)


func _apply_burn_to_enemy(enemy: CombatUnit, stacks: int) -> void:
	if enemy == null or not enemy.is_alive() or stacks <= 0:
		return
	var effective_stacks: int = stacks * 2 if (fire_double_this_turn and phase == "PLAYER_TURN") else stacks
	enemy.add_status(GameEnums.Status.BURN, effective_stacks)
	var amp_tag: String = "（过载倍频 ×2）" if effective_stacks > stacks else ""
	_add_log("%s 获得 %d 层【熔毁过热】%s" % [enemy.unit_name, effective_stacks, amp_tag])
	_emit_action_event({
		"type": "status",
		"status": GameEnums.Status.BURN,
		"stacks": effective_stacks,
		"target_idx": _find_enemy_index(enemy),
		"target_is_player": false,
		"action": "apply",
	})
	# 过载协议（超频散热核心）：每次附加熔毁过热时获得 +1 能量
	if has_engine("fire_power"):
		energy += 1
		_add_log("【过载协议】附加熔毁过热触发：获得 +1 能量（当前能量 %d）！" % energy)
		_emit_action_event({
			"type": "engine_trigger",
			"engine_id": "fire_power",
			"element": GameEnums.Element.FIRE,
			"text": "🔥 过载协议：+1⚡",
		})


func _apply_poison_to_enemy(enemy: CombatUnit, base_stacks: int) -> void:
	if enemy == null or not enemy.is_alive() or base_stacks <= 0:
		return
	var bonus: int = 1 if _has_active_core_relic("core_wood") else 0
	var total_stacks: int = base_stacks + bonus
	enemy.add_status(GameEnums.Status.POISON, total_stacks)
	var relic_note: String = "（悖论核 +1）" if bonus > 0 else ""
	_add_log("%s 获得 %d 层【认知错乱】%s（当前 %d 层，攻防 -%d%%）" % [
		enemy.unit_name,
		total_stacks,
		relic_note,
		enemy.get_status(GameEnums.Status.POISON),
		enemy.get_poison_reduction_percent(),
	])
	_emit_action_event({
		"type": "status",
		"status": GameEnums.Status.POISON,
		"stacks": total_stacks,
		"target_idx": _find_enemy_index(enemy),
		"target_is_player": false,
		"action": "apply",
	})


func _apply_bleed_to_enemy(enemy: CombatUnit, base_stacks: int) -> void:
	if enemy == null or not enemy.is_alive() or base_stacks <= 0:
		return
	var bonus: int = 1 if _has_active_core_relic("core_physical") else 0
	var total_stacks: int = base_stacks + bonus
	enemy.add_status(GameEnums.Status.BLEED, total_stacks)
	var relic_note: String = "（拆解核 +1）" if bonus > 0 else ""
	_add_log("%s 获得 %d 层【外壳裂解】%s（当前 %d 层）" % [
		enemy.unit_name,
		total_stacks,
		relic_note,
		enemy.get_status(GameEnums.Status.BLEED),
	])
	_emit_action_event({
		"type": "status",
		"status": GameEnums.Status.BLEED,
		"stacks": total_stacks,
		"target_idx": _find_enemy_index(enemy),
		"target_is_player": false,
		"action": "apply",
	})

	# 拆解过牌（高频拆解节拍）：每累计施加 4 层外壳裂解，抽 1 张指令（保留余数）
	if has_engine("physical_draw"):
		physical_bleed_counter += total_stacks
		var draws: int = physical_bleed_counter / 4
		physical_bleed_counter = physical_bleed_counter % 4
		if draws > 0:
			_draw_cards(draws)
			_add_log("【拆解过牌】累计外壳裂解达标，抽 %d 张指令（余数 %d/4）！" % [draws, physical_bleed_counter])
			_emit_action_event({
				"type": "engine_trigger",
				"engine_id": "physical_draw",
				"element": GameEnums.Element.PHYSICAL,
				"text": "🩸 拆解过牌：+%d 指令" % draws,
			})


func _calc_enemy_attack_damage_against_player(enemy: CombatUnit, raw_value: int) -> int:
	if raw_value <= 0:
		return 0
	var poison_stacks: int = enemy.get_status(GameEnums.Status.POISON)
	var dmg: int = 0
	if poison_stacks > 0 and has_engine("wood_power"):
		dmg = maxi(1, int(floor(float(raw_value) * enemy.get_poison_factor() * 0.5)))
	else:
		dmg = enemy.apply_poison_modifier(raw_value)
	# 缓冲隔离层固定减伤：在认知错乱降攻与病毒协议 -50% 乘算后扣除，可减至 0
	if player_flat_dr > 0:
		dmg = maxi(0, dmg - player_flat_dr)
	return dmg


func _execute_enemy_intent(enemy: CombatUnit) -> void:
	var intent: Dictionary = enemy.current_intent
	if intent.is_empty():
		return

	var enemy_idx: int = _find_enemy_index(enemy)
	var intent_type: int = int(intent.get("type", GameEnums.EnemyIntentType.ATTACK))
	var value: int = int(intent.get("value", 0))
	var status_id: int = int(intent.get("status", -1))
	var stacks: int = int(intent.get("stacks", 0))
	var label: String = str(intent.get("label", "行动"))

	# 敌方指令静默（由我方施加）：非攻击意图强制转为低伤基础攻击（5伤）
	if enemy.get_status(GameEnums.Status.SILENCE) > 0 and intent_type != GameEnums.EnemyIntentType.ATTACK:
		_add_log("【指令静默】%s 无法执行【%s】，强制转为 %d 点基础攻击！" % [
			enemy.unit_name,
			label,
			SILENCED_ENEMY_ATTACK_DAMAGE,
		])
		intent_type = GameEnums.EnemyIntentType.ATTACK
		value = SILENCED_ENEMY_ATTACK_DAMAGE
		status_id = -1
		stacks = 0
		label = "静默基础攻击"

	_emit_action_event({
		"type": "enemy_action_start",
		"enemy_idx": enemy_idx,
		"enemy_name": enemy.unit_name,
		"intent_text": label,
		"intent_type": intent_type,
	})

	match intent_type:
		GameEnums.EnemyIntentType.ATTACK:
			if enemy.get_status(GameEnums.Status.HALLUCINATION) > 0:
				_execute_hallucinated_enemy_attack(enemy, value, status_id, stacks, label)
			else:
				_apply_enemy_attack_to_target(enemy, player, value, status_id, stacks, label)

		GameEnums.EnemyIntentType.DEFEND:
			var blk: int = enemy.apply_poison_modifier(value)
			var poison_note: String = "（认知错乱 -%d%%）" % enemy.get_poison_reduction_percent() if blk < value else ""
			enemy.block += blk
			_add_log("%s 执行【%s】%s，获得 %d 点护盾（当前护盾 %d）" % [
				enemy.unit_name,
				label,
				poison_note,
				blk,
				enemy.block,
			])
			if blk > 0:
				_emit_action_event({
					"type": "block",
					"target_idx": enemy_idx,
					"target_is_player": false,
					"amount": blk,
				})
			if status_id >= 0 and stacks > 0:
				enemy.add_status(status_id, stacks)

		GameEnums.EnemyIntentType.BUFF:
			if value > 0:
				var blk: int = enemy.apply_poison_modifier(value)
				enemy.block += blk
				if blk > 0:
					_emit_action_event({
						"type": "block",
						"target_idx": enemy_idx,
						"target_is_player": false,
						"amount": blk,
					})
			if status_id >= 0 and stacks > 0:
				enemy.add_status(status_id, stacks)
			_add_log("%s 执行【%s】强化自身" % [enemy.unit_name, label])

		GameEnums.EnemyIntentType.DEBUFF:
			if status_id >= 0 and stacks > 0:
				if status_id == GameEnums.Status.FREEZE or status_id == GameEnums.Status.SILENCE or status_id == GameEnums.Status.HALLUCINATION:
					_add_log("%s 执行【%s】（无控制效果）" % [enemy.unit_name, label])
				else:
					player.add_status(status_id, stacks)
					_add_log("%s 执行【%s】，对我方施加 %d 层【%s】！" % [
						enemy.unit_name,
						label,
						stacks,
						GameEnums.status_name(status_id),
					])
					_emit_action_event({
						"type": "status",
						"status": status_id,
						"stacks": stacks,
						"target_idx": -1,
						"target_is_player": true,
						"action": "apply",
					})
			else:
				_add_log("%s 执行【%s】" % [enemy.unit_name, label])

		GameEnums.EnemyIntentType.SUMMON:
			if get_alive_enemy_count() < MAX_ALIVE_ENEMIES_FOR_SUMMON:
				var weakened_cnt: int = _run_state.boss_weakened_count if _run_state != null else 0
				var minion_data: EnemyData = ContentDB.create_boss_minion_enemy(weakened_cnt)
				var minion_unit: CombatUnit = CombatUnit.create_enemy(minion_data)
				enemies.append(minion_unit)
				var new_idx: int = enemies.size() - 1
				_add_log("👑 %s 召唤增援【%s】（HP %d）！" % [
					enemy.unit_name,
					minion_unit.unit_name,
					minion_unit.max_hp,
				])
				_emit_action_event({
					"type": "enemy_summon",
					"enemy_idx": new_idx,
					"enemy_name": minion_unit.unit_name,
					"summoner_idx": enemy_idx,
					"text": "%s 召唤增援：%s" % [enemy.unit_name, minion_unit.unit_name],
				})
			else:
				var fallback_blk: int = enemy.apply_poison_modifier(SUMMON_FULL_FALLBACK_BLOCK)
				enemy.block += fallback_blk
				_add_log("%s 战场已满 %d 名单位，增援转为自身获得 %d 点护盾！" % [
					enemy.unit_name,
					MAX_ALIVE_ENEMIES_FOR_SUMMON,
					fallback_blk,
				])
				if fallback_blk > 0:
					_emit_action_event({
						"type": "block",
						"target_idx": enemy_idx,
						"target_is_player": false,
						"amount": fallback_blk,
					})


func _execute_hallucinated_enemy_attack(
	attacker: CombatUnit,
	raw_value: int,
	status_id: int,
	stacks: int,
	label: String
) -> void:
	var other_enemies: Array[CombatUnit] = []
	for unit: CombatUnit in enemies:
		if unit != attacker and unit.is_alive():
			other_enemies.append(unit)

	if not other_enemies.is_empty():
		var candidates: Array[CombatUnit] = [player]
		for other: CombatUnit in other_enemies:
			candidates.append(other)
		var chosen: CombatUnit = candidates[randi() % candidates.size()]
		if chosen == player:
			_add_log("【信号幻觉】%s 传感器错乱，攻击仍锁定了我方！" % attacker.unit_name)
			_apply_enemy_attack_to_target(attacker, player, raw_value, status_id, stacks, label)
		else:
			_add_log("【信号幻觉】%s 敌我识别失效，转而攻击友军 %s！" % [attacker.unit_name, chosen.unit_name])
			_apply_enemy_attack_to_target(attacker, chosen, raw_value, status_id, stacks, label)
	else:
		if randf() < 0.5:
			var poisoned_val: int = attacker.apply_poison_modifier(raw_value)
			var self_dmg: int = maxi(1, poisoned_val / 2)
			var self_res: Dictionary = attacker.take_damage_detailed(self_dmg)
			var hp_lost: int = int(self_res.get("hp_lost", 0))
			var blk: int = int(self_res.get("blocked", 0))
			_add_log("【信号幻觉】%s 攻击偏斜打空，反伤自身 %d 点伤害（扣血 %d）！" % [
				attacker.unit_name,
				self_dmg,
				hp_lost,
			])
			_emit_action_event({
				"type": "damage",
				"target_idx": _find_enemy_index(attacker),
				"target_is_player": false,
				"amount": hp_lost,
				"total_damage": int(self_res.get("total", self_dmg)),
				"blocked": blk,
				"full_blocked": (hp_lost <= 0 and blk > 0),
				"element": GameEnums.Element.NONE,
				"is_big_hit": false,
			})
			if not attacker.is_alive():
				_on_enemy_killed(attacker)
		else:
			_add_log("【信号幻觉】%s 乱序攻击仍命中了我方！" % attacker.unit_name)
			_apply_enemy_attack_to_target(attacker, player, raw_value, status_id, stacks, label)


func _apply_enemy_attack_to_target(
	attacker: CombatUnit,
	target: CombatUnit,
	raw_value: int,
	status_id: int,
	stacks: int,
	label: String
) -> void:
	var dmg: int = 0
	var mod_notes: Array[String] = []
	var wood_power_triggered: bool = false

	if target.is_player:
		dmg = _calc_enemy_attack_damage_against_player(attacker, raw_value)
		var poison_stacks: int = attacker.get_status(GameEnums.Status.POISON)
		if poison_stacks > 0:
			mod_notes.append("认知错乱 -%d%%" % attacker.get_poison_reduction_percent())
			if has_engine("wood_power"):
				mod_notes.append("病毒协议 ×50%%")
				wood_power_triggered = true
		if player_flat_dr > 0:
			mod_notes.append("缓冲隔离层 -%d" % player_flat_dr)
	else:
		dmg = attacker.apply_poison_modifier(raw_value)
		if dmg < raw_value:
			mod_notes.append("认知错乱 -%d%%" % attacker.get_poison_reduction_percent())

	var dmg_res: Dictionary = target.take_damage_detailed(dmg)
	var total_incoming: int = int(dmg_res.get("total", dmg))
	var bleed_bonus: int = int(dmg_res.get("bleed_bonus", 0))
	var vuln_bonus: int = int(dmg_res.get("vulnerable_bonus", 0))
	var hp_lost: int = int(dmg_res.get("hp_lost", 0))
	var blocked: int = int(dmg_res.get("blocked", 0))
	if bleed_bonus > 0:
		mod_notes.append("外壳裂解 +%d" % bleed_bonus)
	if vuln_bonus > 0:
		mod_notes.append("护甲破损 +25%%")

	var note_str: String = "（%s）" % "，".join(mod_notes) if not mod_notes.is_empty() else ""
	_add_log("%s 执行【%s】攻击 %s %d 点%s（扣血 %d，剩余护盾 %d）" % [
		attacker.unit_name,
		label,
		target.unit_name,
		total_incoming,
		note_str,
		hp_lost,
		target.block,
	])

	if wood_power_triggered:
		_emit_action_event({
			"type": "engine_trigger",
			"engine_id": "wood_power",
			"element": GameEnums.Element.WOOD,
			"text": "🌿 病毒协议：错乱敌伤 -50%",
		})

	_emit_action_event({
		"type": "damage",
		"target_idx": -1 if target.is_player else _find_enemy_index(target),
		"target_is_player": target.is_player,
		"amount": hp_lost,
		"total_damage": total_incoming,
		"blocked": blocked,
		"full_blocked": (hp_lost <= 0 and (blocked > 0 or total_incoming == 0)),
		"element": GameEnums.Element.NONE,
		"is_big_hit": total_incoming >= 15,
	})

	# 过载过牌（废热回收回路）：被熔毁过热敌方攻击时，立刻抽 1 张指令加入手牌（下回合开始不清空手牌）
	if target.is_player and target.is_alive() and attacker.get_status(GameEnums.Status.BURN) > 0 and has_engine("fire_draw"):
		_draw_cards(1)
		_add_log("【过载过牌】被熔毁过热的 %s 攻击，立刻抽 1 张指令保留至下回合！" % attacker.unit_name)
		_emit_action_event({
			"type": "engine_trigger",
			"engine_id": "fire_draw",
			"element": GameEnums.Element.FIRE,
			"text": "🔥 过载过牌：受击抽 +1 指令",
		})

	if status_id >= 0 and stacks > 0 and target.is_alive():
		var is_enemy_control_on_player: bool = (
			target.is_player
			and (status_id == GameEnums.Status.FREEZE or status_id == GameEnums.Status.SILENCE or status_id == GameEnums.Status.HALLUCINATION)
		)
		if not is_enemy_control_on_player:
			target.add_status(status_id, stacks)
			_add_log("%s 获得 %d 层【%s】" % [
				target.unit_name,
				stacks,
				GameEnums.status_name(status_id),
			])
			_emit_action_event({
				"type": "status",
				"status": status_id,
				"stacks": stacks,
				"target_idx": -1 if target.is_player else _find_enemy_index(target),
				"target_is_player": target.is_player,
				"action": "apply",
			})

	if not target.is_alive() and not target.is_player:
		_on_enemy_killed(target)


func _process_player_turn_end_statuses() -> void:
	if player == null or not player.is_alive():
		return
	var burn_stacks: int = player.get_status(GameEnums.Status.BURN)
	if burn_stacks > 0:
		var burn_lost: int = player.take_direct_damage(burn_stacks)
		player.dec_status(GameEnums.Status.BURN, 1)
		_add_log("【熔毁过热】我方回合末受到 %d 点过热伤害（剩余熔毁过热: %d）" % [
			burn_lost,
			player.get_status(GameEnums.Status.BURN),
		])
		_emit_action_event({
			"type": "burn_tick",
			"target_idx": -1,
			"target_is_player": true,
			"damage": burn_stacks,
			"hp_lost": burn_lost,
			"doubled": false,
		})
	# 认知错乱每回合不衰减，护甲破损/指令静默/信号幻觉各衰减 1 层
	player.dec_status(GameEnums.Status.SILENCE, 1)
	player.dec_status(GameEnums.Status.HALLUCINATION, 1)
	player.dec_status(GameEnums.Status.VULNERABLE, 1)


func _snapshot_enemy_bleed_at_turn_start() -> void:
	_enemy_had_bleed_at_turn_start = {}
	for enemy: CombatUnit in enemies:
		if enemy.is_alive() and enemy.get_status(GameEnums.Status.BLEED) > 0:
			_enemy_had_bleed_at_turn_start[enemy] = true


func _decay_enemy_bleed_after_player_turn() -> void:
	for enemy: CombatUnit in enemies:
		if enemy.is_alive() and _enemy_had_bleed_at_turn_start.has(enemy):
			enemy.dec_status(GameEnums.Status.BLEED, 1)
	_enemy_had_bleed_at_turn_start = {}


func _on_enemy_killed(enemy: CombatUnit) -> void:
	if enemy == null or enemy.death_processed:
		return
	enemy.death_processed = true
	var killed_idx: int = _find_enemy_index(enemy)
	var had_freeze: bool = enemy.get_status(GameEnums.Status.FREEZE) > 0
	var bleed_stacks: int = enemy.get_status(GameEnums.Status.BLEED)
	_add_log("%s 已被击毁！" % enemy.unit_name)

	# 模块【纳米回收爪】击毁回血
	if _has_relic("vampire_fang") and player != null and player.is_alive():
		var healed: int = player.heal(4)
		_add_log("模块【纳米回收爪】触发：恢复 %d 点生命（%d/%d）" % [healed, player.hp, player.max_hp])

	# 拆解协议（残骸零件回收）：击毁外壳裂解敌方时回 ceil(裂解*0.25) 血(上限12)、+1能量、抽 ceil(裂解*0.25) 指令(上限5)
	if has_engine("physical_power") and bleed_stacks > 0 and player != null and player.is_alive():
		var heal_amt: int = mini(12, int(ceil(float(bleed_stacks) * 0.25)))
		var draw_amt: int = mini(5, int(ceil(float(bleed_stacks) * 0.25)))
		var actual_healed: int = player.heal(heal_amt)
		energy += 1
		_draw_cards(draw_amt)
		_add_log("【拆解协议】零件回收（%d 层外壳裂解 %s）：回复 %d 生命、+1 能量、抽 %d 张指令！" % [
			bleed_stacks,
			enemy.unit_name,
			actual_healed,
			draw_amt,
		])
		_emit_action_event({
			"type": "engine_trigger",
			"engine_id": "physical_power",
			"element": GameEnums.Element.PHYSICAL,
			"text": "🩸 拆解收割：+%dHP +1⚡ +%d指令" % [actual_healed, draw_amt],
		})

	# 备份重启事件：非机骸敌方被击毁后立刻重启为【暴走机骸】继续战斗
	if battle_event == GameEnums.BattleEvent.CORRUPTION:
		if enemy.enemy_data != null and not enemy.enemy_data.is_zombie:
			var zombie_data: EnemyData = ContentDB.create_zombie_enemy()
			var zombie_unit: CombatUnit = CombatUnit.create_enemy(zombie_data)
			enemies.append(zombie_unit)
			var spawn_idx: int = enemies.size() - 1
			_add_log("【备份重启】%s 残骸被失控网络接管，重启为【%s】（HP %d）继续战斗！" % [
				enemy.unit_name,
				zombie_unit.unit_name,
				zombie_unit.max_hp,
			])
			_emit_action_event({
				"type": "corruption_spawn",
				"enemy_idx": spawn_idx,
				"enemy_name": zombie_unit.unit_name,
				"text": "⚠ 备份重启 → %s参战！" % zombie_unit.unit_name,
			})

	# 休眠协议（低温溢出协议）：停机冻结敌方被击毁时，将 1 层停机冻结转移给另一名存活敌方
	if has_engine("water_power") and had_freeze:
		var transfer_target: CombatUnit = _pick_freeze_transfer_target(enemy)
		if transfer_target != null:
			var to_idx: int = _find_enemy_index(transfer_target)
			_add_log("【休眠协议】%s 击毁，将 1 层【停机冻结】转移给 %s！" % [enemy.unit_name, transfer_target.unit_name])
			_emit_action_event({
				"type": "freeze_transfer",
				"from_idx": killed_idx,
				"to_idx": to_idx,
				"text": "❄ 停机协议转移！",
			})
			_emit_action_event({
				"type": "engine_trigger",
				"engine_id": "water_power",
				"element": GameEnums.Element.WATER,
				"text": "💧 休眠协议：停机转移 → %s" % transfer_target.unit_name,
			})
			_apply_freeze_to_enemy(transfer_target, 1, 1, true)


func _pick_freeze_transfer_target(killed_enemy: CombatUnit) -> CombatUnit:
	var fallback: CombatUnit = null
	for other: CombatUnit in enemies:
		if other == killed_enemy or not other.is_alive():
			continue
		if other.get_status(GameEnums.Status.FREEZE) == 0:
			return other
		if fallback == null:
			fallback = other
	return fallback


func _check_battle_end() -> bool:
	if phase == "VICTORY" or phase == "DEFEAT":
		return true

	if player == null or not player.is_alive():
		var was_window: bool = (phase == "ENEMY_ULT_WINDOW")
		phase = "DEFEAT"
		if was_window:
			ult_window_changed.emit(false, "")
		if _run_state != null:
			_run_state.player_hp = 0
		_add_log("=== 连接中断！生命体征归零 ===")
		state_changed.emit()
		battle_ended.emit(false)
		return true

	if not _has_alive_enemies():
		var was_window: bool = (phase == "ENEMY_ULT_WINDOW")
		phase = "VICTORY"
		if was_window:
			ult_window_changed.emit(false, "")
		if _run_state != null:
			_run_state.player_hp = player.hp
		_add_log("=== 威胁清除！剩余生命 %d/%d ===" % [player.hp, player.max_hp])
		state_changed.emit()
		battle_ended.emit(true)
		return true

	return false


func _add_ult_charge(amount: int, source_label: String) -> void:
	if amount <= 0:
		return
	var before: int = ult_charge
	ult_charge = mini(ult_max, ult_charge + amount)
	if ult_charge > before:
		_add_log("%s：中断充能 +%d（%d/%d）" % [source_label, ult_charge - before, ult_charge, ult_max])


func _draw_cards(count: int) -> void:
	for _i: int in range(count):
		if hand.size() >= HAND_LIMIT:
			_add_log("指令缓存已达上限（%d），无法继续抽牌" % HAND_LIMIT)
			break
		if draw_pile.is_empty():
			if discard_pile.is_empty():
				break
			for card: CardData in discard_pile:
				draw_pile.append(card)
			discard_pile.clear()
			draw_pile.shuffle()
			_add_log("待读序列已空，回收缓存重新洗牌（%d 条）" % draw_pile.size())
		var drawn: CardData = draw_pile.pop_back()
		hand.append(drawn)


func _discard_hand() -> void:
	for card: CardData in hand:
		discard_pile.append(card)
	hand.clear()


func _has_relic(relic_id: String) -> bool:
	return _run_state != null and _run_state.has_relic(relic_id)


func _has_active_core_relic(relic_id: String) -> bool:
	return _run_state != null and _run_state.has_active_core_relic(relic_id)


func _has_alive_enemies() -> bool:
	for enemy: CombatUnit in enemies:
		if enemy.is_alive():
			return true
	return false


func _get_alive_enemies() -> Array[CombatUnit]:
	var alive: Array[CombatUnit] = []
	for enemy: CombatUnit in enemies:
		if enemy.is_alive():
			alive.append(enemy)
	return alive


func _get_alive_enemy_indices() -> Array[int]:
	var indices: Array[int] = []
	for i: int in range(enemies.size()):
		if enemies[i].is_alive():
			indices.append(i)
	return indices


func _find_enemy_index(target: CombatUnit) -> int:
	for i: int in range(enemies.size()):
		if enemies[i] == target:
			return i
	return -1


func _resolve_valid_enemy_index(target_enemy_idx: int) -> int:
	if target_enemy_idx >= 0 and target_enemy_idx < enemies.size() and enemies[target_enemy_idx].is_alive():
		return target_enemy_idx
	for i: int in range(enemies.size()):
		if enemies[i].is_alive():
			return i
	return -1


func _build_ult_window_info() -> String:
	var parts: Array[String] = []
	for enemy: CombatUnit in enemies:
		if enemy.is_alive():
			parts.append("%s(%s)" % [enemy.unit_name, get_effective_intent_text(enemy)])
	return "敌方即将行动：%s" % "、".join(parts)


func _emit_action_event(evt: Dictionary) -> void:
	recent_events.append(evt)
	action_event.emit(evt)


func _add_log(msg: String) -> void:
	combat_log.append(msg)
	log_added.emit(msg)
