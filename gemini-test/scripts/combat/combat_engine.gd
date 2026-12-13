class_name CombatEngine
extends RefCounted

signal state_changed()
signal log_added(msg: String)
signal ult_window_changed(active: bool, info_text: String)
signal battle_ended(victory: bool)

const HAND_LIMIT: int = 10
const DRAW_PER_TURN: int = 5
const SILENCED_ENEMY_ATTACK_DAMAGE: int = 5
const ULT_BLOCK_GAIN: int = 12
const ULT_WATER_DAMAGE: int = 10
const ULT_FREEZE_STACKS: int = 1
const MAX_CONSECUTIVE_FROZEN_SKIPS: int = 5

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

var _run_state: RunState = null
var _element_core_used_this_turn: bool = false
var _enemy_had_bleed_at_turn_start: Dictionary = {}
var _consecutive_frozen_skips: int = 0


func start_battle(run_state: RunState, encounter: Dictionary) -> void:
	_run_state = run_state
	_element_core_used_this_turn = false
	_enemy_had_bleed_at_turn_start = {}
	_consecutive_frozen_skips = 0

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
		for card: CardData in run_state.deck:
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
	var needs_enemy_target: bool = (
		not card.target_all
		and (card.damage > 0 or (card.apply_status >= 0 and card.status_stacks > 0 and not card.apply_to_self))
	)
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

	# 1. 获得护甲（受中毒影响）
	if card.block > 0:
		var blk: int = player.apply_poison_modifier(card.block)
		player.block += blk
		if blk < card.block:
			_add_log("玩家获得 %d 点护甲（中毒削弱 -25%%，原 %d）" % [blk, card.block])
		else:
			_add_log("玩家获得 %d 点护甲（当前护甲 %d）" % [blk, player.block])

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

	# 4. 伤害与对敌方状态结算
	var is_elemental_attack: bool = (card.element != GameEnums.Element.NONE and card.damage > 0)
	if card.target_all:
		var alive_snapshot: Array[CombatUnit] = _get_alive_enemies()
		for target_unit: CombatUnit in alive_snapshot:
			if not target_unit.is_alive():
				continue
			if card.damage > 0:
				_deal_player_card_damage_to_enemy(card, target_unit)
			if card.apply_status >= 0 and card.status_stacks > 0 and not card.apply_to_self:
				if target_unit.is_alive():
					target_unit.add_status(card.apply_status, card.status_stacks)
					_add_log("%s 获得 %d 层【%s】" % [
						target_unit.unit_name,
						card.status_stacks,
						GameEnums.status_name(card.apply_status),
					])
				applied_any_status = true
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
					var self_lost: int = player.take_damage(self_dmg)
					_add_log("【幻觉】玩家攻击偏斜打空，反伤自身 %d 点伤害（扣血 %d）！" % [self_dmg, self_lost])
				else:
					_add_log("【幻觉】玩家强行稳住视线，攻击仍命中 %s！" % enemies[actual_target_idx].unit_name)

		if not hallucination_deflected:
			var target_unit: CombatUnit = enemies[actual_target_idx]
			if card.damage > 0:
				_deal_player_card_damage_to_enemy(card, target_unit)
			if card.apply_status >= 0 and card.status_stacks > 0 and not card.apply_to_self:
				if target_unit.is_alive():
					target_unit.add_status(card.apply_status, card.status_stacks)
					_add_log("%s 获得 %d 层【%s】" % [
						target_unit.unit_name,
						card.status_stacks,
						GameEnums.status_name(card.apply_status),
					])
				applied_any_status = true

	# 5. 职业大招充能（属性攻击或施加异常 +1；元素共鸣核遗物每回合首张属性牌额外 +1）
	if is_elemental_attack or applied_any_status:
		_add_ult_charge(1, "属性/异常联动")
	if _run_state != null and _run_state.has_relic("element_core") and not _element_core_used_this_turn:
		if card.element != GameEnums.Element.NONE:
			_element_core_used_this_turn = true
			_add_ult_charge(1, "遗物【元素共鸣核】")

	# 6. 卡牌进入消耗堆或弃牌堆
	if card.exhaust:
		exhaust_pile.append(card)
		_add_log("【%s】已消耗移除本场战斗" % card.card_name)
	else:
		discard_pile.append(card)

	# 7. 检查胜负
	if _check_battle_end():
		return true

	# 8. 抽牌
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

	var total_incoming: int = target.get_incoming_damage(ULT_WATER_DAMAGE)
	var bleed_bonus: int = target.get_bleed_bonus_damage()
	var hp_lost: int = target.take_damage(ULT_WATER_DAMAGE)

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
		target.add_status(GameEnums.Status.FREEZE, ULT_FREEZE_STACKS)
		_add_log("⚡ %s 被施加 %d 层【冻结】！" % [target.unit_name, ULT_FREEZE_STACKS])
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
	_add_log("--- 敌方回合开始（第 %d 回合）---" % turn_number)

	var player_had_bleed_before: bool = player.get_status(GameEnums.Status.BLEED) > 0
	var acting_enemies: Array[CombatUnit] = enemies.duplicate()

	for enemy: CombatUnit in acting_enemies:
		if not enemy.is_alive():
			continue
		if phase == "VICTORY" or phase == "DEFEAT":
			break

		enemy.clear_block()

		if enemy.get_status(GameEnums.Status.FREEZE) > 0:
			enemy.dec_status(GameEnums.Status.FREEZE, 1)
			_add_log("【冻结】%s 处于冻结状态，跳过本回合行动！（剩余冻结: %d）" % [
				enemy.unit_name,
				enemy.get_status(GameEnums.Status.FREEZE),
			])
		else:
			_execute_enemy_intent(enemy)
			if _check_battle_end():
				return

		enemy.advance_intent()

		# 敌方回合末燃烧 DoT
		if enemy.is_alive() and enemy.get_status(GameEnums.Status.BURN) > 0:
			var burn_stacks: int = enemy.get_status(GameEnums.Status.BURN)
			var burn_lost: int = enemy.take_direct_damage(burn_stacks)
			enemy.dec_status(GameEnums.Status.BURN, 1)
			_add_log("【燃烧】%s 受到 %d 点灼烧伤害（剩余燃烧: %d）" % [
				enemy.unit_name,
				burn_lost,
				enemy.get_status(GameEnums.Status.BURN),
			])
			if not enemy.is_alive():
				_on_enemy_killed(enemy)
			if _check_battle_end():
				return

		# 敌方回合末衰减常规状态
		if enemy.is_alive():
			enemy.dec_status(GameEnums.Status.SILENCE, 1)
			enemy.dec_status(GameEnums.Status.HALLUCINATION, 1)
			enemy.dec_status(GameEnums.Status.POISON, 1)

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
		var silenced_dmg: int = enemy.apply_poison_modifier(SILENCED_ENEMY_ATTACK_DAMAGE)
		return "【沉默】基础攻击 %d" % silenced_dmg
	var label: String = str(intent.get("label", "行动"))
	if enemy.get_status(GameEnums.Status.POISON) > 0:
		return "%s（中毒-25%%）" % label
	return label


