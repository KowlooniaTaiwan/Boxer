class_name BishoujoRig
extends Node2D

## Windowless "1 為主、2 為輔" Single-Master Live2D + 16-Frame Slow-Motion Rig for Sakura.
## - 2 為輔: Anatomically-audited Single-Master guard sprite (sakura_master_guard.png, L/R glove ratio 1.000)
##   handles 60fps living idle, bob & weave, light jabs, guard blocks, and chest grazes.
## - 1 為主: Windowless, borderless in-place transparent 16-frame abdominal (4x4), 8-frame head (4x2),
##   and 4-frame counter-strike (4x1) slow-motion sprite sheets played directly in the ring (ZERO popup boxes!).

const CATALOG_PATH := "res://data/poses_2d.json"
const LIVE2D_RIG_PATH := "res://data/live2d_rig.json"
const ABDOMEN_MAX_SCREEN_Y := 692.0

const AB32_FRAME_MS: Array = [
	40, 55,
	75, 88, 98, 105, 110, 105, 98, 92, 88, 86, 84, 84, 86, 88, 90, 92,
	88, 84, 80, 76, 74, 72, 70, 68, 66, 64, 62, 60, 58, 56
]
const HEAD16_FRAME_MS: Array = [38, 60, 95, 112, 115, 108, 100, 95, 92, 90, 88, 84, 78, 72, 66, 60]

# Logical combat pose -> [2D keyframe sprite key, flip_x]
const POSE_TO_KEYFRAME: Dictionary = {
	"idle_balanced":        ["pose_idle", false],
	"guard_high":           ["pose_guard_high", false],
	"guard_chest":          ["pose_guard_body", false],
	"guard_liver":          ["pose_guard_body", false],
	"guard_open":           ["pose_guard_open", false],
	"jab_flinch":           ["pose_hit_ab_deep", false],
	"straight_bow":         ["pose_hit_solar", false],
	"hook_crunch_l":        ["pose_hit_ab_deep", false],
	"hook_crunch_r":        ["pose_hit_ab_deep", true],
	"solar_plexus":         ["pose_hit_solar", false],
	"stomach_wince":        ["pose_hit_ab_deep", false],
	"stomach_cramp":        ["pose_retch", false],
	"retch_heave":          ["pose_retch", false],
	"lower_gut":            ["pose_hit_solar", false],
	"liver_wince":          ["pose_hit_ab_deep", false],
	"liver_agony":          ["pose_hit_liver", false],
	"spleen_crunch":        ["pose_hit_ab_deep", true],
	"chin_whip":            ["pose_hit_head", false],
	"nose_snap":            ["pose_hit_head", false],
	"temple_left":          ["pose_hit_head", true],
	"temple_right":         ["pose_hit_head", false],
	"chest_jolt":           ["pose_hit_ab_deep", false],
	"chest_wince_r":        ["pose_hit_ab_deep", false],
	"chest_wince_l":        ["pose_hit_ab_deep", true],
	"guard_right":          ["pose_guard_high", false],
	"guard_left":           ["pose_guard_high", false],
	"uppercut_chin":        ["pose_hit_head", false],
	"uppercut_solar":       ["pose_hit_solar", false],
	"uppercut_gut":         ["pose_hit_ab_deep", false],
	"uppercut_guard_split": ["pose_guard_open", false],
	"ko_down":              ["pose_knockdown", false],
	"telegraph_jab":        ["pose_telegraph", true],
	"strike_jab":           ["pose_strike", true],
	"telegraph_hook":       ["pose_telegraph", false],
	"strike_hook":          ["pose_strike", false],
	"telegraph_uppercut":   ["pose_telegraph", false],
	"strike_uppercut":      ["pose_strike", false],
}

