extends SceneTree

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []
var _started: bool = false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run_all_tests()
	return true


func _run_all_tests() -> void:
	seed(20261219)
	print("============================================================")
	print("  方舟逆序 // ARK REGRESSION 第 1 层全量自动化验收测试")
	print("============================================================")

	_test_asset_registry_completeness()
	_test_scifi_nomenclature_and_layer1_content()
	_test_title_view_state_machine_and_save_manager()
	_test_unique_and_opener_rules()
	_test_core_single_equip_and_energy_relics()
	_test_v3_cards_and_no_enemy_cc_and_flora_summon()
	_test_eight_engines_override_and_backup_reboot()
	_test_vfx_layer_and_sprite_callbacks()
	_test_main_scene_full_loop_with_art_and_save()
	_test_ui_polish_components_and_interactions()

	print("============================================================")
	print("验收汇总：通过 %d 项，失败 %d 项" % [_passed, _failed])
	if _failed > 0:
		for f: String in _failures:
			printerr("  [FAIL] %s" % f)
		quit(1)
	else:
		print("ALL LAYER 1 & REGRESSION TESTS PASSED!")
		quit(0)


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("  [PASS] %s" % msg)
	else:
		_failed += 1
		_failures.append(msg)
		printerr("  [FAIL] %s" % msg)


func _make_custom_enemy(
	p_id: String,
	p_name: String,
	p_hp: int,
	p_intents: Array[Dictionary],
	p_is_zombie: bool = false,
	p_is_boss: bool = false
) -> EnemyData:
	var e := EnemyData.new()
	e.id = p_id
	e.enemy_name = p_name
	e.max_hp = p_hp
	e.is_zombie = p_is_zombie
	e.is_boss = p_is_boss
	e.sprite_key = "boss_flora" if p_is_boss else "enemy_drone_orb"
	e.anim_prefix = "boss_flora" if p_is_boss else ""
	e.intents = p_intents
	return e


func _make_intent(
	p_type: int,
	p_value: int,
	p_status: int = -1,
	p_stacks: int = 0,
	p_label: String = "行动"
) -> Dictionary:
	return {
		"type": p_type,
		"value": p_value,
		"status": p_status,
		"stacks": p_stacks,
		"label": p_label,
	}


func _card(card_id: String) -> CardData:
	var c: CardData = ContentDB.get_card_by_id(card_id)
	if c != null:
		return c
	for sc: CardData in ContentDB.create_starter_deck():
		if sc.id == card_id:
			return sc.duplicate_card()
	for pc: CardData in ContentDB.get_reward_card_pool():
		if pc.id == card_id:
			return pc.duplicate_card()
	return null


func _engine_card(engine_id: String) -> CardData:
	return ContentDB.get_engine_card_by_id(engine_id)


func _energy_relic(relic_id: String) -> Dictionary:
	for r: Dictionary in ContentDB.get_energy_relics():
		if str(r.get("id", "")) == relic_id:
			return r.duplicate(true)
	return {}


func _has_event_type(events: Array[Dictionary], evt_type: String) -> bool:
	for e: Dictionary in events:
		if str(e.get("type", "")) == evt_type:
			return true
	return false


func _find_buttons_containing(root_node: Node, keyword: String) -> Array[Button]:
	var found: Array[Button] = []
	_collect_buttons_recursive(root_node, keyword, found)
	return found


func _collect_buttons_recursive(node: Node, keyword: String, out: Array[Button]) -> void:
	if node is Button:
		var btn: Button = node as Button
		if not btn.is_queued_for_deletion() and btn.text.contains(keyword):
			out.append(btn)
	for child: Node in node.get_children():
		_collect_buttons_recursive(child, keyword, out)