func _start_player_turn(emit_update: bool) -> void:
	turn_number += 1
	phase = "PLAYER_TURN"
	player.clear_block()
	energy = max_energy
	_element_core_used_this_turn = false
	_snapshot_enemy_bleed_at_turn_start()

	# 玩家回合开始被冻结：消耗1层冻结并自动跳过本回合，防止死锁
	if player.get_status(GameEnums.Status.FREEZE) > 0:
		player.dec_status(GameEnums.Status.FREEZE, 1)
		_add_log("【冻结】第 %d 回合：玩家被冻结，跳过本回合行动！（剩余冻结: %d）" % [
			turn_number,
			player.get_status(GameEnums.Status.FREEZE),
		])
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
	_add_log("--- 第 %d 回合：玩家回合（能量 %d/%d）---" % [turn_number, energy, max_energy])
	_draw_cards(DRAW_PER_TURN)
	if emit_update:
		state_changed.emit()


func _apply_battle_start_relics() -> void:
	if _run_state == null:
		return
	if _run_state.has_relic("iron_shell"):
		player.block += 6
		_add_log("遗物【铁壳护符】触发：开局获得 6 点护甲")
	if _run_state.has_relic("serrated_edge"):
		for enemy: CombatUnit in enemies:
			if enemy.is_alive():
				enemy.add_status(GameEnums.Status.BLEED, 2)
		_add_log("遗物【锯齿刃】触发：全体敌人获得 2 层【流血】")
	if _run_state.has_relic("frost_lantern"):
		_add_ult_charge(2, "遗物【霜魂提灯】")


func _deal_player_card_damage_to_enemy(card: CardData, target: CombatUnit) -> void:
	var base_dmg: int = card.damage
	var synergy_triggered: bool = false
	if card.synergy_status >= 0 and card.synergy_bonus_damage > 0:
		if target.get_status(card.synergy_status) > 0:
			base_dmg += card.synergy_bonus_damage
			synergy_triggered = true

	var after_poison: int = player.apply_poison_modifier(base_dmg)
	var poison_reduced: bool = (after_poison < base_dmg)
	var bleed_bonus: int = target.get_bleed_bonus_damage()
	var total_incoming: int = target.get_incoming_damage(after_poison)
	var hp_lost: int = target.take_damage(after_poison)

	var notes: Array[String] = []
	if synergy_triggered:
		notes.append("触发【%s】联动 +%d" % [GameEnums.status_name(card.synergy_status), card.synergy_bonus_damage])
	if poison_reduced:
		notes.append("中毒 -25%%")
	if bleed_bonus > 0:
		notes.append("目标流血 +%d" % bleed_bonus)

	var note_str: String = "（%s）" % "，".join(notes) if not notes.is_empty() else ""
	_add_log("对 %s 造成 %d 点伤害%s（扣血 %d，剩余护甲 %d，HP %d/%d）" % [
		target.unit_name,
		total_incoming,
		note_str,
		hp_lost,
		target.block,
		target.hp,
		target.max_hp,
	])

	if not target.is_alive():
		_on_enemy_killed(target)