const ZONE_NAME_TO_ID: Dictionary = {
	"CHIN":           BodyZone.ZoneId.CHIN,
	"FACE_CENTER":    BodyZone.ZoneId.FACE_CENTER,
	"TEMPLE_RIGHT":   BodyZone.ZoneId.TEMPLE_RIGHT,
	"TEMPLE_LEFT":    BodyZone.ZoneId.TEMPLE_LEFT,
	"CHEST_STERNUM":  BodyZone.ZoneId.CHEST_STERNUM,
	"CHEST_SOFT_R":   BodyZone.ZoneId.CHEST_SOFT_R,
	"CHEST_SOFT_L":   BodyZone.ZoneId.CHEST_SOFT_L,
	"UPPER_ABDOMEN":  BodyZone.ZoneId.UPPER_ABDOMEN,
	"NAVEL_CENTER":   BodyZone.ZoneId.NAVEL_CENTER,
	"STOMACH":        BodyZone.ZoneId.STOMACH,
	"LOWER_ABDOMEN":  BodyZone.ZoneId.LOWER_ABDOMEN,
	"LIVER_FLANK":    BodyZone.ZoneId.LIVER_FLANK,
	"SPLEEN_FLANK":   BodyZone.ZoneId.SPLEEN_FLANK,
	"OBLIQUE_LOW":    BodyZone.ZoneId.OBLIQUE_LOW,
	"SHOULDER_RIGHT": BodyZone.ZoneId.SHOULDER_RIGHT,
	"SHOULDER_LEFT":  BodyZone.ZoneId.SHOULDER_LEFT,
	"GUARD_RIGHT":    BodyZone.ZoneId.GUARD_RIGHT,
	"GUARD_LEFT":     BodyZone.ZoneId.GUARD_LEFT,
}

const ZONE_TO_AB16_KEY: Dictionary = {
	"UPPER_ABDOMEN": "solar",
	"NAVEL_CENTER":  "navel",
	"STOMACH":       "stomach",
	"LOWER_ABDOMEN": "lower",
	"LIVER_FLANK":   "liver",
	"SPLEEN_FLANK":  "spleen",
	"OBLIQUE_LOW":   "oblique",
}

var pose_catalog: Dictionary = {}
var pose_textures: Dictionary = {}
var closeup_textures: Dictionary = {}
var master_guard_texture: Texture2D = null

var sprite_root: Node2D
var pose_sprite: Sprite2D

var hitboxes: Array[HitboxPart] = []
var _zone_hb_map: Dictionary = {}

var active_logical_pose: String = "idle_balanced"
var active_keyframe: String = "pose_idle"
var pose_flip_x: bool = false
var fighter_scale: float = 1.0

# Pure 2D Spring Recoil & Squash-Stretch
var spring_pos: Vector2 = Vector2.ZERO
var spring_vel: Vector2 = Vector2.ZERO
var spring_rot: float = 0.0
var spring_vrot: float = 0.0
var squash: Vector2 = Vector2.ONE
var impact_flash: float = 0.0

# Modular Expression & Physiological Tint State
var _face_logical_key: String = ""
var face_variant: int = 0
var face_pallor: float = 0.0
var face_flush: float = 0.0

# Windowless 100% Pure Mode 1 Cel-Animation State (136 frames across 11 aligned sheets, ZERO 2D mesh warping!)
var ab16_textures: Dictionary = {}
var head8_texture: Texture2D = null
var counter4_texture: Texture2D = null
var idle8_texture: Texture2D = null
var guard4_texture: Texture2D = null
var idle_phase: float = 0.0
var pacing_mult: float = 1.0
var cutin_active: bool = false
var cutin_kind: String = "ab32" # "ab32" (8x4=32f) | "head16" (4x4=16f)
var cutin_cols: int = 8
var cutin_rows: int = 4
var cutin_timer: float = 0.0
var cutin_dur: float = 2.65
var cutin_sheet_key: String = ""
var cutin_frame_ms: Array = AB32_FRAME_MS
var cutin_start_frame: int = 0
var cutin_frame_idx: int = 0
var cutin_torso_key: String = ""
var cutin_face_key: String = ""
var cutin_caption: String = ""

var _time: float = 0.0
var _shiver_intensity: float = 0.0
var _telegraph_flash: float = 0.0
var _telegraph_color: Color = Color(1.0, 0.88, 0.22)
var _telegraph_pos: Vector2 = Vector2.ZERO