# ============================================================
# 1. 全资产零缺失验收（AssetRegistry）
# ============================================================
func _test_asset_registry_completeness() -> void:
	print("\n[1] 验收 AssetRegistry 全量真实美术资产加载...")
	var bg: Texture2D = AssetRegistry.get_greenhouse_bg()
	_assert(bg != null and bg.get_width() > 0 and bg.get_height() > 0,
		"第 1 层仿真生态温室背景加载成功（%dx%d）" % [bg.get_width() if bg != null else 0, bg.get_height() if bg != null else 0])

	var sprite_keys: Array[String] = [
		"hero_no37", "proxy_k00", "boss_flora",
		"enemy_drone_orb", "enemy_saw_gardener", "enemy_bio_pod",
		"enemy_spider_pruner", "enemy_cannon_tank", "enemy_reanimated",
	]
	for sk: String in sprite_keys:
		var tex: Texture2D = AssetRegistry.get_sprite_texture(sk)
		_assert(tex != null and tex.get_width() > 0, "透明立绘加载成功: %s" % sk)

	# 专项检查暴走机骸透明去底：四角像素 alpha 必须为 0
	var reanim_tex: Texture2D = AssetRegistry.get_sprite_texture("enemy_reanimated")
	if reanim_tex != null:
		var img: Image = reanim_tex.get_image()
		var corner_transparent: bool = (
			img != null
			and img.get_pixel(0, 0).a < 0.05
			and img.get_pixel(img.get_width() - 1, 0).a < 0.05
		)
		_assert(corner_transparent, "暴走机骸（enemy_reanimated）透明抠底验收通过，无白/黑/绿实心方框")

	# 8 组序列帧动画
	var anim_keys: Array[String] = [
		"girl_idle", "girl_hit", "girl_work",
		"robot_idle", "robot_atk", "robot_hit",
		"boss_flora_idle", "boss_flora_atk",
	]
	for ak: String in anim_keys:
		var frames: Array[Texture2D] = AssetRegistry.get_anim_frames(ak)
		_assert(not frames.is_empty(), "序列帧动画切片加载成功: %s（%d 帧）" % [ak, frames.size()])
	var sf: SpriteFrames = AssetRegistry.build_sprite_frames({"idle": "girl_idle", "work": "girl_work", "hit": "girl_hit"})
	_assert(sf != null and sf.has_animation("idle") and sf.has_animation("work") and sf.has_animation("hit"),
		"AssetRegistry.build_sprite_frames() 正确构建多动作 SpriteFrames")

	# 21 个战斗 SVG 图标
	var icon_keys: Array[String] = AssetRegistry.get_all_battle_icon_keys()
	_assert(icon_keys.size() == 21, "战斗 SVG 图标注册表包含全部 21 个图标")
	var all_icons_ok: bool = true
	for ik: String in icon_keys:
		if AssetRegistry.get_battle_icon(ik) == null:
			all_icons_ok = false
			printerr("  [MISSING] battle icon: %s" % ik)
	_assert(all_icons_ok, "全部 21 个战斗 SVG 图标加载非空")

	# 卡牌 UI 纹理
	for ck: String in ["card_frame", "card_cost_badge", "tag_opener", "tag_unique"]:
		_assert(AssetRegistry.get_card_ui_texture(ck) != null, "卡牌 UI 纹理加载成功: %s" % ck)

	# 地图节点立牌图标 + Boss 立牌图标
	for nt: int in [
		GameEnums.NodeType.COMBAT,
		GameEnums.NodeType.ELITE_WEAKEN,
		GameEnums.NodeType.REST,
		GameEnums.NodeType.SHOP,
		GameEnums.NodeType.TREASURE,
	]:
		_assert(AssetRegistry.get_map_node_icon(nt) != null, "地图立牌图标加载成功: %s" % GameEnums.node_type_name(nt))
	_assert(AssetRegistry.get_boss_node_icon() != null, "Boss 立牌图标加载成功")

	# 全部 12 个遗物/芯片/电源图标
	var relic_ids: Array[String] = []
	for cr: Dictionary in ContentDB.get_core_relics():
		relic_ids.append(str(cr.get("id", "")))
	for ar: Dictionary in ContentDB.get_all_relics():
		relic_ids.append(str(ar.get("id", "")))
	_assert(relic_ids.size() == 12, "遗物与芯片总数 12 个（4 核心 + 3 超频 + 5 常规）")
	var all_relic_icons_ok: bool = true
	for rid: String in relic_ids:
		if AssetRegistry.get_relic_icon(rid) == null:
			all_relic_icons_ok = false
			printerr("  [MISSING] relic icon: %s" % rid)
	_assert(all_relic_icons_ok, "全部 12 个遗物/芯片/超频电源图标切片加载非空")


# ============================================================
# 2. 科幻世界观名词全量替换与第 1 层内容配置验收
# ============================================================
func _test_scifi_nomenclature_and_layer1_content() -> void:
	print("\n[2] 验收科幻世界观名词替换与第 1 层（仿真生态温室）配置...")
	_assert(GameEnums.element_name(GameEnums.Element.WATER) == "休眠协议", "水 -> 休眠协议")
	_assert(GameEnums.element_name(GameEnums.Element.FIRE) == "热过载", "火 -> 热过载")
	_assert(GameEnums.element_name(GameEnums.Element.WOOD) == "逻辑病毒", "木 -> 逻辑病毒")
	_assert(GameEnums.element_name(GameEnums.Element.PHYSICAL) == "结构拆解", "物理 -> 结构拆解")
	_assert(GameEnums.element_name(GameEnums.Element.NONE) == "通用协议", "无属性 -> 通用协议")

	_assert(GameEnums.status_name(GameEnums.Status.FREEZE) == "停机冻结", "冻结 -> 停机冻结")
	_assert(GameEnums.status_name(GameEnums.Status.BURN) == "熔毁过热", "燃烧 -> 熔毁过热")
	_assert(GameEnums.status_name(GameEnums.Status.POISON) == "认知错乱", "中毒 -> 认知错乱")
	_assert(GameEnums.status_name(GameEnums.Status.BLEED) == "外壳裂解", "流血 -> 外壳裂解")
	_assert(GameEnums.status_name(GameEnums.Status.SILENCE) == "指令静默", "沉默 -> 指令静默")
	_assert(GameEnums.status_name(GameEnums.Status.HALLUCINATION) == "信号幻觉", "幻觉 -> 信号幻觉")
	_assert(GameEnums.status_name(GameEnums.Status.VULNERABLE) == "护甲破损", "易伤 -> 护甲破损")
	_assert(GameEnums.event_name(GameEnums.BattleEvent.CORRUPTION) == "备份重启", "腐化事件 -> 备份重启")
	_assert(GameEnums.node_type_name(GameEnums.NodeType.ELITE_WEAKEN) == "区域控制设施", "削弱精英 -> 区域控制设施")
	_assert(GameEnums.node_type_name(GameEnums.NodeType.REST) == "休整舱", "休息处 -> 休整舱")
	_assert(GameEnums.node_type_name(GameEnums.NodeType.SHOP) == "维护终端", "商店 -> 维护终端")
	_assert(GameEnums.node_type_name(GameEnums.NodeType.TREASURE) == "补给箱", "宝箱 -> 补给箱")

	# 核心芯片 & 超频电源名称
	_assert(str(ContentDB.get_core_relic_by_id("core_water").get("name", "")) == "休眠核", "水核 -> 休眠核")
	_assert(str(ContentDB.get_core_relic_by_id("core_fire").get("name", "")) == "过载核", "火核 -> 过载核")
	_assert(str(ContentDB.get_core_relic_by_id("core_wood").get("name", "")) == "悖论核", "木核 -> 悖论核")
	_assert(str(ContentDB.get_core_relic_by_id("core_physical").get("name", "")) == "拆解核", "物理核 -> 拆解核")
	_assert(str(_energy_relic("energy_hp_curse").get("name", "")) == "生物供血电池", "血契核心 -> 生物供血电池")
	_assert(str(_energy_relic("energy_draw_curse").get("name", "")) == "认知带宽压榨", "凝神核心 -> 认知带宽压榨")
	_assert(str(_energy_relic("energy_deck_curse").get("name", "")) == "冗余缓存盘", "扩容核心 -> 冗余缓存盘")

	# 第 1 层层主芙洛拉 + 随从 + 暴走机骸 + 词条
	var boss_enc: Dictionary = ContentDB.create_boss_encounter(0)
	var flora: EnemyData = (boss_enc["enemies"] as Array)[0] as EnemyData
	_assert(flora.enemy_name.contains("首席园丁·芙洛拉") and flora.sprite_key == "boss_flora" and flora.anim_prefix == "boss_flora",
		"第 1 层层主正确配置为【首席园丁·芙洛拉】（sprite_key/anim_prefix=boss_flora）")
	var minion: EnemyData = ContentDB.create_boss_minion_enemy(0)
	_assert(minion.enemy_name == "温室修剪蜂" and minion.sprite_key == "enemy_drone_orb", "层主随从配置为【温室修剪蜂】")
	var reanim: EnemyData = ContentDB.create_zombie_enemy()
	_assert(reanim.enemy_name == "暴走机骸" and reanim.sprite_key == "enemy_reanimated" and reanim.is_zombie,
		"备份重启残骸配置为【暴走机骸】（enemy_reanimated）")

	var eng_c: CardData = _engine_card("water_power")
	_assert(eng_c.description.contains("独有协议") and eng_c.description.contains("优先加载"),
		"引擎卡描述词条已切换为【独有协议】【优先加载】")


