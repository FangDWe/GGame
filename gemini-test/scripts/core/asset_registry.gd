class_name AssetRegistry
extends RefCounted

const PATH_GREENHOUSE_BG: String = "res://assets/bg/bg_layer1_greenhouse.png"
const PATH_NODE_SHEET: String = "res://assets/ui/map/node_sheet.jpg"
const PATH_CHIP_SHEET: String = "res://assets/relics/chip_sheet.jpg"
const PATH_PLUGIN_SHEET: String = "res://assets/relics/plugin_sheet.jpg"
const PATH_RELIC_FALLBACK: String = "res://assets/relics/relic_icons.svg"

const SPRITE_PATHS: Dictionary = {
	"hero_no37": "res://assets/sprites/hero_no37.png",
	"proxy_k00": "res://assets/sprites/proxy_k00.png",
	"boss_flora": "res://assets/sprites/boss_flora.png",
	"enemy_drone_orb": "res://assets/sprites/enemy_drone_orb.png",
	"enemy_saw_gardener": "res://assets/sprites/enemy_saw_gardener.png",
	"enemy_bio_pod": "res://assets/sprites/enemy_bio_pod.png",
	"enemy_spider_pruner": "res://assets/sprites/enemy_spider_pruner.png",
	"enemy_cannon_tank": "res://assets/sprites/enemy_cannon_tank.png",
	"enemy_reanimated": "res://assets/sprites/enemy_reanimated.png",
}

const ANIM_DIRS: Dictionary = {
	"girl_idle": "res://assets/sprites/anim/girl_idle",
	"girl_hit": "res://assets/sprites/anim/girl_hit",
	"girl_work": "res://assets/sprites/anim/girl_work",
	"robot_idle": "res://assets/sprites/anim/robot_idle",
	"robot_atk": "res://assets/sprites/anim/robot_atk",
	"robot_hit": "res://assets/sprites/anim/robot_hit",
	"boss_flora_idle": "res://assets/sprites/anim/boss_flora_idle",
	"boss_flora_atk": "res://assets/sprites/anim/boss_flora_atk",
}

const CARD_UI_PATHS: Dictionary = {
	"card_frame": "res://assets/ui/card_frame.png",
	"card_cost_badge": "res://assets/ui/card_cost_badge.svg",
	"tag_opener": "res://assets/ui/tag_opener.svg",
	"tag_unique": "res://assets/ui/tag_unique.svg",
	"panel_frame": "res://assets/ui/panel_frame_9slice.jpg",
	"button": "res://assets/ui/button.jpg",
}

# 21 个规范战斗 SVG 图标映射
const BATTLE_ICON_PATHS: Dictionary = {
	"energy_orb": "res://assets/ui/battle/energy_orb.svg",
	"pile_draw": "res://assets/ui/battle/pile_draw.svg",
	"pile_discard": "res://assets/ui/battle/pile_discard.svg",
	"pile_exhaust": "res://assets/ui/battle/pile_exhaust.svg",
	"ult_gauge_frame": "res://assets/ui/battle/ult_gauge_frame.svg",
	"ult_ready_glow": "res://assets/ui/battle/ult_ready_glow.svg",
	"shield": "res://assets/ui/battle/护盾.svg",
	"gold": "res://assets/ui/battle/金币.svg",
	"intent_attack": "res://assets/ui/battle/攻击意图.svg",
	"intent_defend": "res://assets/ui/battle/防御意图.svg",
	"intent_buff": "res://assets/ui/battle/强化意图.svg",
	"intent_summon": "res://assets/ui/battle/召唤意图.svg",
	"status_freeze": "res://assets/ui/battle/冻结.svg",
	"status_burn": "res://assets/ui/battle/燃烧.svg",
	"status_poison": "res://assets/ui/battle/中毒.svg",
	"status_bleed": "res://assets/ui/battle/流血.svg",
	"status_silence": "res://assets/ui/battle/沉默.svg",
	"status_hallucination": "res://assets/ui/battle/幻觉.svg",
	"status_vulnerable": "res://assets/ui/battle/易伤.svg",
	"gauge_water": "res://assets/ui/battle/水计数.svg",
	"gauge_fire": "res://assets/ui/battle/火计数.svg",
}