func _ready() -> void:
	_load_catalog_and_textures()
	_build_pure_2d_rig()
	set_pose("idle_balanced", 20.0)
	_apply_pose(0.0, 0.5, false)

func _load_catalog_and_textures() -> void:
	if FileAccess.file_exists(CATALOG_PATH):
		var f := FileAccess.open(CATALOG_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				pose_catalog = parsed.get("poses", {})
	for pk in pose_catalog.keys():
		var cfg: Dictionary = pose_catalog[pk]
		var sp_path := "res://" + String(cfg.get("sprite", ""))
		if ResourceLoader.exists(sp_path):
			pose_textures[pk] = load(sp_path)

	# Preload ALL 11 Pure Mode 1 Hand-Drawn Cel Sheets (256 pixel-aligned frames: 32f abdominal + 16f head + idle8/guard4/counter4!)
	if FileAccess.file_exists(LIVE2D_RIG_PATH):
		var lf := FileAccess.open(LIVE2D_RIG_PATH, FileAccess.READ)
		if lf != null:
			var lparsed: Variant = JSON.parse_string(lf.get_as_text())
			if lparsed is Dictionary:
				var sm: Dictionary = lparsed.get("slowmo_32f", lparsed.get("slowmo_16f", {}))
				var ab_sheets: Dictionary = sm.get("ab32_sheets", sm.get("ab16_sheets", {}))
				for zk in ab_sheets.keys():
					var p := "res://" + String(ab_sheets[zk])
					if ResourceLoader.exists(p):
						ab16_textures[zk] = load(p)
				var h16_path := "res://" + String(sm.get("head16_sheet", sm.get("head8_sheet", "")))
				if ResourceLoader.exists(h16_path):
					head8_texture = load(h16_path)
				var c4_path := "res://" + String(sm.get("counter4_sheet", ""))
				if ResourceLoader.exists(c4_path):
					counter4_texture = load(c4_path)
				var i8_path := "res://" + String(sm.get("idle8_sheet", ""))
				if ResourceLoader.exists(i8_path):
					idle8_texture = load(i8_path)
				var g4_path := "res://" + String(sm.get("guard4_sheet", ""))
				if ResourceLoader.exists(g4_path):
					guard4_texture = load(g4_path)

	# Preload close-up Cut-In textures (Camera 2 fallback for chest/head)
	var closeups := {
		"body": "res://assets/sprites/sakura_body.png",
		"solar_f2": "res://assets/sprites/sakura_torso_solar_f2.png",
		"liver_f2": "res://assets/sprites/sakura_torso_liver_f2.png",
		"stomach_f2": "res://assets/sprites/sakura_torso_stomach_f2.png",
		"lower_f2": "res://assets/sprites/sakura_torso_lower_f2.png",
		"navel_f2": "res://assets/sprites/sakura_torso_navel_f2.png",
		"spleen_f2": "res://assets/sprites/sakura_torso_spleen_f2.png",
		"oblique_f2": "res://assets/sprites/sakura_torso_oblique_f2.png",
		"lean_exhale": "res://assets/sprites/sakura_lean_exhale.png",
		"lean_gag": "res://assets/sprites/sakura_lean_gag.png",
		"lean_wince": "res://assets/sprites/sakura_lean_wince.png",
		"head_up": "res://assets/sprites/sakura_head_up.png",
		"head_turn_left": "res://assets/sprites/sakura_head_turn_left.png",
		"head_turn_right": "res://assets/sprites/sakura_head_turn_right.png",
	}
	for ck in closeups.keys():
		if ResourceLoader.exists(closeups[ck]):
			closeup_textures[ck] = load(closeups[ck])

func _build_pure_2d_rig() -> void:
	sprite_root = Node2D.new()
	sprite_root.name = "Pure2DSpriteRoot"
	add_child(sprite_root)

	pose_sprite = Sprite2D.new()
	pose_sprite.name = "SakuraPoseSprite2D"
	pose_sprite.centered = true
	pose_sprite.z_index = 10
	sprite_root.add_child(pose_sprite)

	for z_name in ZONE_NAME_TO_ID.keys():
		var z_id: int = int(ZONE_NAME_TO_ID[z_name])
		var hb := HitboxPart.new()
		hb.name = "HB_%s" % z_name
		hb.zone_id = z_id
		hb.hit_priority = 100 if z_name.begins_with("GUARD_") else 50
		hb.ellipse_radii = Vector2(36.0, 30.0)
		hb.z_index = 40
		sprite_root.add_child(hb)
		hitboxes.append(hb)
		_zone_hb_map[z_id] = hb

func set_pose(pose_name: String, _blend_speed: float = 13.0) -> void:
	active_logical_pose = pose_name
	if POSE_TO_KEYFRAME.has(pose_name):
		var pair: Array = POSE_TO_KEYFRAME[pose_name]
		active_keyframe = String(pair[0])
		pose_flip_x = bool(pair[1])
	elif pose_catalog.has(pose_name):
		active_keyframe = pose_name
		pose_flip_x = false
	else:
		active_keyframe = "pose_idle"
		pose_flip_x = false
	_sync_pose_sprite_and_hitboxes()

func set_expression(expr: BishoujoFace.Mood, force_random: bool = true) -> void:
	var logical := ""
	match expr:
		BishoujoFace.Mood.AB_GRIT, BishoujoFace.Mood.GRIMACE:
			logical = "ab_grit"
		BishoujoFace.Mood.AB_EXHALE_BURST:
			logical = "ab_exhale_burst"
		BishoujoFace.Mood.AB_WHEEZE_LOCK:
			logical = "ab_wheeze_lock"
		BishoujoFace.Mood.AB_HOLLOW_GASP:
			logical = "ab_hollow_gasp"
		BishoujoFace.Mood.AB_GASP, BishoujoFace.Mood.WINDED:
			logical = "ab_gasp"
		BishoujoFace.Mood.AB_GAG_HEAVE:
			logical = "ab_gag_heave"
		BishoujoFace.Mood.AB_NAUSEA:
			logical = "ab_nausea"
		BishoujoFace.Mood.AB_SHOCK, BishoujoFace.Mood.LIVER_AGONY:
			logical = "ab_shock"
		BishoujoFace.Mood.TEARY:
			logical = "teary"
		BishoujoFace.Mood.DIZZY, BishoujoFace.Mood.KO:
			logical = "dizzy"
		_:
			_face_logical_key = ""
			return

	if force_random or _face_logical_key != logical:
		var prev_v := face_variant
		var next_v := randi() % 3
		if _face_logical_key == logical and next_v == prev_v:
			next_v = (prev_v + 1 + (randi() % 2)) % 3
		face_variant = next_v
	_face_logical_key = logical

func set_face_physiology(pallor: float, flush: float) -> void:
	face_pallor = clampf(pallor, 0.0, 1.0)
	face_flush = clampf(flush, 0.0, 1.0)

func set_hitbox_debug(enabled: bool) -> void:
	for hb in hitboxes:
		hb.debug_visible = enabled

func clear_all_dents() -> void:
	spring_pos = Vector2.ZERO
	spring_vel = Vector2.ZERO
	spring_rot = 0.0
	spring_vrot = 0.0
	squash = Vector2.ONE
	impact_flash = 0.0
	cutin_active = false
	cutin_timer = 0.0

func trigger_cutin(torso_key: String, face_key: String, caption: String, duration: float = 0.95) -> void:
	cutin_active = true
	cutin_timer = 0.0
	cutin_dur = duration
	cutin_sheet_key = ""
	cutin_frame_idx = 0
	cutin_torso_key = torso_key
	cutin_face_key = face_key
	cutin_caption = caption
	queue_redraw()

func trigger_ab10_cutin(zone_name: String, is_heavy: bool = true, start_frame: int = 0) -> void:
	# Backward-compatible alias -> routes to windowless 16-frame slow-motion in-place player!
	trigger_ab16_slowmo(zone_name, is_heavy, start_frame)

func trigger_ab16_slowmo(zone_name: String, is_counter_or_special: bool = false, start_frame: int = 0) -> void:
	if not ZONE_TO_AB16_KEY.has(zone_name):
		return
	var ab_key: String = ZONE_TO_AB16_KEY[zone_name]
	if not ab16_textures.has(ab_key):
		return
	cutin_active = true
	cutin_kind = "ab32"
	cutin_cols = 8
	cutin_rows = 4
	cutin_timer = 0.0
	cutin_sheet_key = ab_key
	cutin_torso_key = ab_key
	cutin_start_frame = clampi(start_frame * 2, 0, 31)
	cutin_frame_idx = cutin_start_frame
	var mult := pacing_mult * (1.18 if is_counter_or_special else 1.0)
	cutin_frame_ms = []
	var total_ms := 0.0
	for i in range(AB32_FRAME_MS.size()):
		var ms := float(AB32_FRAME_MS[i]) * mult
		cutin_frame_ms.append(ms)
		if i >= cutin_start_frame:
			total_ms += ms
	cutin_dur = maxf(0.55, total_ms / 1000.0)
	if pose_sprite != null:
		pose_sprite.visible = false
	queue_redraw()

func trigger_head8_slowmo(is_counter: bool = false) -> void:
	if head8_texture == null:
		return
	cutin_active = true
	cutin_kind = "head16"
	cutin_cols = 4
	cutin_rows = 4
	cutin_timer = 0.0
	cutin_sheet_key = "head16"
	cutin_start_frame = 0
	cutin_frame_idx = 0
	var mult := pacing_mult * (1.16 if is_counter else 1.0)
	cutin_frame_ms = []
	var total_ms := 0.0
	for ms_raw in HEAD16_FRAME_MS:
		var ms := float(ms_raw) * mult
		cutin_frame_ms.append(ms)
		total_ms += ms
	cutin_dur = maxf(0.45, total_ms / 1000.0)
	if pose_sprite != null:
		pose_sprite.visible = false
	queue_redraw()

func get_cutin_frame() -> int:
	if cutin_sheet_key == "":
		return 0
	var acc := 0.0
	var ms := cutin_timer * 1000.0
	for i in range(cutin_start_frame, cutin_frame_ms.size()):
		acc += float(cutin_frame_ms[i])
		if ms < acc:
			return i
	return cutin_frame_ms.size() - 1

func trigger_zone_impact(zone_id: int, _global_hit_pos: Vector2 = Vector2.ZERO, is_heavy: bool = false, punch_dir: Vector2 = Vector2.ZERO) -> void:
	if _zone_hb_map.has(zone_id):
		(_zone_hb_map[zone_id] as HitboxPart).trigger_hit_flash()

	# F10+ Combo Cancel
	if cutin_active and ((cutin_kind == "ab16" and cutin_frame_idx >= 9) or (cutin_kind == "head8" and cutin_frame_idx >= 5)):
		cutin_active = false
		if pose_sprite != null:
			pose_sprite.visible = true

	var dir := punch_dir.normalized() if punch_dir.length_squared() > 0.01 else Vector2(0.0, -0.3)
	var imp := 240.0 if is_heavy else 120.0
	spring_vel += Vector2(dir.x * imp, (95.0 if is_heavy else 45.0))
	spring_vrot += dir.x * (0.65 if is_heavy else 0.30)
	squash = Vector2(1.06, 0.94) if is_heavy else Vector2(1.03, 0.97)
	impact_flash = 1.0 if is_heavy else 0.55

	# "1 為主、2 為輔": Heavy Abdominal -> 16-Frame Slow-Mo; Heavy Head -> 8-Frame Slow-Mo; Light Jabs stay on Live2D Base!
	if not is_heavy:
		return
	match zone_id:
		BodyZone.ZoneId.UPPER_ABDOMEN:
			trigger_ab16_slowmo("UPPER_ABDOMEN", false)
		BodyZone.ZoneId.NAVEL_CENTER:
			trigger_ab16_slowmo("NAVEL_CENTER", false)
		BodyZone.ZoneId.STOMACH:
			trigger_ab16_slowmo("STOMACH", false)
		BodyZone.ZoneId.LOWER_ABDOMEN:
			trigger_ab16_slowmo("LOWER_ABDOMEN", false)
		BodyZone.ZoneId.LIVER_FLANK:
			trigger_ab16_slowmo("LIVER_FLANK", false)
		BodyZone.ZoneId.SPLEEN_FLANK:
			trigger_ab16_slowmo("SPLEEN_FLANK", false)
		BodyZone.ZoneId.OBLIQUE_LOW:
			trigger_ab16_slowmo("OBLIQUE_LOW", false)
		BodyZone.ZoneId.CHIN, BodyZone.ZoneId.FACE_CENTER, BodyZone.ZoneId.TEMPLE_RIGHT, BodyZone.ZoneId.TEMPLE_LEFT:
			trigger_head8_slowmo(false)

func trigger_telegraph_flash(local_pos: Vector2, color: Color = Color(1.0, 0.88, 0.22)) -> void:
	_telegraph_pos = local_pos
	_telegraph_color = color
	_telegraph_flash = 1.0
	queue_redraw()

func set_shiver(amount: float) -> void:
	_shiver_intensity = amount

func query_hitbox_at(global_pt: Vector2) -> HitboxPart:
	var best: HitboxPart = null
	var best_priority: int = -9999
	for hb in hitboxes:
		if hb.contains_global_point(global_pt):
			if hb.hit_priority > best_priority:
				best_priority = hb.hit_priority
				best = hb
	if best != null:
		return best
	var near: HitboxPart = null
	var best_d2: float = 1.75
	for hb in hitboxes:
		if bool(BodyZone.get_info(hb.zone_id).get("is_guard", false)):
			continue
		var lp := hb.to_local(global_pt)
		var rx := maxf(hb.ellipse_radii.x, 1.0)
		var ry := maxf(hb.ellipse_radii.y, 1.0)
		var d2 := (lp.x * lp.x) / (rx * rx) + (lp.y * lp.y) / (ry * ry)
		if d2 < best_d2:
			best_d2 = d2
			near = hb
	return near

func update_hover(global_pt: Vector2) -> HitboxPart:
	var best := query_hitbox_at(global_pt)
	for hb in hitboxes:
		hb.set_hovered(hb == best)
	return best

func update_rig(delta: float, breath_expansion: float, _is_winded: bool, is_ko: bool, _lucidity: float = 100.0) -> void:
	_time += delta
	var dt := minf(delta, 0.05)

	# 2D Spring-damper recoil & squash recovery
	spring_vel += (-220.0 * spring_pos - 18.0 * spring_vel) * dt
	spring_pos += spring_vel * dt
	spring_vrot += (-240.0 * spring_rot - 19.0 * spring_vrot) * dt
	spring_rot = clampf(spring_rot + spring_vrot * dt, -0.28, 0.28)
	squash = squash.lerp(Vector2.ONE, clampf(dt * 16.0, 0.0, 1.0))

	if impact_flash > 0.0:
		impact_flash = maxf(0.0, impact_flash - dt * 4.5)
	if _telegraph_flash > 0.0:
		_telegraph_flash = maxf(0.0, _telegraph_flash - dt * 3.2)
		queue_redraw()
	if cutin_active:
		cutin_timer += dt
		if cutin_sheet_key != "":
			cutin_frame_idx = get_cutin_frame()
		if cutin_timer >= cutin_dur:
			cutin_active = false
			if pose_sprite != null:
				pose_sprite.visible = true
		queue_redraw()

	_apply_pose(dt, breath_expansion, is_ko)

func _apply_pose(_dt: float, breath_expansion: float, is_ko: bool) -> void:
	var cfg: Dictionary = pose_catalog.get(active_keyframe, {})
	var off_arr: Array = cfg.get("offset", [0.0, 38.0])
	var bob_y := 0.0 if is_ko else sin(_time * 6.0) * 5.0
	var sway_x := 0.0 if is_ko else cos(_time * 3.0) * 9.0
	var shiv_x := sin(_time * 52.0) * _shiver_intensity * 5.5

	sprite_root.position = Vector2(
		float(off_arr[0]) + sway_x + spring_pos.x + shiv_x,
		float(off_arr[1]) + bob_y + spring_pos.y
	)
	sprite_root.rotation = spring_rot + (0.0 if is_ko else cos(_time * 3.0) * 0.012)
	var breath_sy := 1.0 if is_ko else (1.0 + (breath_expansion - 0.5) * 0.022)
	sprite_root.scale = Vector2(squash.x, squash.y * breath_sy)
	_sync_pose_sprite_and_hitboxes()

func _sync_pose_sprite_and_hitboxes() -> void:
	if pose_sprite == null:
		return
	var cfg: Dictionary = pose_catalog.get(active_keyframe, {})
	var tex: Texture2D = pose_textures.get(active_keyframe, master_guard_texture)
	if tex != null:
		pose_sprite.texture = tex
	var base_size := tex.get_size() if tex != null else Vector2(864.0, 1152.0)
	var pose_sc := float(cfg.get("scale", 0.95)) * fighter_scale * 0.66
	pose_sprite.scale = Vector2(pose_sc, pose_sc)
	pose_sprite.flip_h = pose_flip_x
	pose_sprite.modulate = Color(1.0 + impact_flash * 0.22, 1.0 + impact_flash * 0.14, 1.0 + impact_flash * 0.14, 1.0)

	var draw_w := base_size.x * pose_sc
	var draw_h := base_size.y * pose_sc
	var zones_cfg: Dictionary = cfg.get("zones", {})
	for z_name in ZONE_NAME_TO_ID.keys():
		var z_id: int = int(ZONE_NAME_TO_ID[z_name])
		var hb: HitboxPart = _zone_hb_map.get(z_id)
		if hb == null or not zones_cfg.has(z_name):
			continue
		var arr: Array = zones_cfg[z_name]
		var u := 1.0 - float(arr[0]) if pose_flip_x else float(arr[0])
		var v := float(arr[1])
		hb.position = Vector2((u - 0.5) * draw_w, (v - 0.5) * draw_h)
		hb.ellipse_radii = Vector2(float(arr[2]) * draw_w, float(arr[3]) * draw_h)
		hb.hit_priority = int(arr[4])

func get_abdomen_bottom_screen_y() -> float:
	var hb: HitboxPart = _zone_hb_map.get(BodyZone.ZoneId.LOWER_ABDOMEN)
	if hb == null:
		return 0.0
	return hb.global_position.y + hb.ellipse_radii.y

func _draw() -> void:
	if _telegraph_flash > 0.0:
		var r := 26.0 + (1.0 - _telegraph_flash) * 58.0
		var col := Color(_telegraph_color.r, _telegraph_color.g, _telegraph_color.b, _telegraph_flash)
		var pts := PackedVector2Array()
		for i in range(8):
			var a := float(i) * (TAU / 8.0)
			var rad := r if (i % 2 == 0) else r * 0.28
			pts.append(_telegraph_pos + Vector2(cos(a) * rad, sin(a) * rad))
		draw_colored_polygon(pts, col)

	# Windowless, Borderless In-Place Transparent 16-Frame / 8-Frame Slow-Motion Sakuga (ZERO Popup Box!)
	if cutin_active:
		var sheet_tex: Texture2D = head8_texture if cutin_kind == "head16" else ab16_textures.get(cutin_sheet_key, null)
		if sheet_tex != null:
			var alpha := clampf(minf(cutin_timer / 0.045, (cutin_dur - cutin_timer) / 0.11), 0.0, 1.0)
			var sz := sheet_tex.get_size()
			var fw := sz.x / float(cutin_cols)
			var fh := sz.y / float(cutin_rows)
			var f_idx := get_cutin_frame()
			var src := Rect2(float(f_idx % cutin_cols) * fw, float(int(f_idx / cutin_cols)) * fh, fw, fh)
			var draw_h := 1150.0 * fighter_scale
			var draw_w := draw_h * (fw / fh)
			var dst := Rect2(Vector2(-draw_w * 0.5, -draw_h * 0.5 + 140.0) + spring_pos * 0.24, Vector2(draw_w, draw_h))
			draw_texture_rect_region(sheet_tex, dst, src, Color(1.0 + impact_flash * 0.18, 1.0 + impact_flash * 0.12, 1.0 + impact_flash * 0.12, alpha))