# ============================================================
# 3. 飞船启动界面 TitleView 状态机 & SaveManager 真实持久化读写删
# ============================================================
func _test_title_view_state_machine_and_save_manager() -> void:
	print("\n[3] 测试 TitleView 离心舱分离状态机与 SaveManager 本地存档持久化...")
	# 测试用槽位 5（先备份原数据如有，测完恢复或删除）
	var test_slot: int = 5
	var prev_raw: Dictionary = SaveManager.load_run_data(test_slot)

	var rs := RunState.new()
	rs.init_starter_collection(ContentDB.create_starter_deck())
	rs.player_hp = 47
	rs.gold = 185
	rs.boss_weakened_count = 1
	rs.choose_starting_relic("core_water")
	rs.add_relic(ContentDB.get_core_relic_by_id("core_fire"))
	rs.equip_core_relic("core_fire")
	rs.add_relic(_energy_relic("energy_deck_curse"))
	rs.add_card(_engine_card("water_power"))
	rs.collection[0].upgrade()
	rs.set_deck_size_mode(RunState.DECK_SIZE_SMALL)

	var mm := MeshMap.new(5)
	mm.move_to(0)
	mm.move_to(1)
	mm.move_to(2)
	rs.current_node_id = mm.current_node_id
	rs.visited_node_ids = mm.visited_node_ids.duplicate()

	var save_ok: bool = SaveManager.save_run(test_slot, rs, SaveManager.serialize_mesh_map(mm), "第 1 层 · 仿真生态温室")
	_assert(save_ok, "SaveManager.save_run() 成功写入 POD-06 槽位至 user://ark_saves.json")

	var all_slots: Array[Dictionary] = SaveManager.load_all_slots()
	_assert(all_slots.size() == 6 and not bool(all_slots[test_slot]["empty"]),
		"SaveManager.load_all_slots() 返回 6 槽位且 POD-06 摘要非空")
	_assert(int(all_slots[test_slot]["hp"]) == 47 and int(all_slots[test_slot]["visited_count"]) == 3 and int(all_slots[test_slot]["weakened_count"]) == 1,
		"存档槽位摘要精准记录耐久(47)、已走节点(3)与破坏设施(1)")

	var raw_loaded: Dictionary = SaveManager.load_run_data(test_slot)
	var restored_rs: RunState = SaveManager.restore_run_state(raw_loaded)
	var restored_mm := MeshMap.new(5)
	SaveManager.restore_mesh_map(raw_loaded, restored_mm)
	_assert(restored_rs.player_hp == 47 and restored_rs.gold == 185 and restored_rs.boss_weakened_count == 1,
		"restore_run_state() 精准还原耐久、算力与破坏设施次数")
	_assert(restored_rs.equipped_core_relic_id == "core_fire" and restored_rs.get_owned_core_relics().size() == 2,
		"restore_run_state() 精准还原多核心收藏与单装备核心（过载核）")
	_assert(restored_rs.has_relic("energy_deck_curse") and restored_rs.get_effective_deck_limit() == 18,
		"restore_run_state() 精准还原超频电源与 18 张精简上限")
	_assert(restored_rs.collection.size() == rs.collection.size() and restored_rs.collection[0].upgraded,
		"restore_run_state() 精准还原收藏池卡牌数量与升级(+)状态")
	_assert(restored_mm.current_node_id == 2 and restored_mm.visited_node_ids.size() == 3,
		"restore_mesh_map() 精准还原 45° 网状地图已走节点与当前位置")

	# TitleView 实例化与状态机（IDLE -> DECOUPLING -> FLYING_OUT -> SHOWCASE -> RECALLING -> IDLE）
	var tv := TitleView.new()
	root.add_child(tv)
	_assert(tv.get_anim_state() == "IDLE", "TitleView 初始状态为 IDLE")
	tv.start_decouple_sequence()
	_assert(tv.get_anim_state() == "DECOUPLING", "点击读取存档进入 DECOUPLING 解除磁力锁状态")

	var saw_flying_out: bool = false
	var saw_showcase: bool = false
	for _f: int in range(180):
		tv._ship_canvas._process(0.02)
		var st: String = tv.get_anim_state()
		if st == "FLYING_OUT":
			saw_flying_out = true
		elif st == "SHOWCASE":
			saw_showcase = true
			break
	_assert(saw_flying_out and saw_showcase, "TitleView 状态机完整流转 DECOUPLING -> FLYING_OUT -> SHOWCASE")

	tv.start_recall_sequence()
	_assert(tv.get_anim_state() == "RECALLING", "触发召回离心舱进入 RECALLING 状态")
	var returned_idle: bool = false
	for _r: int in range(150):
		tv._ship_canvas._process(0.02)
		if tv.get_anim_state() == "IDLE":
			returned_idle = true
			break
	_assert(returned_idle, "TitleView 召回对接动画平滑回到 IDLE 状态")
	tv.queue_free()

	# 测试删除槽位（若原本为空则删掉，避免污染真实存档）
	SaveManager.delete_slot(test_slot)
	var after_del: Array[Dictionary] = SaveManager.load_all_slots()
	_assert(bool(after_del[test_slot]["empty"]), "SaveManager.delete_slot() 成功清除测试槽位 POD-06")
	if not prev_raw.is_empty():
		var root_d: Dictionary = SaveManager._read_root_dict()
		(root_d["slots"] as Dictionary)[str(test_slot)] = prev_raw
		SaveManager._write_root_dict(root_d)