const BATTLE_ICON_ALIASES: Dictionary = {
	"block": "shield",
	"护盾": "shield",
	"credits": "gold",
	"金币": "gold",
	"算力": "gold",
	"攻击意图": "intent_attack",
	"防御意图": "intent_defend",
	"强化意图": "intent_buff",
	"intent_debuff": "intent_buff",
	"召唤意图": "intent_summon",
	"freeze": "status_freeze",
	"冻结": "status_freeze",
	"burn": "status_burn",
	"燃烧": "status_burn",
	"poison": "status_poison",
	"中毒": "status_poison",
	"bleed": "status_bleed",
	"流血": "status_bleed",
	"silence": "status_silence",
	"沉默": "status_silence",
	"hallucination": "status_hallucination",
	"幻觉": "status_hallucination",
	"vulnerable": "status_vulnerable",
	"易伤": "status_vulnerable",
	"water_gauge": "gauge_water",
	"水计数": "gauge_water",
	"fire_gauge": "gauge_fire",
	"火计数": "gauge_fire",
}

static var _tex_cache: Dictionary = {}
static var _anim_frames_cache: Dictionary = {}
static var _anim_fps_cache: Dictionary = {}
static var _sheet_image_cache: Dictionary = {}


static func clear_cache() -> void:
	_tex_cache.clear()
	_anim_frames_cache.clear()
	_anim_fps_cache.clear()
	_sheet_image_cache.clear()


static func _load_texture_cached(res_path: String) -> Texture2D:
	if res_path == "":
		return null
	if _tex_cache.has(res_path):
		return _tex_cache[res_path] as Texture2D
	if not ResourceLoader.exists(res_path):
		return null
	var res: Resource = load(res_path)
	if res is Texture2D:
		var tex: Texture2D = res as Texture2D
		_tex_cache[res_path] = tex
		return tex
	return null


static func get_greenhouse_bg() -> Texture2D:
	return _load_texture_cached(PATH_GREENHOUSE_BG)


static func get_sprite_texture(key: String) -> Texture2D:
	if key == "":
		return null
	if _tex_cache.has("sprite:" + key):
		return _tex_cache["sprite:" + key] as Texture2D

	var res_path: String = str(SPRITE_PATHS.get(key, ""))
	var tex: Texture2D = _load_texture_cached(res_path)
	if tex == null and key == "enemy_reanimated":
		# 兜底：若透明 PNG 尚未导入，直接运行时对 jpg 绿幕去底
		tex = _load_chroma_keyed_image("res://assets/sprites/enemy_reanimated.jpg", true)
	if tex != null:
		_tex_cache["sprite:" + key] = tex
	return tex


static func get_all_sprite_keys() -> Array[String]:
	var keys: Array[String] = []
	for k: Variant in SPRITE_PATHS.keys():
		keys.append(str(k))
	return keys


static func get_all_anim_keys() -> Array[String]:
	var keys: Array[String] = []
	for k: Variant in ANIM_DIRS.keys():
		keys.append(str(k))
	return keys


static func get_anim_fps(anim_key: String) -> float:
	if not _anim_fps_cache.has(anim_key):
		get_anim_frames(anim_key)
	return float(_anim_fps_cache.get(anim_key, 5.0))


static func get_anim_frames(anim_key: String) -> Array[Texture2D]:
	if _anim_frames_cache.has(anim_key):
		var cached: Array = _anim_frames_cache[anim_key]
		var typed_cached: Array[Texture2D] = []
		for item: Variant in cached:
			if item is Texture2D:
				typed_cached.append(item as Texture2D)
		return typed_cached

	var dir_path: String = str(ANIM_DIRS.get(anim_key, ""))
	if dir_path == "":
		return []

	var sheet_tex: Texture2D = _load_texture_cached(dir_path + "/spritesheet_1.png")
	if sheet_tex == null:
		return []

	var json_path: String = dir_path + "/spritesheet_1.json"
	var frames: Array[Texture2D] = []
	var fps: float = 5.0

	if FileAccess.file_exists(json_path):
		var raw_text: String = FileAccess.get_file_as_string(json_path)
		var parsed: Variant = JSON.parse_string(raw_text)
		if parsed is Dictionary:
			var data: Dictionary = parsed as Dictionary
			var meta: Variant = data.get("meta", {})
			if meta is Dictionary:
				fps = maxf(1.0, float((meta as Dictionary).get("fps", 5.0)))
			var frames_dict: Variant = data.get("frames", {})
			if frames_dict is Dictionary:
				var frame_names: Array[String] = []
				for fname: Variant in (frames_dict as Dictionary).keys():
					frame_names.append(str(fname))
				frame_names.sort()
				for fname: String in frame_names:
					var entry: Variant = (frames_dict as Dictionary).get(fname, {})
					if entry is Dictionary:
						var f_rect: Variant = (entry as Dictionary).get("frame", {})
						if f_rect is Dictionary:
							var rd: Dictionary = f_rect as Dictionary
							var atlas: AtlasTexture = AtlasTexture.new()
							atlas.atlas = sheet_tex
							atlas.region = Rect2(
								float(rd.get("x", 0)),
								float(rd.get("y", 0)),
								float(rd.get("w", 256)),
								float(rd.get("h", 256))
							)
							atlas.filter_clip = true
							frames.append(atlas)

	_anim_fps_cache[anim_key] = fps
	_anim_frames_cache[anim_key] = frames
	return frames


