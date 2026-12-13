class_name CombatEngine
extends RefCounted

signal state_changed()
signal log_added(msg: String)
signal ult_window_changed(active: bool, info_text: String)
signal battle_ended(victory: bool)
signal action_event(evt: Dictionary)

const HAND_LIMIT: int = 10
const DRAW_PER_TURN: int = 5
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

var player: CombatUnit = null
var enemies: Array[CombatUnit] = []
var draw_pile: Array[CardData] = []
var hand: Array[CardData] = []
var discard_pile: Array[CardData] = []
var exhaust_pile: Array[CardData] = []

var energy: int = 3
var max_energy: int = 3
var ult_charge: int = 0
var ult_max: int = 5
var battle_event: int = GameEnums.BattleEvent.NONE
var encounter_title: String = ""
var turn_number: int = 0
var phase: String = "PLAYER_TURN"
var combat_log: Array[String] = []

# v2.0 属性引擎激活状态与结构化动画事件流
var active_engines: Dictionary = {}
var physical_bleed_counter: int = 0
var recent_events: Array[Dictionary] = []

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

	var p_hp: int = run_state.player_hp if run_state != null else 60
	var p_max_hp: int = run_state.player_max_hp if run_state != null else 60
	player = CombatUnit.create_player("行者", p_hp, p_max_hp)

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
		for card: CardData in active_deck:
			if card != null:
				draw_pile.append(card.duplicate_card())
	draw_pile.shuffle()

	max_energy = 3
	energy = max_energy
	ult_max = 5
	ult_charge = 0
	battle_event = int(encounter.get("event", GameEnums.BattleEvent.NONE))
	encounter_title = str(encounter.get("title", "战斗"))
	turn_number = 0
	phase = "PLAYER_TURN"

	_add_log("=== 战斗开始：%s ===" % encounter_title)
	var weaken_summary: String = str(encounter.get("weaken_summary", ""))
	if weaken_summary != "":
		_add_log(weaken_summary)
	if battle_event == GameEnums.BattleEvent.CORRUPTION:
		_add_log("【腐化事件】非僵尸敌人阵亡后将立刻生成腐化僵尸继续战斗！")

	_start_player_turn(false)
	_apply_battle_start_relics()
	_snapshot_enemy_bleed_at_turn_start()
	state_changed.emit()


func get_water_threshold() -> int:
	return CORE_RELIC_GAUGE_THRESHOLD if _has_relic("core_water") else DEFAULT_GAUGE_THRESHOLD