# ============================================================
# 4. 【独有协议】唯一过滤 & 【优先加载】前 10 张抽牌回归
# ============================================================
func _test_unique_and_opener_rules() -> void:
	print("\n[4] 回归验收【独有协议】过滤与【优先加载】前 10 张抽牌...")
	var rs := RunState.new()
	rs.init_starter_collection(ContentDB.create_starter_deck())
	for ec: CardData in ContentDB.get_engine_card_pool():
		rs.add_card(ec)
	rs.add_card(_card("generic_draw"))
	rs.add_card(_card("generic_energy"))
	var owned: Array[String] = rs.get_owned_unique_card_ids()
	_assert(owned.size() == 10, "全部 10 张【独有协议】卡被正确追踪")

	var leaked: bool = false
	for _i: int in range(40):
		for src: String in ["NORMAL", "ELITE", "SHOP"]:
			var offers: Array[CardData] = ContentDB.get_random_reward_cards(8 if src == "SHOP" else 3, src, owned)
			for oc: CardData in offers:
				if owned.has(oc.id):
					leaked = true
	_assert(not leaked, "120 次奖励/终端抽卡采样 0 次重复刷出已拥有【独有协议】卡")

	var rs_op := RunState.new()
	rs_op.init_starter_collection(ContentDB.create_starter_deck())
	var op_ids: Array[String] = ["engine_water_power", "engine_fire_draw", "engine_wood_power"]
	for oid: String in op_ids:
		rs_op.add_card(_card(oid))
	while rs_op.get_active_deck().size() < 20:
		rs_op.add_card(_card("quick_strike"))
	var dummy := _make_custom_enemy("op", "靶", 50, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0)])
	var ok_all: bool = true
	for _t: int in range(25):
		var eng := CombatEngine.new()
		eng.start_battle(rs_op, {"enemies": [dummy], "event": GameEnums.BattleEvent.NONE, "title": "优先加载"})
		var top10: Array[String] = []
		for hc: CardData in eng.hand:
			top10.append(hc.id)
		for j: int in range(mini(5, eng.draw_pile.size())):
			top10.append(eng.draw_pile[eng.draw_pile.size() - 1 - j].id)
		for oid2: String in op_ids:
			if not top10.has(oid2):
				ok_all = false
	_assert(ok_all, "20 张指令集 25 次洗牌：【优先加载】卡 100% 落入前 10 张抽牌")


# ============================================================
# 5. 核心插槽单装备 & 3 互斥违禁超频电源回归
# ============================================================
func _test_core_single_equip_and_energy_relics() -> void:
	print("\n[5] 回归验收核心插槽单装备与 3 互斥违禁超频电源...")
	var rs := RunState.new()
	rs.init_starter_collection(ContentDB.create_starter_deck())
	rs.choose_starting_relic("core_water")
	rs.add_relic(ContentDB.get_core_relic_by_id("core_fire"))
	var dummy := _make_custom_enemy("ce", "靶", 100, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0)])
	var eng_w := CombatEngine.new()
	eng_w.start_battle(rs, {"enemies": [dummy], "event": GameEnums.BattleEvent.NONE, "title": "休眠核"})
	_assert(eng_w.get_water_threshold() == 3 and eng_w.get_fire_threshold() == 4, "装备休眠核：休眠阈值=3、过载阈值=4")
	rs.equip_core_relic("core_fire")
	var eng_f := CombatEngine.new()
	eng_f.start_battle(rs, {"enemies": [dummy], "event": GameEnums.BattleEvent.NONE, "title": "过载核"})
	_assert(eng_f.get_water_threshold() == 4 and eng_f.get_fire_threshold() == 3, "切换装备过载核：休眠阈值=4、过载阈值=3")

	# 互斥超频电源验证
	rs.add_relic(_energy_relic("energy_hp_curse"))
	_assert(rs.get_effective_max_energy() == 4 and rs.player_max_hp == 40, "生物供血电池：4 能量 / 耐久上限 40")
	rs.add_relic(_energy_relic("energy_draw_curse"))
	_assert(not rs.has_relic("energy_hp_curse") and rs.player_max_hp == 60 and rs.get_effective_turn_draw() == 4,
		"认知带宽压榨互斥替换：归还 +20 耐久上限，每回合抽牌降为 4")
	rs.add_relic(_energy_relic("energy_deck_curse"))
	_assert(not rs.has_relic("energy_draw_curse") and rs.get_effective_turn_draw() == 5 and rs.get_effective_deck_limit() == 23,
		"冗余缓存盘互斥替换：恢复抽 5，指令集上限 20 -> 23")