static func build_sprite_frames(anim_keys: Dictionary) -> SpriteFrames:
	var sf: SpriteFrames = SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	for anim_name_var: Variant in anim_keys.keys():
		var anim_name: String = str(anim_name_var)
		var anim_key: String = str(anim_keys[anim_name_var])
		var frames: Array[Texture2D] = get_anim_frames(anim_key)
		if frames.is_empty():
			continue
		sf.add_animation(anim_name)
		sf.set_animation_speed(anim_name, get_anim_fps(anim_key))
		var should_loop: bool = anim_name.to_lower().contains("idle") or anim_key.to_lower().contains("idle")
		sf.set_animation_loop(anim_name, should_loop)
		for tex: Texture2D in frames:
			sf.add_frame(anim_name, tex)
	return sf


static func get_all_battle_icon_keys() -> Array[String]:
	var keys: Array[String] = []
	for k: Variant in BATTLE_ICON_PATHS.keys():
		keys.append(str(k))
	return keys


static func get_battle_icon(icon_key: String) -> Texture2D:
	if icon_key == "":
		return null
	var normalized: String = str(BATTLE_ICON_ALIASES.get(icon_key, icon_key))
	var res_path: String = str(BATTLE_ICON_PATHS.get(normalized, ""))
	if res_path == "":
		return null
	return _load_texture_cached(res_path)


static func get_status_icon(status_id: int) -> Texture2D:
	match status_id:
		GameEnums.Status.FREEZE:
			return get_battle_icon("status_freeze")
		GameEnums.Status.BURN:
			return get_battle_icon("status_burn")
		GameEnums.Status.POISON:
			return get_battle_icon("status_poison")
		GameEnums.Status.BLEED:
			return get_battle_icon("status_bleed")
		GameEnums.Status.SILENCE:
			return get_battle_icon("status_silence")
		GameEnums.Status.HALLUCINATION:
			return get_battle_icon("status_hallucination")
		GameEnums.Status.VULNERABLE:
			return get_battle_icon("status_vulnerable")
		_:
			return null


static func get_intent_icon(intent_type: int) -> Texture2D:
	match intent_type:
		GameEnums.EnemyIntentType.ATTACK:
			return get_battle_icon("intent_attack")
		GameEnums.EnemyIntentType.DEFEND:
			return get_battle_icon("intent_defend")
		GameEnums.EnemyIntentType.BUFF, GameEnums.EnemyIntentType.DEBUFF:
			return get_battle_icon("intent_buff")
		GameEnums.EnemyIntentType.SUMMON:
			return get_battle_icon("intent_summon")
		_:
			return get_battle_icon("intent_attack")


static func get_card_ui_texture(key: String) -> Texture2D:
	var res_path: String = str(CARD_UI_PATHS.get(key, ""))
	if res_path == "":
		return null
	return _load_texture_cached(res_path)


static func get_map_node_icon(node_type: int) -> Texture2D:
	# node_sheet.jpg 为 2列 x 3行绿幕图集：
	# (0,0)=补给箱, (1,0)=普通遭遇双刃, (0,1)=区域控制设施(削弱精英),
	# (1,1)=层主Boss, (0,2)=休整舱, (1,2)=维护终端(商店)
	match node_type:
		GameEnums.NodeType.TREASURE:
			return _get_grid_tile_texture(PATH_NODE_SHEET, 2, 3, 0, 0, true)
		GameEnums.NodeType.COMBAT:
			return _get_grid_tile_texture(PATH_NODE_SHEET, 2, 3, 1, 0, true)
		GameEnums.NodeType.ELITE_WEAKEN:
			return _get_grid_tile_texture(PATH_NODE_SHEET, 2, 3, 0, 1, true)
		GameEnums.NodeType.REST:
			return _get_grid_tile_texture(PATH_NODE_SHEET, 2, 3, 0, 2, true)
		GameEnums.NodeType.SHOP:
			return _get_grid_tile_texture(PATH_NODE_SHEET, 2, 3, 1, 2, true)
		_:
			return _get_grid_tile_texture(PATH_NODE_SHEET, 2, 3, 1, 0, true)