func get_fire_threshold() -> int:
	return CORE_RELIC_GAUGE_THRESHOLD if _has_relic("core_fire") else DEFAULT_GAUGE_THRESHOLD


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
		elem_label = "[%s]" % GameEnums.element_name(card.element)
	_add_log("玩家打出 %s【%s】（消耗 %d 能量）" % [elem_label, card.card_name, card.cost])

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

	# 0. 属性专属过牌/能力引擎卡激活
	if card.is_engine_card and card.engine_id != "":
		active_engines[card.engine_id] = true
		var eng_name: String = GameEnums.engine_name(card.engine_id)
		_add_log("激活专属引擎【%s】（%s）！" % [card.card_name, eng_name])
		_emit_action_event({
			"type": "engine_trigger",
			"engine_id": card.engine_id,
			"element": card.element,
			"title": eng_name,
			"text": "激活【%s】！" % card.card_name,
		})

	# 1. 获得护甲（受中毒影响）
	if card.block > 0:
		var blk: int = player.apply_poison_modifier(card.block)
		player.block += blk
		if blk < card.block:
			_add_log("玩家获得 %d 点护甲（中毒削弱 -%d%%，原 %d）" % [
				blk,
				player.get_poison_reduction_percent(),
				card.block,
			])
		else:
			_add_log("玩家获得 %d 点护甲（当前护甲 %d）" % [blk, player.block])
		if blk > 0:
			_emit_action_event({
				"type": "block",
				"target_idx": -1,
				"target_is_player": true,
				"amount": blk,
			})

	# 2. 获得能量
	if card.energy_gain > 0:
		energy += card.energy_gain
		_add_log("玩家获得 %d 点能量（当前能量 %d）" % [card.energy_gain, energy])

	# 3. 对自身施加状态
	var applied_any_status: bool = false
	if card.apply_status >= 0 and card.status_stacks > 0 and card.apply_to_self:
		player.add_status(card.apply_status, card.status_stacks)
		applied_any_status = true
		_add_log("玩家获得 %d 层【%s】" % [card.status_stacks, GameEnums.status_name(card.apply_status)])
		_emit_action_event({
			"type": "status",
			"status": card.apply_status,
			"stacks": card.status_stacks,
			"target_idx": -1,
			"target_is_player": true,
			"action": "apply",
		})

	# 4. 伤害、水/火计数与对敌方状态结算
	var is_elemental_attack: bool = (card.element != GameEnums.Element.NONE and (card.damage > 0 or card.element_gauge_add > 0))
	if card.target_all and has_enemy_effect:
		var alive_snapshot: Array[CombatUnit] = _get_alive_enemies()
		for target_unit: CombatUnit in alive_snapshot:
			if not target_unit.is_alive():
				continue
			if _resolve_card_effects_on_enemy(card, target_unit):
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
				_add_log("【幻觉】玩家视线恍惚，攻击随机锁定了 %s！" % enemies[actual_target_idx].unit_name)
			elif alive_indices.size() == 1:
				if randf() < 0.5:
					hallucination_deflected = true
					var base_self_dmg: int = player.apply_poison_modifier(card.damage)
					var self_dmg: int = mini(3, maxi(1, base_self_dmg / 2))
					var self_res: Dictionary = player.take_damage_detailed(self_dmg)
					var self_lost: int = int(self_res.get("hp_lost", 0))
					var self_blk: int = int(self_res.get("blocked", 0))
					_add_log("【幻觉】玩家攻击偏斜打空，反伤自身 %d 点伤害（扣血 %d）！" % [self_dmg, self_lost])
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
					_add_log("【幻觉】玩家强行稳住视线，攻击仍命中 %s！" % enemies[actual_target_idx].unit_name)

		if not hallucination_deflected:
			var target_unit: CombatUnit = enemies[actual_target_idx]
			if _resolve_card_effects_on_enemy(card, target_unit):
				applied_any_status = true

	# 5. 职业大招充能（属性攻击/计数或施加异常 +1；元素共鸣核遗物每回合首张属性牌额外 +1）
	if is_elemental_attack or applied_any_status:
		_add_ult_charge(1, "属性/异常联动")
	if _has_relic("element_core") and not _element_core_used_this_turn:
		if card.element != GameEnums.Element.NONE:
			_element_core_used_this_turn = true
			_add_ult_charge(1, "遗物【元素共鸣核】")

	# 6. 卡牌去向：能力引擎卡/消耗卡移出循环，其余入弃牌堆
	if card.is_engine_card or card.card_type == GameEnums.CardType.POWER:
		exhaust_pile.append(card)
	elif card.exhaust:
		exhaust_pile.append(card)
		_add_log("【%s】已消耗移除本场战斗" % card.card_name)
	else:
		discard_pile.append(card)

	# 7. 检查胜负
	if _check_battle_end():
		return true

	# 8. 卡牌自带抽牌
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

	var mode_tag: String = "（回合外反制！）" if was_ult_window else ""
	var bleed_tag: String = "（流血 +%d）" % bleed_bonus if bleed_bonus > 0 else ""
	_add_log("⚡ 释放职业大招【凛冬裁决】%s！获得 %d 点护甲，对 %s 造成 %d 点水属性伤害%s（扣血 %d）" % [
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

	_discard_hand()
	_process_player_turn_end_statuses()
	if _check_battle_end():
		return

	_decay_enemy_bleed_after_player_turn()

	if _has_alive_enemies() and ult_charge >= ult_max:
		phase = "ENEMY_ULT_WINDOW"
		var info_text: String = _build_ult_window_info()
		_add_log("⚡ 回合外反制窗口开启！%s" % info_text)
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
	_add_log("--- 敌方回合开始（第 %d 回合）---" % turn_number)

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
			_add_log("【冻结】%s 处于冻结状态，跳过本回合行动！（剩余冻结: %d）" % [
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
				"text": "❄ 冻结跳过!",
			})
		else:
			_execute_enemy_intent(enemy)
			if _check_battle_end():
				return

		enemy.advance_intent()

		# 敌方回合末燃烧 DoT（受火能力 ×2 与火过牌 0.5 转甲影响）
		if enemy.is_alive() and enemy.get_status(GameEnums.Status.BURN) > 0:
			var burn_stacks: int = enemy.get_status(GameEnums.Status.BURN)
			var doubled: bool = has_engine("fire_power")
			var burn_dmg: int = burn_stacks * (2 if doubled else 1)
			var burn_lost: int = enemy.take_direct_damage(burn_dmg)
			enemy.dec_status(GameEnums.Status.BURN, 1)

			var mult_note: String = "（火能力 ×2）" if doubled else ""
			_add_log("【燃烧】%s 受到 %d 点灼烧伤害%s（剩余燃烧: %d）" % [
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
					"text": "🔥 火能力触发：燃烧伤害 ×2 (-%d)" % burn_dmg,
				})

			# 火过牌：敌人受到燃烧伤害时，玩家获得 burn_dmg * 0.5 护甲
			if has_engine("fire_draw") and player.is_alive():
				var gained_blk: int = maxi(1, int(floor(float(burn_dmg) * 0.5)))
				player.block += gained_blk
				_burn_block_earned_this_enemy_turn += gained_blk
				_add_log("【火过牌】敌人受燃烧伤害 %d，玩家获得 %d 点护甲（当前护甲 %d）" % [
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
					"text": "🔥 火过牌触发：燃烧转甲 +%d🛡" % gained_blk,
				})

			if not enemy.is_alive():
				_on_enemy_killed(enemy)
			if _check_battle_end():
				return

		# 敌方回合末衰减常规控制状态（v2.0 中毒每回合不衰减！）
		if enemy.is_alive():
			enemy.dec_status(GameEnums.Status.SILENCE, 1)
			enemy.dec_status(GameEnums.Status.HALLUCINATION, 1)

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
		return "已阵亡"
	if enemy.get_status(GameEnums.Status.FREEZE) > 0:
		return "【冻结】下回合跳过"
	var intent: Dictionary = enemy.current_intent
	if intent.is_empty():
		return "待机"
	var intent_type: int = int(intent.get("type", GameEnums.EnemyIntentType.ATTACK))
	if enemy.get_status(GameEnums.Status.SILENCE) > 0 and intent_type != GameEnums.EnemyIntentType.ATTACK:
		var silenced_dmg: int = _calc_enemy_attack_damage_against_player(enemy, SILENCED_ENEMY_ATTACK_DAMAGE)
		return "【沉默】基础攻击 %d" % silenced_dmg
	var label: String = str(intent.get("label", "行动"))
	var poison_stacks: int = enemy.get_status(GameEnums.Status.POISON)
	if poison_stacks > 0:
		var pct: int = enemy.get_poison_reduction_percent()
		if intent_type == GameEnums.EnemyIntentType.ATTACK and has_engine("wood_power"):
			return "%s（中毒-%d%%×木能-50%%）" % [label, pct]
		return "%s（中毒-%d%%）" % [label, pct]
	return label


func _start_player_turn(emit_update: bool) -> void:
	turn_number += 1
	phase = "PLAYER_TURN"

	# 保留本轮敌方回合由【火过牌】燃烧转化的剩余护甲，其余上回合常规护甲清零
	var carry_block: int = mini(player.block, _burn_block_earned_this_enemy_turn)
	player.clear_block()
	player.block = carry_block
	_burn_block_earned_this_enemy_turn = 0

	energy = max_energy
	_element_core_used_this_turn = false
	_snapshot_enemy_bleed_at_turn_start()

	# 玩家回合开始被冻结：消耗1层冻结并自动跳过本回合，防止死锁
	if player.get_status(GameEnums.Status.FREEZE) > 0:
		player.dec_status(GameEnums.Status.FREEZE, 1)
		_reset_enemies_frozen_cycle_flag()
		_add_log("【冻结】第 %d 回合：玩家被冻结，跳过本回合行动！（剩余冻结: %d）" % [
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
			"text": "❄ 玩家冻结跳过!",
		})
		_process_player_turn_end_statuses()
		if _check_battle_end():
			return
		_decay_enemy_bleed_after_player_turn()
		_consecutive_frozen_skips += 1
		if _consecutive_frozen_skips <= MAX_CONSECUTIVE_FROZEN_SKIPS:
			proceed_enemy_turn()
			return
		_add_log("玩家挣脱连续冻结限制，恢复行动！")

	_consecutive_frozen_skips = 0
	# 注意：回合开始不清空手牌，确保敌方回合【火过牌】抽到的手牌得以保留
	_add_log("--- 第 %d 回合：玩家回合（能量 %d/%d）---" % [turn_number, energy, max_energy])
	_draw_cards(DRAW_PER_TURN)

	# 水过牌：下回合开始时，场上每有 1 名当前仍冻结或本轮刚解除冻结的存活敌人，额外抽 2 张卡
	if turn_number > 1 and has_engine("water_draw"):
		var frozen_cnt: int = 0
		for enemy: CombatUnit in enemies:
			if enemy.is_alive() and (enemy.get_status(GameEnums.Status.FREEZE) > 0 or enemy.was_frozen_this_cycle):
				frozen_cnt += 1
		if frozen_cnt > 0:
			var extra_draw: int = frozen_cnt * 2
			_draw_cards(extra_draw)
			_add_log("【水过牌】场上 %d 名冻结/刚解冻敌人，额外抽 %d 张卡！" % [frozen_cnt, extra_draw])
			_emit_action_event({
				"type": "engine_trigger",
				"engine_id": "water_draw",
				"element": GameEnums.Element.WATER,
				"text": "💧 水过牌触发：冻结计数抽 +%d 卡" % extra_draw,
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
		_add_log("遗物【铁壳护符】触发：开局获得 6 点护甲")
		_emit_action_event({
			"type": "block",
			"target_idx": -1,
			"target_is_player": true,
			"amount": 6,
		})
	if _has_relic("serrated_edge"):
		_add_log("遗物【锯齿刃】触发：全体敌人获得流血")
		for enemy: CombatUnit in enemies:
			if enemy.is_alive():
				_apply_bleed_to_enemy(enemy, 2)
	if _has_relic("frost_lantern"):
		_add_ult_charge(2, "遗物【霜魂提灯】")


func _resolve_card_effects_on_enemy(card: CardData, target: CombatUnit) -> bool:
	var applied_status: bool = false
	var target_had_high_poison: bool = target.get_status(GameEnums.Status.POISON) > 10
	var did_deal_damage: bool = false

	# 多段伤害与水/火每段计数结算
	if card.damage > 0:
		var hits: int = maxi(1, card.hit_count)
		for hit_idx: int in range(hits):
			if not target.is_alive():
				break
			did_deal_damage = true
			_deal_player_card_hit_to_enemy(card, target, hit_idx, hits)
			if target.is_alive() and card.element_gauge_add > 0:
				if card.element == GameEnums.Element.WATER or card.element == GameEnums.Element.FIRE:
					_add_element_gauge(target, card.element, card.element_gauge_add, 0)
					applied_status = true
	elif card.element_gauge_add > 0 and target.is_alive():
		if card.element == GameEnums.Element.WATER or card.element == GameEnums.Element.FIRE:
			_add_element_gauge(target, card.element, card.element_gauge_add, 0)
			applied_status = true

	# 木过牌：攻击中毒层数 > 10 的敌人时，每张攻击牌命中该目标抽 1 张卡
	if did_deal_damage and target_had_high_poison and has_engine("wood_draw"):
		_draw_cards(1)
		_add_log("【木过牌】攻击中毒 >10 层的 %s，抽 1 张卡！" % target.unit_name)
		_emit_action_event({
			"type": "engine_trigger",
			"engine_id": "wood_draw",
			"element": GameEnums.Element.WOOD,
			"text": "🌿 木过牌触发：+1卡",
		})

	# 卡牌直接附着异常状态
	if card.apply_status >= 0 and card.status_stacks > 0 and not card.apply_to_self:
		if target.is_alive():
			_apply_status_to_enemy(target, card.apply_status, card.status_stacks, 0)
		applied_status = true

	# 木能力：我方所有攻击牌额外施加 1 层中毒
	if did_deal_damage and has_engine("wood_power") and target.is_alive():
		_apply_poison_to_enemy(target, 1)
		_emit_action_event({
			"type": "engine_trigger",
			"engine_id": "wood_power",
			"element": GameEnums.Element.WOOD,
			"text": "🌿 木能力触发：攻击附带中毒",
		})
		applied_status = true

	return applied_status


func _deal_player_card_hit_to_enemy(card: CardData, target: CombatUnit, hit_idx: int, total_hits: int) -> void:
	var base_dmg: int = card.damage
	var notes: Array[String] = []

	var target_poison: int = target.get_status(GameEnums.Status.POISON)
	if card.poison_scale_per_stack > 0 and target_poison > 0:
		var poison_bonus: int = target_poison * card.poison_scale_per_stack
		base_dmg += poison_bonus
		notes.append("毒层核爆 +%d" % poison_bonus)

	if card.synergy_status >= 0 and card.synergy_bonus_damage > 0:
		if target.get_status(card.synergy_status) > 0:
			base_dmg += card.synergy_bonus_damage
			notes.append("触发【%s】联动 +%d" % [GameEnums.status_name(card.synergy_status), card.synergy_bonus_damage])

	var after_poison: int = player.apply_poison_modifier(base_dmg)
	if after_poison < base_dmg:
		notes.append("中毒 -%d%%" % player.get_poison_reduction_percent())

	var final_outgoing: int = after_poison
	if has_engine("wood_power") and target_poison > 0 and final_outgoing > 0:
		var boosted: int = int(floor(float(final_outgoing) * (1.0 + float(target_poison) * 0.05)))
		if boosted > final_outgoing:
			notes.append("木能力 +%d%%" % (target_poison * 5))
			final_outgoing = boosted

	var dmg_res: Dictionary = target.take_damage_detailed(final_outgoing)
	var total_incoming: int = int(dmg_res.get("total", final_outgoing))
	var bleed_bonus: int = int(dmg_res.get("bleed_bonus", 0))
	var hp_lost: int = int(dmg_res.get("hp_lost", 0))
	var blocked: int = int(dmg_res.get("blocked", 0))
	var is_big_hit: bool = (total_incoming >= 15 or hp_lost >= 15)

	if bleed_bonus > 0:
		notes.append("目标流血 +%d" % bleed_bonus)

	var hit_tag: String = "（第%d/%d段）" % [hit_idx + 1, total_hits] if total_hits > 1 else ""
	var note_str: String = "（%s）" % "，".join(notes) if not notes.is_empty() else ""
	_add_log("对 %s 造成 %d 点伤害%s%s（扣血 %d，剩余护甲 %d，HP %d/%d）" % [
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
				_add_log("【水计数满】%s 水计数达 %d，触发 %d 层【冻结】！（溢出保留 %d/%d）" % [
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
			_add_log("%s 水计数 +%d（%d/%d）" % [enemy.unit_name, delta, enemy.water_gauge, threshold])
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
		var threshold: int = get_fire_threshold()
		enemy.fire_gauge += delta
		if enemy.fire_gauge >= threshold:
			while enemy.fire_gauge >= threshold and enemy.is_alive():
				enemy.fire_gauge -= threshold
				_add_log("【火计数满】%s 火计数达 %d，触发 %d 层【燃烧】！（溢出保留 %d/%d）" % [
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
					"delta": delta,
					"current": enemy.fire_gauge,
					"threshold": threshold,
					"triggered": true,
				})
				_apply_burn_to_enemy(enemy, FIRE_GAUGE_BURN_STACKS)
		else:
			_add_log("%s 火计数 +%d（%d/%d）" % [enemy.unit_name, delta, enemy.fire_gauge, threshold])
			_emit_action_event({
				"type": "gauge",
				"element": GameEnums.Element.FIRE,
				"target_idx": enemy_idx,
				"delta": delta,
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
			_add_log("%s 获得 %d 层【%s】" % [
				enemy.unit_name,
				stacks,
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
	_add_log("%s 获得 %d 层【冻结】" % [enemy.unit_name, stacks])
	_emit_action_event({
		"type": "status",
		"status": GameEnums.Status.FREEZE,
		"stacks": stacks,
		"target_idx": enemy_idx,
		"target_is_player": false,
		"action": "apply",
	})

	# 水过牌：每有 1 个敌人进入冻结状态（含冻结转移），立刻抽 1 张卡并回复 1 点能量
	if has_engine("water_draw") and (not was_already_frozen or from_transfer):
		energy += 1
		_draw_cards(1)
		_add_log("【水过牌】%s 进入冻结：抽 1 张卡并回复 1 点能量（当前能量 %d）！" % [enemy.unit_name, energy])
		_emit_action_event({
			"type": "engine_trigger",
			"engine_id": "water_draw",
			"element": GameEnums.Element.WATER,
			"text": "💧 水过牌触发：+1卡 +1⚡",
		})

	# 水能力：敌人被冻结时，周围其他存活敌人 +1 水计数（含防无限递归深度限制）
	if has_engine("water_power") and trigger_depth < MAX_GAUGE_RECURSION_DEPTH and (not was_already_frozen or from_transfer):
		var splash_targets: Array[CombatUnit] = []
		var splash_indices: Array[int] = []
		for i: int in range(enemies.size()):
			var other: CombatUnit = enemies[i]
			if other != enemy and other.is_alive():
				splash_targets.append(other)
				splash_indices.append(i)
		if not splash_targets.is_empty():
			_add_log("【水能力】%s 冻结引发寒气扩散，周围 %d 名敌人 +1 水计数！" % [enemy.unit_name, splash_targets.size()])
			_emit_action_event({
				"type": "water_splash",
				"source_idx": enemy_idx,
				"target_indices": splash_indices,
				"delta": 1,
				"text": "💧 寒气扩散 +1",
			})
			_emit_action_event({
				"type": "engine_trigger",
				"engine_id": "water_power",
				"element": GameEnums.Element.WATER,
				"text": "💧 水能力触发：周围敌人 +1 水计数",
			})
			for other: CombatUnit in splash_targets:
				if other.is_alive():
					_add_element_gauge(other, GameEnums.Element.WATER, 1, trigger_depth + 1)


func _apply_burn_to_enemy(enemy: CombatUnit, stacks: int) -> void:
	if enemy == null or not enemy.is_alive() or stacks <= 0:
		return
	enemy.add_status(GameEnums.Status.BURN, stacks)
	_add_log("%s 获得 %d 层【燃烧】" % [enemy.unit_name, stacks])
	_emit_action_event({
		"type": "status",
		"status": GameEnums.Status.BURN,
		"stacks": stacks,
		"target_idx": _find_enemy_index(enemy),
		"target_is_player": false,
		"action": "apply",
	})
	# 火能力：每次附加燃烧时玩家获得 +1 能量
	if has_engine("fire_power"):
		energy += 1
		_add_log("【火能力】附加燃烧触发：获得 +1 能量（当前能量 %d）！" % energy)
		_emit_action_event({
			"type": "engine_trigger",
			"engine_id": "fire_power",
			"element": GameEnums.Element.FIRE,
			"text": "🔥 火能力触发：+1⚡",
		})


func _apply_poison_to_enemy(enemy: CombatUnit, base_stacks: int) -> void:
	if enemy == null or not enemy.is_alive() or base_stacks <= 0:
		return
	var bonus: int = 1 if _has_relic("core_wood") else 0
	var total_stacks: int = base_stacks + bonus
	enemy.add_status(GameEnums.Status.POISON, total_stacks)
	var relic_note: String = "（木核 +1）" if bonus > 0 else ""
	_add_log("%s 获得 %d 层【中毒】%s（当前 %d 层，攻防 -%d%%）" % [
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
	var bonus: int = 1 if _has_relic("core_physical") else 0
	var total_stacks: int = base_stacks + bonus
	enemy.add_status(GameEnums.Status.BLEED, total_stacks)
	var relic_note: String = "（物理核 +1）" if bonus > 0 else ""
	_add_log("%s 获得 %d 层【流血】%s（当前 %d 层）" % [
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

	# 物理过牌：每累计施加 4 层流血，抽 1 张卡（保留余数）
	if has_engine("physical_draw"):
		physical_bleed_counter += total_stacks
		var draws: int = physical_bleed_counter / 4
		physical_bleed_counter = physical_bleed_counter % 4
		if draws > 0:
			_draw_cards(draws)
			_add_log("【物理过牌】累计施加流血达标，抽 %d 张卡（余数 %d/4）！" % [draws, physical_bleed_counter])
			_emit_action_event({
				"type": "engine_trigger",
				"engine_id": "physical_draw",
				"element": GameEnums.Element.PHYSICAL,
				"text": "🩸 物理过牌触发：+%d 卡" % draws,
			})


func _calc_enemy_attack_damage_against_player(enemy: CombatUnit, raw_value: int) -> int:
	if raw_value <= 0:
		return 0
	var poison_stacks: int = enemy.get_status(GameEnums.Status.POISON)
	if poison_stacks > 0 and has_engine("wood_power"):
		return maxi(1, int(floor(float(raw_value) * enemy.get_poison_factor() * 0.5)))
	return enemy.apply_poison_modifier(raw_value)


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

	# 敌方沉默：非攻击意图强制转为低伤基础攻击（5伤）
	if enemy.get_status(GameEnums.Status.SILENCE) > 0 and intent_type != GameEnums.EnemyIntentType.ATTACK:
		_add_log("【沉默】%s 无法执行【%s】，强制转为 %d 点基础攻击！" % [
			enemy.unit_name,
			label,
			SILENCED_ENEMY_ATTACK_DAMAGE,
		])
		intent_type = GameEnums.EnemyIntentType.ATTACK
		value = SILENCED_ENEMY_ATTACK_DAMAGE
		status_id = -1
		stacks = 0
		label = "沉默基础攻击"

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
			var poison_note: String = "（中毒 -%d%%）" % enemy.get_poison_reduction_percent() if blk < value else ""
			enemy.block += blk
			_add_log("%s 使用【%s】%s，获得 %d 点护甲（当前护甲 %d）" % [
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
			_add_log("%s 使用【%s】强化自身" % [enemy.unit_name, label])

		GameEnums.EnemyIntentType.DEBUFF:
			if status_id >= 0 and stacks > 0:
				player.add_status(status_id, stacks)
				_add_log("%s 使用【%s】，对玩家施加 %d 层【%s】！" % [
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
				_add_log("%s 使用【%s】" % [enemy.unit_name, label])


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
			_add_log("【幻觉】%s 陷入幻觉胡乱攻击，仍锁定了玩家！" % attacker.unit_name)
			_apply_enemy_attack_to_target(attacker, player, raw_value, status_id, stacks, label)
		else:
			_add_log("【幻觉】%s 陷入幻觉，转而攻击同伴 %s！" % [attacker.unit_name, chosen.unit_name])
			_apply_enemy_attack_to_target(attacker, chosen, raw_value, status_id, stacks, label)
	else:
		if randf() < 0.5:
			var poisoned_val: int = attacker.apply_poison_modifier(raw_value)
			var self_dmg: int = maxi(1, poisoned_val / 2)
			var self_res: Dictionary = attacker.take_damage_detailed(self_dmg)
			var hp_lost: int = int(self_res.get("hp_lost", 0))
			var blk: int = int(self_res.get("blocked", 0))
			_add_log("【幻觉】%s 攻击偏斜打空，误伤自身 %d 点伤害（扣血 %d）！" % [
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
			_add_log("【幻觉】%s 在幻觉中胡乱挥击，仍命中了玩家！" % attacker.unit_name)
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
			mod_notes.append("中毒 -%d%%" % attacker.get_poison_reduction_percent())
			if has_engine("wood_power"):
				mod_notes.append("木能力 ×50%%")
				wood_power_triggered = true
	else:
		dmg = attacker.apply_poison_modifier(raw_value)
		if dmg < raw_value:
			mod_notes.append("中毒 -%d%%" % attacker.get_poison_reduction_percent())

	var dmg_res: Dictionary = target.take_damage_detailed(dmg)
	var total_incoming: int = int(dmg_res.get("total", dmg))
	var bleed_bonus: int = int(dmg_res.get("bleed_bonus", 0))
	var hp_lost: int = int(dmg_res.get("hp_lost", 0))
	var blocked: int = int(dmg_res.get("blocked", 0))
	if bleed_bonus > 0:
		mod_notes.append("流血 +%d" % bleed_bonus)

	var note_str: String = "（%s）" % "，".join(mod_notes) if not mod_notes.is_empty() else ""
	_add_log("%s 使用【%s】攻击 %s %d 点%s（扣血 %d，剩余护甲 %d）" % [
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
			"text": "🌿 木能力触发：中毒敌伤害 -50%",
		})

	_emit_action_event({
		"type": "damage",
		"target_idx": -1 if target.is_player else _find_enemy_index(target),
		"target_is_player": target.is_player,
		"amount": hp_lost,
		"total_damage": total_incoming,
		"blocked": blocked,
		"full_blocked": (hp_lost <= 0 and blocked > 0),
		"element": GameEnums.Element.NONE,
		"is_big_hit": total_incoming >= 15,
	})

	# 火过牌：被处于燃烧状态的敌人攻击时，立刻抽 1 张卡加入手牌（下回合开始不清空手牌）
	if target.is_player and target.is_alive() and attacker.get_status(GameEnums.Status.BURN) > 0 and has_engine("fire_draw"):
		_draw_cards(1)
		_add_log("【火过牌】被燃烧中的 %s 攻击，立刻抽 1 张卡保留至下回合！" % attacker.unit_name)
		_emit_action_event({
			"type": "engine_trigger",
			"engine_id": "fire_draw",
			"element": GameEnums.Element.FIRE,
			"text": "🔥 火过牌触发：受击抽 +1 卡",
		})

	if status_id >= 0 and stacks > 0 and target.is_alive():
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
		_add_log("【燃烧】玩家回合末受到 %d 点灼烧伤害（剩余燃烧: %d）" % [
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
	# v2.0 中毒每回合不衰减，仅衰减沉默与幻觉
	player.dec_status(GameEnums.Status.SILENCE, 1)
	player.dec_status(GameEnums.Status.HALLUCINATION, 1)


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
	_add_log("%s 阵亡！" % enemy.unit_name)

	# 遗物【噬血之牙】击杀回血
	if _has_relic("vampire_fang") and player != null and player.is_alive():
		var healed: int = player.heal(4)
		_add_log("遗物【噬血之牙】触发：恢复 %d 点生命（%d/%d）" % [healed, player.hp, player.max_hp])

	# 物理能力：击杀带有流血的敌人时，回 ceil(流血*0.25) 血(上限12)、+1能量、抽 ceil(流血*0.25) 卡(上限5)
	if has_engine("physical_power") and bleed_stacks > 0 and player != null and player.is_alive():
		var heal_amt: int = mini(12, int(ceil(float(bleed_stacks) * 0.25)))
		var draw_amt: int = mini(5, int(ceil(float(bleed_stacks) * 0.25)))
		var actual_healed: int = player.heal(heal_amt)
		energy += 1
		_draw_cards(draw_amt)
		_add_log("【物理能力】收割 %d 层流血的 %s：回复 %d 生命、+1 能量、抽 %d 张卡！" % [
			bleed_stacks,
			enemy.unit_name,
			actual_healed,
			draw_amt,
		])
		_emit_action_event({
			"type": "engine_trigger",
			"engine_id": "physical_power",
			"element": GameEnums.Element.PHYSICAL,
			"text": "🩸 物理收割：+%dHP +1⚡ +%d卡" % [actual_healed, draw_amt],
		})

	# 腐化事件：非僵尸敌人阵亡立刻生成腐化僵尸
	if battle_event == GameEnums.BattleEvent.CORRUPTION:
		if enemy.enemy_data != null and not enemy.enemy_data.is_zombie:
			var zombie_data: EnemyData = ContentDB.create_zombie_enemy()
			var zombie_unit: CombatUnit = CombatUnit.create_enemy(zombie_data)
			enemies.append(zombie_unit)
			var spawn_idx: int = enemies.size() - 1
			_add_log("【腐化事件】%s 阵亡后尸骸异变，生成【%s】（HP %d）继续战斗！" % [
				enemy.unit_name,
				zombie_unit.unit_name,
				zombie_unit.max_hp,
			])
			_emit_action_event({
				"type": "corruption_spawn",
				"enemy_idx": spawn_idx,
				"enemy_name": zombie_unit.unit_name,
				"text": "☠ 腐化异变 → %s参战！" % zombie_unit.unit_name,
			})

	# 水能力：被冻结的敌人被击杀时，将 1 层冻结转移给另一名存活敌人（优先选未冻结敌人）
	if has_engine("water_power") and had_freeze:
		var transfer_target: CombatUnit = _pick_freeze_transfer_target(enemy)
		if transfer_target != null:
			var to_idx: int = _find_enemy_index(transfer_target)
			_add_log("【水能力】%s 阵亡，将 1 层【冻结】转移给 %s！" % [enemy.unit_name, transfer_target.unit_name])
			_emit_action_event({
				"type": "freeze_transfer",
				"from_idx": killed_idx,
				"to_idx": to_idx,
				"text": "❄ 冻结转移！",
			})
			_emit_action_event({
				"type": "engine_trigger",
				"engine_id": "water_power",
				"element": GameEnums.Element.WATER,
				"text": "💧 水能力触发：冻结转移 → %s" % transfer_target.unit_name,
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
		_add_log("=== 战败！玩家生命归零 ===")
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
		_add_log("=== 战斗胜利！剩余生命 %d/%d ===" % [player.hp, player.max_hp])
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
		_add_log("%s：大招充能 +%d（%d/%d）" % [source_label, ult_charge - before, ult_charge, ult_max])


func _draw_cards(count: int) -> void:
	for _i: int in range(count):
		if hand.size() >= HAND_LIMIT:
			_add_log("手牌已达上限（%d），无法继续抽牌" % HAND_LIMIT)
			break
		if draw_pile.is_empty():
			if discard_pile.is_empty():
				break
			for card: CardData in discard_pile:
				draw_pile.append(card)
			discard_pile.clear()
			draw_pile.shuffle()
			_add_log("抽牌堆已空，将弃牌堆洗入抽牌堆（%d 张）" % draw_pile.size())
		var drawn: CardData = draw_pile.pop_back()
		hand.append(drawn)


func _discard_hand() -> void:
	for card: CardData in hand:
		discard_pile.append(card)
	hand.clear()


func _has_relic(relic_id: String) -> bool:
	return _run_state != null and _run_state.has_relic(relic_id)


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