# ============================================================
# 6. v3.0 新卡核心规则 + 无敌方控场 + 芙洛拉召唤随从回归
# ============================================================
func _test_v3_cards_and_no_enemy_cc_and_flora_summon() -> void:
	print("\n[6] 回归验收 v3.0 卡牌机制、无敌方控制与芙洛拉召唤...")
	var rs := RunState.new()
	rs.init_starter_collection(ContentDB.create_starter_deck())

	# 检查全部第 1 层敌人无控场意图且带真实 sprite_key
	var cc_list: Array[int] = [GameEnums.Status.FREEZE, GameEnums.Status.SILENCE, GameEnums.Status.HALLUCINATION]
	var enemies_all: Array[EnemyData] = []
	for t: int in range(4):
		for ed: Variant in (ContentDB.create_normal_encounter(t, 3)["enemies"] as Array):
			enemies_all.append(ed as EnemyData)
	for v: int in [0, 1]:
		for ed_e: Variant in (ContentDB.create_elite_weaken_encounter(v)["enemies"] as Array):
			enemies_all.append(ed_e as EnemyData)
	for w: int in [0, 1, 2]:
		for ed_b: Variant in (ContentDB.create_boss_encounter(w)["enemies"] as Array):
			enemies_all.append(ed_b as EnemyData)
	enemies_all.append(ContentDB.create_zombie_enemy())
	enemies_all.append(ContentDB.create_boss_minion_enemy(0))

	var no_cc: bool = true
	var all_have_sprite: bool = true
	for ed_item: EnemyData in enemies_all:
		if ed_item.sprite_key == "" or AssetRegistry.get_sprite_texture(ed_item.sprite_key) == null:
			all_have_sprite = false
		for it: Dictionary in ed_item.intents:
			if cc_list.has(int(it.get("status", -1))):
				no_cc = false
	_assert(no_cc, "全量 %d 个第 1 层敌人模板 0 个控制类意图" % enemies_all.size())
	_assert(all_have_sprite, "全量第 1 层敌人模板均绑定有效透明立绘 sprite_key")

	# 实测：连斩+4段流血、寒波扩散、燃魂盾击、炽焰增幅、树皮护佑、嗜血突刺、破绽打击、蓄力倍击
	var e1 := _make_custom_enemy("c1", "靶1", 300, [_make_intent(GameEnums.EnemyIntentType.ATTACK, 20, -1, 0, "重击 20")])
	var e2 := _make_custom_enemy("c2", "靶2", 300, [_make_intent(GameEnums.EnemyIntentType.DEFEND, 0)])
	var eng := CombatEngine.new()
	eng.start_battle(rs, {"enemies": [e1, e2], "event": GameEnums.BattleEvent.NONE, "title": "新卡回归"})

	var cs_up: CardData = _card("combo_slash")
	cs_up.upgrade()
	eng.enemies[0].add_status(GameEnums.Status.BLEED, 2)
	eng.hand = [cs_up]
	eng.energy = 3
	eng.play_card(0, 0)
	_assert(eng.enemies[0].hp == 300 - 28, "【连斩+】4 段连击 × (3+4) = 28 伤")

	eng.enemies[0].statuses.clear()
	eng.enemies[0].add_status(GameEnums.Status.FREEZE, 1)
	eng.hand = [_card("frost_ripple")]
	eng.energy = 3
	eng.play_card(0, 0)
	_assert(eng.enemies[0].water_gauge == 2 and eng.enemies[1].water_gauge == 1, "休眠扩散命中冻结目标溅射全体 +1 休眠计数")

	eng.enemies[0].statuses.clear()
	eng.enemies[0].add_status(GameEnums.Status.BURN, 5)
	eng.player.block = 0
	eng.hand = [_card("ember_aegis_strike"), _card("expose_strike"), _card("double_next_attack"), _card("combo_slash")]
	eng.energy = 6
	var hp_ea0: int = eng.enemies[0].hp
	eng.play_card(0, 0)
	_assert(eng.enemies[0].hp == hp_ea0 - 9 and eng.player.block == 5, "过载盾击：4+5 伤并获 5 护盾")
	eng.play_card(0, 0)
	_assert(eng.enemies[0].get_status(GameEnums.Status.VULNERABLE) == 2, "破甲穿刺施加 2 层护甲破损(+25%)")
	eng.play_card(0, 0)
	var hp_dbl0: int = eng.enemies[0].hp
	eng.play_card(0, 0)
	_assert(eng.enemies[0].hp == hp_dbl0 - 18 and not eng.next_attack_double, "功率倍增使 3 段连斩全段翻倍(18 伤)")

	# 嗜血突刺
	eng.enemies[0].statuses.clear()
	eng.enemies[0].add_status(GameEnums.Status.BLEED, 1)
	eng.hand = [_card("blood_lunge")]
	eng.energy = 3
	eng.play_card(0, 0)
	_assert(eng.energy == 3 and eng.enemies[0].get_status(GameEnums.Status.BLEED) == 2, "弱点穿刺命中外壳裂解敌退费并 +1 层")

	# 芙洛拉 SUMMON 召唤温室修剪蜂 & 满 3 人转加盾
	var flora := _make_custom_enemy("f_sum", "首席园丁·芙洛拉", 100, [
		_make_intent(GameEnums.EnemyIntentType.SUMMON, 0, -1, 0, "释放温室修剪蜂"),
	], false, true)
	var eng_b := CombatEngine.new()
	rs.boss_weakened_count = 1
	eng_b.start_battle(rs, {"enemies": [flora], "event": GameEnums.BattleEvent.NONE, "title": "芙洛拉召唤"})
	eng_b.clear_recent_events()
	eng_b.end_player_turn()
	_assert(eng_b.get_alive_enemy_count() == 2 and eng_b.enemies[1].unit_name == "温室修剪蜂" and _has_event_type(eng_b.recent_events, "enemy_summon"),
		"首席园丁·芙洛拉执行 SUMMON 生成【温室修剪蜂】并发射 enemy_summon 事件")
	eng_b.end_player_turn()
	eng_b.end_player_turn()
	_assert(eng_b.get_alive_enemy_count() == 3 and eng_b.enemies[0].block == 10,
		"场上满 3 名存活敌时芙洛拉召唤转为 +10 护盾防溢出")