func _execute_enemy_intent(enemy: CombatUnit) -> void:
	var intent: Dictionary = enemy.current_intent
	if intent.is_empty():
		return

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

	match intent_type:
		GameEnums.EnemyIntentType.ATTACK:
			var dmg: int = enemy.apply_poison_modifier(value)
			var poison_note: String = "（中毒 -25%%）" if dmg < value else ""

			if enemy.get_status(GameEnums.Status.HALLUCINATION) > 0:
				_execute_hallucinated_enemy_attack(enemy, dmg, status_id, stacks, label, poison_note)
			else:
				_apply_enemy_attack_to_target(enemy, player, dmg, status_id, stacks, label, poison_note)

		GameEnums.EnemyIntentType.DEFEND:
			var blk: int = enemy.apply_poison_modifier(value)
			var poison_note: String = "（中毒 -25%%）" if blk < value else ""
			enemy.block += blk
			_add_log("%s 使用【%s】%s，获得 %d 点护甲（当前护甲 %d）" % [
				enemy.unit_name,
				label,
				poison_note,
				blk,
				enemy.block,
			])
			if status_id >= 0 and stacks > 0:
				enemy.add_status(status_id, stacks)

		GameEnums.EnemyIntentType.BUFF:
			if value > 0:
				var blk: int = enemy.apply_poison_modifier(value)
				enemy.block += blk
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
			else:
				_add_log("%s 使用【%s】" % [enemy.unit_name, label])


func _execute_hallucinated_enemy_attack(
	attacker: CombatUnit,
	dmg: int,
	status_id: int,
	stacks: int,
	label: String,
	poison_note: String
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
			_apply_enemy_attack_to_target(attacker, player, dmg, status_id, stacks, label, poison_note)
		else:
			_add_log("【幻觉】%s 陷入幻觉，转而攻击同伴 %s！" % [attacker.unit_name, chosen.unit_name])
			_apply_enemy_attack_to_target(attacker, chosen, dmg, status_id, stacks, label, poison_note)
	else:
		if randf() < 0.5:
			var self_dmg: int = maxi(1, dmg / 2)
			var hp_lost: int = attacker.take_damage(self_dmg)
			_add_log("【幻觉】%s 攻击偏斜打空，误伤自身 %d 点伤害（扣血 %d）！" % [
				attacker.unit_name,
				self_dmg,
				hp_lost,
			])
			if not attacker.is_alive():
				_on_enemy_killed(attacker)
		else:
			_add_log("【幻觉】%s 在幻觉中胡乱挥击，仍命中了玩家！" % attacker.unit_name)
			_apply_enemy_attack_to_target(attacker, player, dmg, status_id, stacks, label, poison_note)


func _apply_enemy_attack_to_target(
	attacker: CombatUnit,
	target: CombatUnit,
	dmg: int,
	status_id: int,
	stacks: int,
	label: String,
	poison_note: String
) -> void:
	var bleed_bonus: int = target.get_bleed_bonus_damage()
	var total_incoming: int = target.get_incoming_damage(dmg)
	var hp_lost: int = target.take_damage(dmg)
	var bleed_note: String = "（流血 +%d）" % bleed_bonus if bleed_bonus > 0 else ""

	_add_log("%s 使用【%s】%s 攻击 %s %d 点%s（扣血 %d，剩余护甲 %d）" % [
		attacker.unit_name,
		label,
		poison_note,
		target.unit_name,
		total_incoming,
		bleed_note,
		hp_lost,
		target.block,
	])

	if status_id >= 0 and stacks > 0 and target.is_alive():
		target.add_status(status_id, stacks)
		_add_log("%s 获得 %d 层【%s】" % [
			target.unit_name,
			stacks,
			GameEnums.status_name(status_id),
		])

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
	player.dec_status(GameEnums.Status.SILENCE, 1)
	player.dec_status(GameEnums.Status.HALLUCINATION, 1)
	player.dec_status(GameEnums.Status.POISON, 1)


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
	_add_log("%s 阵亡！" % enemy.unit_name)

	if _run_state != null and _run_state.has_relic("vampire_fang") and player != null and player.is_alive():
		var healed: int = player.heal(4)
		_add_log("遗物【噬血之牙】触发：恢复 %d 点生命（%d/%d）" % [healed, player.hp, player.max_hp])

	if battle_event == GameEnums.BattleEvent.CORRUPTION:
		if enemy.enemy_data != null and not enemy.enemy_data.is_zombie:
			var zombie_data: EnemyData = ContentDB.create_zombie_enemy()
			var zombie_unit: CombatUnit = CombatUnit.create_enemy(zombie_data)
			enemies.append(zombie_unit)
			_add_log("【腐化事件】%s 阵亡后尸骸异变，生成【%s】（HP %d）继续战斗！" % [
				enemy.unit_name,
				zombie_unit.unit_name,
				zombie_unit.max_hp,
			])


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


func _add_log(msg: String) -> void:
	combat_log.append(msg)
	log_added.emit(msg)