static func get_boss_node_icon() -> Texture2D:
	return _get_grid_tile_texture(PATH_NODE_SHEET, 2, 3, 1, 1, true)


static func get_relic_icon(relic_id: String) -> Texture2D:
	# 4 核心插槽芯片 (chip_sheet.jpg 2x2): 左上水核, 右上火核, 左下木核(仅边界去绿防伤翠绿藤蔓), 右下物理核
	match relic_id:
		"core_water":
			return _get_grid_tile_texture(PATH_CHIP_SHEET, 2, 2, 0, 0, true)
		"core_fire":
			return _get_grid_tile_texture(PATH_CHIP_SHEET, 2, 2, 1, 0, true)
		"core_wood":
			return _get_grid_tile_texture(PATH_CHIP_SHEET, 2, 2, 0, 1, false)
		"core_physical":
			return _get_grid_tile_texture(PATH_CHIP_SHEET, 2, 2, 1, 1, true)
		# 3 违禁超频电源 (plugin_sheet.jpg 3x1): 左血契生物电池, 中认知带宽压榨, 右冗余缓存盘
		"energy_hp_curse":
			return _get_grid_tile_texture(PATH_PLUGIN_SHEET, 3, 1, 0, 0, false)
		"energy_draw_curse":
			return _get_grid_tile_texture(PATH_PLUGIN_SHEET, 3, 1, 1, 0, true)
		"energy_deck_curse":
			return _get_grid_tile_texture(PATH_PLUGIN_SHEET, 3, 1, 2, 0, true)
		# 5 常规遗物使用清晰矢量图标
		"iron_shell":
			return get_battle_icon("shield")
		"element_core":
			return get_battle_icon("ult_ready_glow")
		"vampire_fang":
			return get_battle_icon("intent_attack")
		"serrated_edge":
			return get_battle_icon("status_bleed")
		"frost_lantern":
			return get_battle_icon("ult_gauge_frame")
		_:
			return _load_texture_cached(PATH_RELIC_FALLBACK)


static func _load_raw_image(res_path: String) -> Image:
	if _sheet_image_cache.has(res_path):
		return _sheet_image_cache[res_path] as Image
	var tex: Texture2D = _load_texture_cached(res_path)
	var img: Image = null
	if tex != null:
		img = tex.get_image()
	if img == null:
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		var direct_img: Image = Image.new()
		if direct_img.load(abs_path) == OK:
			img = direct_img
	if img != null:
		img.convert(Image.FORMAT_RGBA8)
		_sheet_image_cache[res_path] = img
	return img


static func _get_grid_tile_texture(
	res_path: String,
	cols: int,
	rows: int,
	col: int,
	row: int,
	remove_inner_neon: bool
) -> Texture2D:
	var cache_key: String = "tile:%s:%dx%d:%d,%d:%s" % [res_path, cols, rows, col, row, str(remove_inner_neon)]
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key] as Texture2D

	var src_img: Image = _load_raw_image(res_path)
	if src_img == null:
		return null

	var tile_w: int = src_img.get_width() / maxi(1, cols)
	var tile_h: int = src_img.get_height() / maxi(1, rows)
	var rect: Rect2i = Rect2i(col * tile_w, row * tile_h, tile_w, tile_h)
	var sub_img: Image = src_img.get_region(rect)
	sub_img.convert(Image.FORMAT_RGBA8)
	_chroma_key_green(sub_img, remove_inner_neon)

	# 裁去多余透明边，让图标居中饱满
	var used: Rect2i = sub_img.get_used_rect()
	if used.size.x > 8 and used.size.y > 8:
		var pad: int = 4
		var rx: int = maxi(0, used.position.x - pad)
		var ry: int = maxi(0, used.position.y - pad)
		var rw: int = mini(sub_img.get_width() - rx, used.size.x + pad * 2)
		var rh: int = mini(sub_img.get_height() - ry, used.size.y + pad * 2)
		sub_img = sub_img.get_region(Rect2i(rx, ry, rw, rh))

	var out_tex: ImageTexture = ImageTexture.create_from_image(sub_img)
	_tex_cache[cache_key] = out_tex
	return out_tex