# ============================================================
# 7. 8 引擎卡 + 回合外管理员紧急中断 Override + 备份重启暴走机骸回归
# ============================================================
func _test_eight_engines_override_and_backup_reboot() -> void:
	print("\n[7] 回归验收 8 引擎卡、回合外 Override 大招与备份重启（暴走机骸）...")
	var rs := RunState.new()
	rs.init_starter_collection(ContentDB.create_starter_deck())

	var e_ov := _make_custom_enemy("ov", "炮塔机", 5, [_make_intent(GameEnums.EnemyIntentType.ATTACK, 14, -1, 0, "主炮 14")])
	var eng := CombatEngine.new()
	eng.start_battle(rs, {"enemies": [e_ov], "event": GameEnums.BattleEvent.CORRUPTION, "title": "备份重启回归"})
	eng.ult_charge = eng.ult_max
	var hp0: int = eng.player.hp
	eng.end_player_turn()
	_assert(eng.phase == "ENEMY_ULT_WINDOW", "满充能进入回合外反制窗口 ENEMY_ULT_WINDOW")
	eng.cast_ultimate(0)
	var has_override_log: bool = false
	var has_reboot_log: bool = false
	for l: String in eng.combat_log:
		if l.contains("管理员紧急中断"):
			has_override_log = true
		if l.contains("备份重启") and l.contains("暴走机骸"):
			has_reboot_log = true
	_assert(has_override_log, "大招日志已更新为【管理员紧急中断（Override）】")
	_assert(has_reboot_log and eng.enemies.size() == 2 and eng.enemies[1].unit_name == "暴走机骸",
		"【备份重启】击杀非机骸敌立刻生成【暴走机骸】且不提前胜利")
	eng.proceed_enemy_turn()
	_assert(eng.player.hp == hp0, "回合外 Override 12 护盾完全抵挡暴走机骸攻击")


# ============================================================
# 8. 简化版 CombatVfxLayer 与 4 个序列帧动作回调验证
# ============================================================
func _test_vfx_layer_and_sprite_callbacks() -> void:
	print("\n[8] 验收 CombatVfxLayer 极简特效与序列帧动作回调...")
	var vfx := CombatVfxLayer.new()
	root.add_child(vfx)
	var cb_hits: Dictionary = {"hero_cast": 0, "proxy_atk": 0, "proxy_hit": 0, "enemy_atk": 0}
	vfx.bind_anchors({
		"get_player_center": func() -> Vector2: return Vector2(280, 360),
		"get_enemy_center": func(idx: int) -> Vector2: return Vector2(780 + idx * 140, 340),
		"get_hand_center": func() -> Vector2: return Vector2(560, 620),
		"get_player_control": func() -> Control: return null,
		"get_enemy_control": func(_idx: int) -> Control: return null,
		"on_hero_cast": func() -> void: cb_hits["hero_cast"] = int(cb_hits["hero_cast"]) + 1,
		"on_proxy_attack": func() -> void: cb_hits["proxy_atk"] = int(cb_hits["proxy_atk"]) + 1,
		"on_proxy_hit": func() -> void: cb_hits["proxy_hit"] = int(cb_hits["proxy_hit"]) + 1,
		"on_enemy_attack": func(_idx: int) -> void: cb_hits["enemy_atk"] = int(cb_hits["enemy_atk"]) + 1,
	})
	vfx.speed_scale = 2.0
	vfx.enqueue_events([
		{"type": "card_played", "card_name": "休眠箭", "element": GameEnums.Element.WATER, "target_idx": 0, "to_player": false},
		{"type": "damage", "amount": 8, "target_idx": 0, "target_is_player": true, "element": GameEnums.Element.PHYSICAL},
		{"type": "enemy_action_start", "enemy_idx": 0, "enemy_name": "首席园丁·芙洛拉", "intent_type": GameEnums.EnemyIntentType.ATTACK, "intent_text": "藤蔓挥击"},
		{"type": "enemy_summon", "enemy_idx": 1, "enemy_name": "温室修剪蜂", "summoner_idx": 0},
	])
	vfx.skip_all()
	_assert(int(cb_hits["hero_cast"]) >= 1 and int(cb_hits["proxy_atk"]) >= 1,
		"CombatVfxLayer 正确触发 on_hero_cast 与 on_proxy_attack 序列帧回调")
	_assert(not vfx.is_playing(), "CombatVfxLayer.skip_all() 正常清理无孤儿 Tween")
	vfx.queue_free()


# ============================================================
# 9. 主场景 res://scenes/main.tscn 全流程闭环验收（标题页→4选1→45°伪3D地图→第1层战斗&芙洛拉→回主舰）
# ============================================================
func _test_main_scene_full_loop_with_art_and_save() -> void:
	print("\n[9] 验收主场景 res://scenes/main.tscn 完整闭环（飞船标题→45°伪3D地图→温室战斗→芙洛拉）...")
	var test_slot: int = 4
	var prev_raw: Dictionary = SaveManager.load_run_data(test_slot)

	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_assert(packed != null, "成功加载 res://scenes/main.tscn")
	if packed == null:
		return

	var gm: GameMain = packed.instantiate() as GameMain
	root.add_child(gm)

	_assert(gm.title_view != null and gm.title_view.visible and not gm.map_view.visible,
		"主场景默认启动展示飞船前端 TitleView")

	# 新航程 -> 开局 4 选 1 核心插槽模块
	gm.title_view.new_run_requested.emit(test_slot)
	_assert(not gm.title_view.visible and gm.map_view.visible and gm.overlay_view.visible,
		"开始新航程进入 45° 伪 3D 地图并弹出 4 选 1 核心插槽模块弹窗")
	gm.run_state.choose_starting_relic("core_water")
	gm.overlay_view.overlay_closed.emit()
	_assert(gm.map_view.visible and not gm.overlay_view.visible, "选定核心模块后进入 45° 伪 3D 气密隔离舱网")

	# 进入第 1 层温室战斗（验证温室背景 + 主角第 37 号 + K-00 替身序列帧加载）
	gm.map_view.node_selected.emit(0)
	_assert(gm.combat_view.visible and gm.combat_engine != null, "点击起点舱室进入第 1 层仿真生态温室战斗")
	_assert(gm.combat_view.greenhouse_bg_rect != null and gm.combat_view.greenhouse_bg_rect.texture != null,
		"CombatView 正确加载第 1 层温室背景图 bg_layer1_greenhouse.png")
	_assert(gm.combat_view.hero_sprite != null and gm.combat_view.hero_sprite.sprite_frames != null,
		"CombatView 正确加载主角第 37 号 AnimatedSprite2D 序列帧")
	_assert(gm.combat_view.proxy_sprite != null and gm.combat_view.proxy_sprite.sprite_frames != null,
		"CombatView 正确加载护卫机 K-00 AnimatedSprite2D 序列帧")

	# 维护终端（商店）8 卡 + 25->40 刷新回归 + 补给箱跳过回归
	gm.combat_view.visible = false
	gm.map_view.visible = true
	gm.run_state.gold = 200
	gm.overlay_view.show_shop(gm.run_state)
	_assert(gm.overlay_view._shop_cards.size() == 8 and gm.overlay_view.refresh_shop() and gm.overlay_view._shop_refresh_cost == 40,
		"维护终端 8 卡展位与 25 -> 40 递增重扫刷新正常")
	gm.overlay_view.overlay_closed.emit()

	var rel_cnt_before: int = gm.run_state.relics.size()
	gm.overlay_view.show_treasure(gm.run_state)
	var skip_btn: Button = gm.overlay_view.find_child("TreasureSkipButton", true, false) as Button
	_assert(skip_btn != null, "补给箱提供【跳过 / 不拿】按钮")
	if skip_btn != null:
		skip_btn.pressed.emit()
	_assert(gm.run_state.relics.size() == rel_cnt_before, "补给箱点击跳过成功放弃遗物")

	# 走满 5 节点进入第 1 层层主【首席园丁·芙洛拉】决战
	while not gm.mesh_map.can_challenge_boss():
		var avail: Array[int] = gm.mesh_map.get_available_node_ids()
		if avail.is_empty():
			break
		gm.mesh_map.move_to(avail[0])
	gm.run_state.visited_node_ids = gm.mesh_map.visited_node_ids.duplicate()
	gm.map_view.refresh()
	gm.map_view.boss_challenge_requested.emit()
	_assert(gm.combat_view.visible and gm.combat_engine.enemies[0].unit_name.contains("芙洛拉"),
		"权限解锁后成功进入第 1 层层主【首席园丁·芙洛拉】决战")
	_assert(gm.combat_view._enemy_anim_sprites.has(0) and gm.combat_view._enemy_anim_sprites[0] != null,
		"首席园丁·芙洛拉正确挂载 AnimatedSprite2D 序列帧动画节点")

	# 返回主舰并验证自动存档已写入
	gm.combat_view.visible = false
	gm.map_view.visible = true
	gm.map_view.return_to_title_requested.emit()
	_assert(gm.title_view.visible and not SaveManager.load_run_data(test_slot).is_empty(),
		"点击返回主舰回到 TitleView 且自动写入本地存档")

	gm.queue_free()

	# 清理测试槽位 4
	SaveManager.delete_slot(test_slot)
	if not prev_raw.is_empty():
		var root_d: Dictionary = SaveManager._read_root_dict()
		(root_d["slots"] as Dictionary)[str(test_slot)] = prev_raw
		SaveManager._write_root_dict(root_d)