static func _load_chroma_keyed_image(res_path: String, remove_inner_neon: bool) -> Texture2D:
	var cache_key: String = "ck:" + res_path
	if _tex_cache.has(cache_key):
		return _tex_cache[cache_key] as Texture2D
	var raw: Image = _load_raw_image(res_path)
	if raw == null:
		return null
	var copy_img: Image = raw.duplicate() as Image
	copy_img.convert(Image.FORMAT_RGBA8)
	_chroma_key_green(copy_img, remove_inner_neon)
	var tex: ImageTexture = ImageTexture.create_from_image(copy_img)
	_tex_cache[cache_key] = tex
	return tex


static func _chroma_key_green(img: Image, remove_inner_neon: bool) -> void:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var total: int = w * h
	if total <= 0:
		return

	var visited: PackedByteArray = PackedByteArray()
	visited.resize(total)
	var is_bg: PackedByteArray = PackedByteArray()
	is_bg.resize(total)
	var queue: PackedInt32Array = PackedInt32Array()
	queue.resize(total)
	var q_head: int = 0
	var q_tail: int = 0

	for y: int in range(h):
		for x: int in range(w):
			var is_border: bool = (x == 0 or x == w - 1 or y == 0 or y == h - 1)
			if not is_border and not remove_inner_neon:
				continue
			var c: Color = img.get_pixel(x, y)
			var seed_ok: bool = false
			if is_border and _is_chroma_green(c):
				seed_ok = true
			elif remove_inner_neon and _is_pure_neon_green(c):
				seed_ok = true
			if seed_ok:
				var idx: int = y * w + x
				if visited[idx] == 0:
					visited[idx] = 1
					is_bg[idx] = 1
					queue[q_tail] = idx
					q_tail += 1

	while q_head < q_tail:
		var curr: int = queue[q_head]
		q_head += 1
		var cx: int = curr % w
		var cy: int = curr / w
		if cx > 0:
			var nidx: int = curr - 1
			if visited[nidx] == 0 and _is_chroma_green(img.get_pixel(cx - 1, cy)):
				visited[nidx] = 1
				is_bg[nidx] = 1
				queue[q_tail] = nidx
				q_tail += 1
		if cx + 1 < w:
			var nidx: int = curr + 1
			if visited[nidx] == 0 and _is_chroma_green(img.get_pixel(cx + 1, cy)):
				visited[nidx] = 1
				is_bg[nidx] = 1
				queue[q_tail] = nidx
				q_tail += 1
		if cy > 0:
			var nidx: int = curr - w
			if visited[nidx] == 0 and _is_chroma_green(img.get_pixel(cx, cy - 1)):
				visited[nidx] = 1
				is_bg[nidx] = 1
				queue[q_tail] = nidx
				q_tail += 1
		if cy + 1 < h:
			var nidx: int = curr + w
			if visited[nidx] == 0 and _is_chroma_green(img.get_pixel(cx, cy + 1)):
				visited[nidx] = 1
				is_bg[nidx] = 1
				queue[q_tail] = nidx
				q_tail += 1

	for y: int in range(h):
		for x: int in range(w):
			var idx: int = y * w + x
			if is_bg[idx] == 1:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
			else:
				var near_bg: bool = (
					(x > 0 and is_bg[idx - 1] == 1)
					or (x + 1 < w and is_bg[idx + 1] == 1)
					or (y > 0 and is_bg[idx - w] == 1)
					or (y + 1 < h and is_bg[idx + w] == 1)
				)
				if near_bg:
					var c: Color = img.get_pixel(x, y)
					var max_rb: float = maxf(c.r, c.b)
					var g_excess: float = c.g - max_rb
					if g_excess > 0.03:
						c.g = minf(c.g, max_rb + 0.02)
						c.a = clampf(1.0 - g_excess * 2.6, 0.0, 1.0)
						img.set_pixel(x, y, c)


static func _is_pure_neon_green(c: Color) -> bool:
	return c.g > 0.72 and c.r < 0.25 and c.b < 0.25 and (c.g - maxf(c.r, c.b)) > 0.45


static func _is_chroma_green(c: Color) -> bool:
	var max_rb: float = maxf(c.r, c.b)
	return c.g > 0.36 and (c.g - max_rb) > 0.14