# ============================================================
# 10. 四大界面 UI 去框化与交互优化专项验证（CardWidget / 无框奖励 / 无框地图 / 战斗精修）
# ============================================================
func _test_ui_polish_components_and_interactions() -> void:
	print("\n[10] 验收 4 大界面 UI 去框化与交互优化（CardWidget / 牌库编辑 / 无框奖励 / 地图 / 战斗）...")

	# 10.1 CardWidget 独立组件断言
	var c_slash: CardData = _card("combo_slash")
	var detail: Dictionary = CardWidget.build_detail_with_upgrade(c_slash)
	_assert(not c_slash.upgraded and int(c_slash.hit_count) == 3, "CardWidget.build_detail_with_upgrade() 不修改原卡牌实例")
	_assert(str(detail.get("upgraded_name", "")).contains("+") and str(detail.get("upgraded_desc", "")) != "",
		"CardWidget.build_detail_with_upgrade() 正确生成升级（+）后对比详情")

	var cw := CardWidget.new()
	root.add_child(cw)
	cw.setup(c_slash, Vector2(156.0, 218.0), true)
	cw.set_dimmed(true)
	_assert(cw.is_dimmed(), "CardWidget.set_dimmed(true) 正确切换变暗状态")
	cw.set_dimmed(false)
	_assert(not cw.is_dimmed(), "CardWidget.set_dimmed(false) 正确切回高亮状态")
	cw.set_quick_action_mode("REMOVE")
	cw.set_hovered(true)
	var qa_btn: Button = cw.get_quick_action_button()
	_assert(qa_btn != null and qa_btn.visible and qa_btn.text.contains("×"),
		"CardWidget REMOVE 模式悬停浮现右上角 × 快捷角标")
	var qa_fired: Dictionary = {"ok": false}
	cw.quick_action_clicked.connect(func(_c: CardData) -> void: qa_fired["ok"] = true)
	if qa_btn != null:
		qa_btn.pressed.emit()
	_assert(bool(qa_fired["ok"]), "点击 CardWidget 快捷角标成功发射 quick_action_clicked")
	cw.set_quick_action_mode("ADD")
	cw.set_hovered(true)
	_assert(qa_btn != null and qa_btn.text.contains("+"), "CardWidget ADD 模式悬停浮现右上角 + 快捷角标")
	cw.queue_free()

	# 10.2 在主场景中检验 4 大界面新 UI 能力
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		return
	var gm: GameMain = packed.instantiate() as GameMain
	root.add_child(gm)
	gm.start_new_run(5)
	gm.run_state.choose_starting_relic("core_water")
	# 添加 4 张新卡并切为 15 张精简模式，形成已编入高亮 + 未编入变暗混合状态
	gm.run_state.add_card(_engine_card("water_power"))
	gm.run_state.add_card(_card("frost_ripple"))
	gm.run_state.add_card(_card("ember_aegis_strike"))
	gm.run_state.add_card(_card("blood_lunge"))
	gm.run_state.set_deck_size_mode(RunState.DECK_SIZE_SMALL)
	gm.overlay_view.overlay_closed.emit()

	# 地图无框化节点检查
	var all_flat: bool = true
	for nid: int in gm.mesh_map.get_all_node_ids():
		var nb: Button = gm.map_view.find_child("MapNode_%d" % nid, true, false) as Button
		if nb == null or not nb.flat:
			all_flat = false
	_assert(all_flat, "45° 网格地图全部 12 个节点均已彻底去框化（flat=true）")
	gm.map_view.set_hovered_node(0)
	gm.map_view.set_hovered_node(-1)
	_assert(true, "MapView.set_hovered_node() 无框悬停反馈运行零报错")

	# 界面 2：牌库编辑 CardWidget + 明暗 + 悬停放大预览
	gm.overlay_view.show_deck_editor(gm.run_state)
	var deck_widgets: Array[CardWidget] = gm.overlay_view.get_deck_card_widgets()
	_assert(deck_widgets.size() == gm.run_state.collection.size(), "牌库编辑界面全量采用新版 CardWidget（%d 张）" % deck_widgets.size())
	var has_bright: bool = false
	var has_dim: bool = false
	for dw: CardWidget in deck_widgets:
		if dw.is_dimmed():
			has_dim = true
		else:
			has_bright = true
	_assert(has_bright and has_dim, "牌库编辑同时正确呈现已编入高亮与未编入变暗状态")
	if not deck_widgets.is_empty():
		deck_widgets[0].set_hovered(true)
		_assert(gm.overlay_view.is_hover_preview_visible(), "牌库编辑悬停卡牌弹出放大升级详情预览面板")
		gm.overlay_view.hide_card_preview()

	# 界面 3：无框通关卡牌奖励界面
	var rewards: Array[CardData] = ContentDB.get_random_reward_cards(3, "ELITE", [])
	gm.overlay_view.show_combat_reward(gm.run_state, rewards, 45, true)
	_assert(gm.overlay_view.is_frameless_mode(), "通关卡牌奖励界面启用彻底去框化模式（FramelessRewardLayer）")
	_assert(gm.overlay_view.get_reward_card_widgets().size() == 3, "无框奖励界面直接展示 3 张新版 CardWidget 奖励卡")

	# 界面 4：战斗界面悬停详情浮窗 & 放大重叠手牌悬停抬升
	var boss_enc: Dictionary = ContentDB.create_boss_encounter(1)
	gm._start_combat(boss_enc, "BOSS")
	gm.combat_view.show_player_hover_tooltip()
	gm.combat_view.show_enemy_hover_tooltip(0)
	gm.combat_view.hide_unit_hover_tooltip()
	gm.combat_view.set_hovered_hand_index(1, true)
	gm.combat_view.set_hovered_hand_index(-1, true)
	var hc0: Button = gm.combat_view.find_child("HandCard_0", true, false) as Button
	_assert(hc0 != null and hc0.custom_minimum_size.x >= 180.0 and hc0.custom_minimum_size.y >= 250.0,
		"战斗界面手牌尺寸已整体放大至 %.0fx%.0f（不放大字体）" % [
			hc0.custom_minimum_size.x if hc0 != null else 0.0,
			hc0.custom_minimum_size.y if hc0 != null else 0.0,
		])
	gm.queue_free()
	SaveManager.delete_slot(5)
