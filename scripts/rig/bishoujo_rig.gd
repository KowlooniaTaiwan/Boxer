class_name BishoujoRig
extends Node2D

## Close-up waist-up 3/4 bladed orthodox boxing rig for Sakura.
## Uses a single seamless SkinnedTorso mesh + 2.5D foreshortened BoxingArm limbs
## (elbows tucked tight to the ribs, upright clenched gloves with Z-foreshortening)
## matching authentic boxing game posture (Punch-Out!! / Hajime no Ippo).

const SKIN := Color(1.0, 0.87, 0.80)
const SKIN_SHADOW := Color(0.88, 0.68, 0.62, 0.72)
const HAIR_MAIN := Color(0.92, 0.34, 0.46)
const HAIR_SHADOW := Color(0.68, 0.19, 0.32, 0.80)
const HAIR_HIGHLIGHT := Color(1.0, 0.74, 0.80, 0.72)
const TOP_TRIM := Color(0.98, 0.78, 0.26)

var pelvis_root: Node2D
var torso: SkinnedTorso

var neck: Node2D
var head: Node2D
var twintail_r: Node2D
var twintail_l: Node2D
var face: BishoujoFace

var arm_r: BoxingArm # Rear right arm (screen-left): elbow tucked over liver, glove by right cheek
var arm_l: BoxingArm # Lead left arm (screen-right): elbow tucked, glove forward with foreshortening

# Dynamic Hitbox nodes synced to exact skinned torso & 2.5D arm coordinates every frame
var _hb_upper_ab: HitboxPart
var _hb_lower_ab: HitboxPart
var _hb_liver: HitboxPart
var _hb_spleen: HitboxPart
var _hb_guard_r: HitboxPart
var _hb_guard_l: HitboxPart
var _hb_sh_r: HitboxPart
var _hb_sh_l: HitboxPart

var part_shapes: Dictionary = {}
var hitboxes: Array[HitboxPart] = []

var current_pose: Dictionary = {}
var target_pose: Dictionary = {}
var pose_blend_speed: float = 14.0

var _time: float = 0.0
var _hair_vel_r: float = 0.0
var _hair_angle_r: float = 0.0
var _hair_vel_l: float = 0.0
var _hair_angle_l: float = 0.0
var _prev_head_x: float = 0.0
var _blink_timer: float = 2.4
var _telegraph_flash: float = 0.0
var _telegraph_color: Color = Color(1.0, 0.88, 0.22)
var _telegraph_pos: Vector2 = Vector2.ZERO
var _shiver_intensity: float = 0.0

# Authentic 2.5D Boxing Pose Format (direct elbow & glove coordinates in torso space!)
const BASE_POSE: Dictionary = {
	"pelvis_x": 0.0,
	"pelvis_y": 0.0,
	"pelvis_rot": 0.0,
	"lower_ab_rot": 0.0,
	"lower_ab_squash": 1.0,
	"upper_ab_rot": 0.0,
	"upper_ab_squash": 1.0,
	"flank_r_crunch": 0.0,
	"flank_l_crunch": 0.0,
	"chest_rot": 0.0,
	"chest_y_off": 0.0,
	"neck_rot": 0.0,
	"head_rot": -0.04,
	"head_y_off": 6.0,
	# Rear right arm (screen-left): elbow tucked tight over right ribs, glove upright by right cheek!
	"er_x": -54.0, "er_y": -26.0,
	"gr_x": -46.0, "gr_y": -104.0, "gr_s": 1.02,
	# Lead left arm (screen-right): elbow tucked, lead glove forward & slightly lower with foreshortening!
	"el_x": 58.0, "el_y": -30.0,
	"gl_x": 52.0, "gl_y": -86.0, "gl_s": 1.18,
}

const NAMED_POSES: Dictionary = {
	# 1. Authentic Orthodox Boxing Stance (compact elbows, upright gloves!)
	"idle_balanced": {
		"er_x": -54.0, "er_y": -26.0, "gr_x": -46.0, "gr_y": -104.0, "gr_s": 1.02,
		"el_x": 58.0,  "el_y": -30.0, "gl_x": 52.0,  "gl_y": -86.0,  "gl_s": 1.18,
		"head_rot": -0.04, "head_y_off": 6.0,
	},
	# 2. Tight Peek-a-Boo High Guard (gloves shield face/nose -> ABDOMEN WIDE OPEN!)
	"guard_high": {
		"er_x": -38.0, "er_y": -44.0, "gr_x": -22.0, "gr_y": -120.0, "gr_s": 1.12,
		"el_x": 42.0,  "el_y": -44.0, "gl_x": 24.0,  "gl_y": -118.0, "gl_s": 1.22,
		"head_y_off": 10.0,
	},
	# 3. Body / Solar Plexus Guard (gloves drop to cover ribs -> HEAD & CHIN OPEN!)
	"guard_chest": {
		"er_x": -46.0, "er_y": -14.0, "gr_x": -22.0, "gr_y": -44.0, "gr_s": 1.00,
		"el_x": 48.0,  "el_y": -14.0, "gl_x": 24.0,  "gl_y": -44.0, "gl_s": 1.12,
		"upper_ab_squash": 0.94, "chest_y_off": 6.0,
	},
	# 4. Liver Clamp Guard (right elbow clamped tight against liver flank)
	"guard_liver": {
		"er_x": -36.0, "er_y": -16.0, "gr_x": -32.0, "gr_y": -64.0, "gr_s": 1.02,
		"el_x": 56.0,  "el_y": -32.0, "gl_x": 46.0,  "gl_y": -102.0, "gl_s": 1.16,
		"flank_r_crunch": 0.16,
	},
	# 5. Guard Broken (arms knocked wide open!)
	"guard_open": {
		"er_x": -78.0, "er_y": -48.0, "gr_x": -96.0, "gr_y": -82.0, "gr_s": 0.95,
		"el_x": 82.0,  "el_y": -48.0, "gl_x": 100.0, "gl_y": -82.0, "gl_s": 1.02,
		"chest_y_off": 4.0, "head_rot": 0.10,
	},

	# === DISTINCT PHYSIOLOGICAL HIT REACTION POSES ===
	"solar_plexus": {
		"pelvis_y": 24.0,
		"lower_ab_rot": 0.04, "lower_ab_squash": 0.88,
		"upper_ab_rot": 0.08, "upper_ab_squash": 0.64,
		"chest_rot": 0.10, "chest_y_off": 24.0,
		"neck_rot": 0.08, "head_rot": 0.12, "head_y_off": 26.0,
		"er_x": -48.0, "er_y": -8.0,  "gr_x": -20.0, "gr_y": -34.0, "gr_s": 0.98,
		"el_x": 50.0,  "el_y": -8.0,  "gl_x": 22.0,  "gl_y": -34.0, "gl_s": 1.08,
	},
	"lower_gut": {
		"pelvis_y": 64.0, "pelvis_rot": -0.07,
		"lower_ab_squash": 0.68, "upper_ab_squash": 0.92,
		"chest_y_off": 14.0, "head_y_off": 12.0, "head_rot": -0.08,
		"er_x": -62.0, "er_y": -28.0, "gr_x": -66.0, "gr_y": -92.0, "gr_s": 1.00,
		"el_x": 66.0,  "el_y": -28.0, "gl_x": 70.0,  "gl_y": -92.0, "gl_s": 1.12,
	},
	"liver_wince": {
		"pelvis_x": 14.0, "pelvis_y": 12.0,
		"flank_r_crunch": 0.36, "upper_ab_rot": -0.14,
		"er_x": -42.0, "er_y": -16.0, "gr_x": -34.0, "gr_y": -64.0, "gr_s": 1.00,
		"el_x": 62.0,  "el_y": -28.0, "gl_x": 58.0,  "gl_y": -82.0, "gl_s": 1.14,
	},
	"liver_agony": {
		"pelvis_x": -18.0, "pelvis_y": 82.0, "pelvis_rot": -0.20,
		"lower_ab_rot": -0.22, "lower_ab_squash": 0.80,
		"upper_ab_rot": -0.32, "upper_ab_squash": 0.74,
		"flank_r_crunch": 0.88,
		"chest_rot": -0.28, "chest_y_off": 24.0,
		"head_rot": -0.26, "head_y_off": 20.0,
		"er_x": -34.0, "er_y": -4.0,  "gr_x": -16.0, "gr_y": -28.0, "gr_s": 0.98,
		"el_x": 74.0,  "el_y": -12.0, "gl_x": 86.0,  "gl_y": 12.0,  "gl_s": 1.06,
	},
	"spleen_crunch": {
		"pelvis_x": -16.0, "pelvis_y": 18.0,
		"upper_ab_rot": 0.24, "flank_l_crunch": 0.78,
		"chest_rot": 0.20, "head_rot": 0.16,
		"er_x": -64.0, "er_y": -16.0, "gr_x": -66.0, "gr_y": -60.0, "gr_s": 0.98,
		"el_x": 38.0,  "el_y": -10.0, "gl_x": 22.0,  "gl_y": -38.0, "gl_s": 1.12,
	},
	"chin_whip": {
		"pelvis_y": -6.0,
		"upper_ab_rot": 0.14, "chest_rot": 0.16,
		"neck_rot": 0.34, "head_rot": 0.48, "head_y_off": -10.0,
		"er_x": -68.0, "er_y": -32.0, "gr_x": -78.0, "gr_y": -84.0, "gr_s": 0.96,
		"el_x": 72.0,  "el_y": -32.0, "gl_x": 82.0,  "gl_y": -84.0, "gl_s": 1.08,
	},
	"nose_snap": {
		"pelvis_y": -4.0,
		"chest_y_off": -6.0, "head_y_off": -12.0, "head_rot": -0.05,
		"er_x": -44.0, "er_y": -44.0, "gr_x": -28.0, "gr_y": -122.0, "gr_s": 1.08,
		"el_x": 46.0,  "el_y": -44.0, "gl_x": 30.0,  "gl_y": -120.0, "gl_s": 1.18,
	},
	"temple_left": {
		"pelvis_x": -34.0, "pelvis_y": 16.0, "pelvis_rot": -0.14,
		"upper_ab_rot": -0.18, "chest_rot": -0.20, "head_rot": -0.36,
		"er_x": -76.0, "er_y": -36.0, "gr_x": -88.0, "gr_y": -88.0, "gr_s": 0.95,
		"el_x": 54.0,  "el_y": -28.0, "gl_x": 48.0,  "gl_y": -94.0, "gl_s": 1.14,
	},
	"temple_right": {
		"pelvis_x": 34.0, "pelvis_y": 16.0, "pelvis_rot": 0.14,
		"upper_ab_rot": 0.18, "chest_rot": 0.20, "head_rot": 0.36,
		"er_x": -52.0, "er_y": -28.0, "gr_x": -46.0, "gr_y": -98.0, "gr_s": 1.02,
		"el_x": 78.0,  "el_y": -36.0, "gl_x": 92.0,  "gl_y": -88.0, "gl_s": 1.08,
	},
	"guard_left": {
		"el_x": 64.0, "el_y": -34.0, "gl_x": 62.0, "gl_y": -92.0, "gl_s": 1.05,
		"chest_rot": -0.05,
	},
	"guard_right": {
		"er_x": -62.0, "er_y": -30.0, "gr_x": -56.0, "gr_y": -108.0, "gr_s": 0.92,
		"chest_rot": 0.05,
	},
	"ko_down": {
		"pelvis_y": 165.0, "pelvis_rot": 0.38,
		"upper_ab_rot": 0.25, "chest_rot": 0.32, "head_rot": 0.55,
		"er_x": -80.0, "er_y": -16.0, "gr_x": -96.0, "gr_y": 18.0, "gr_s": 0.96,
		"el_x": 84.0,  "el_y": -16.0, "gl_x": 98.0,  "gl_y": 18.0, "gl_s": 1.04,
	},

	# === AUTHENTIC TELEGRAPH & STRIKE POSES (Opposite hand stays glued to chin!) ===
	"telegraph_jab": {
		"pelvis_x": 12.0, "chest_rot": 0.08,
		"er_x": -50.0, "er_y": -28.0, "gr_x": -38.0, "gr_y": -110.0, "gr_s": 1.04,
		"el_x": 64.0,  "el_y": -36.0, "gl_x": 68.0,  "gl_y": -96.0,  "gl_s": 1.12,
	},
	"strike_jab": {
		"pelvis_x": -10.0, "pelvis_y": 8.0, "chest_rot": -0.16,
		"er_x": -48.0, "er_y": -28.0, "gr_x": -36.0, "gr_y": -112.0, "gr_s": 1.00,
		"el_x": 42.0,  "el_y": -64.0, "gl_x": 14.0,  "gl_y": -92.0,  "gl_s": 2.05,
	},
	"telegraph_hook": {
		# Rear right hand cocks back -> opens liver flank wide for counter!
		"pelvis_x": -28.0, "pelvis_y": 10.0, "chest_rot": -0.22, "head_rot": -0.10,
		"er_x": -86.0, "er_y": -36.0, "gr_x": -96.0, "gr_y": -92.0,  "gr_s": 1.18,
		"el_x": 52.0,  "el_y": -32.0, "gl_x": 40.0,  "gl_y": -108.0, "gl_s": 1.16,
	},
	"strike_hook": {
		"pelvis_x": 26.0, "pelvis_y": 14.0, "chest_rot": 0.24,
		"er_x": -22.0, "er_y": -56.0, "gr_x": 22.0,  "gr_y": -90.0,  "gr_s": 2.15,
		"el_x": 58.0,  "el_y": -24.0, "gl_x": 44.0,  "gl_y": -108.0, "gl_s": 1.08,
	},
	"telegraph_uppercut": {
		# Deep inhale dip -> solar plexus wide open for INHALE COUNTER!
		"pelvis_y": 30.0, "upper_ab_squash": 1.08, "chest_y_off": -6.0,
		"er_x": -68.0, "er_y": 8.0,   "gr_x": -66.0, "gr_y": -22.0,  "gr_s": 1.24,
		"el_x": 56.0,  "el_y": -34.0, "gl_x": 42.0,  "gl_y": -110.0, "gl_s": 1.15,
	},
	"strike_uppercut": {
		"pelvis_y": -14.0, "chest_rot": 0.20,
		"er_x": -24.0, "er_y": -32.0, "gr_x": -6.0,  "gr_y": -120.0, "gr_s": 2.20,
		"el_x": 56.0,  "el_y": -28.0, "gl_x": 44.0,  "gl_y": -106.0, "gl_s": 1.06,
	},
}

func _ready() -> void:
	current_pose = BASE_POSE.duplicate()
	target_pose = BASE_POSE.duplicate()
	_build_skeleton_and_parts()
	set_pose("idle_balanced", 20.0)
	_apply_pose(0.0, 0.5)

func set_pose(pose_name: String, blend_speed: float = 14.0) -> void:
	var merged := BASE_POSE.duplicate()
	if NAMED_POSES.has(pose_name):
		var overrides: Dictionary = NAMED_POSES[pose_name]
		for k in overrides.keys():
			merged[k] = overrides[k]
	target_pose = merged
	pose_blend_speed = blend_speed

func set_expression(expr: BishoujoFace.Mood) -> void:
	if face != null:
		face.mood = expr

func set_hitbox_debug(enabled: bool) -> void:
	for hb in hitboxes:
		hb.debug_visible = enabled

func clear_all_dents() -> void:
	if torso != null:
		torso.clear_dents()
	for shapes_arr in part_shapes.values():
		for ps in shapes_arr:
			if ps is DeformablePart:
				ps.clear_dents()

func trigger_zone_impact(zone_id: int, global_hit_pos: Vector2 = Vector2.ZERO, is_heavy: bool = false, punch_dir: Vector2 = Vector2.ZERO) -> void:
	var impact_pos := global_hit_pos
	for hb in hitboxes:
		if hb.zone_id == zone_id:
			hb.trigger_hit_flash()
			if impact_pos == Vector2.ZERO:
				impact_pos = hb.global_position

	if zone_id in [BodyZone.ZoneId.UPPER_ABDOMEN, BodyZone.ZoneId.LOWER_ABDOMEN, BodyZone.ZoneId.LIVER_FLANK, BodyZone.ZoneId.SPLEEN_FLANK]:
		var soft := 1.28 if zone_id in [BodyZone.ZoneId.LIVER_FLANK, BodyZone.ZoneId.SPLEEN_FLANK] else 1.20
		torso.apply_dent(impact_pos, is_heavy, punch_dir, soft)
	elif zone_id in [BodyZone.ZoneId.GUARD_RIGHT, BodyZone.ZoneId.SHOULDER_RIGHT]:
		arm_r.trigger_impact()
	elif zone_id in [BodyZone.ZoneId.GUARD_LEFT, BodyZone.ZoneId.SHOULDER_LEFT]:
		arm_l.trigger_impact()
	elif part_shapes.has(zone_id):
		for ps in part_shapes[zone_id]:
			if ps is DeformablePart:
				ps.apply_dent(impact_pos, is_heavy, punch_dir)

	if zone_id in [BodyZone.ZoneId.CHIN, BodyZone.ZoneId.TEMPLE_LEFT, BodyZone.ZoneId.TEMPLE_RIGHT, BodyZone.ZoneId.FACE_CENTER]:
		_hair_vel_r += 11.0 if is_heavy else 8.0
		_hair_vel_l -= 11.0 if is_heavy else 8.0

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
	return best

func update_hover(global_pt: Vector2) -> HitboxPart:
	var best := query_hitbox_at(global_pt)
	for hb in hitboxes:
		hb.set_hovered(hb == best)
	return best

func update_rig(delta: float, breath_expansion: float, is_winded: bool, is_ko: bool) -> void:
	_time += delta
	var t := clampf(delta * pose_blend_speed, 0.0, 1.0)
	for k in BASE_POSE.keys():
		current_pose[k] = lerpf(float(current_pose[k]), float(target_pose[k]), t)

	_blink_timer -= delta
	if face != null:
		face.sweat_amount = 1.0 if is_winded else 0.0
		if _blink_timer <= 0.0:
			_blink_timer = randf_range(2.2, 4.5)
		face.blink_amount = 1.0 if _blink_timer < 0.11 else 0.0

	if _telegraph_flash > 0.0:
		_telegraph_flash = maxf(0.0, _telegraph_flash - delta * 3.2)
		queue_redraw()

	_apply_pose(delta, breath_expansion, is_ko)

func _apply_pose(delta: float, breath_expansion: float, is_ko: bool = false) -> void:
	var bob_y := 0.0 if is_ko else sin(_time * 6.4) * 5.0
	var sway_x := 0.0 if is_ko else cos(_time * 3.2) * 7.5
	var shiver_x := sin(_time * 48.0) * _shiver_intensity * 4.0

	pelvis_root.position = Vector2(
		float(current_pose["pelvis_x"]) + sway_x + shiver_x,
		float(current_pose["pelvis_y"]) + bob_y
	)

	torso.spine_pelvis_rot = float(current_pose["pelvis_rot"])
	torso.spine_lower_rot = float(current_pose["lower_ab_rot"])
	torso.spine_upper_rot = float(current_pose["upper_ab_rot"])
	torso.spine_chest_rot = float(current_pose["chest_rot"])
	torso.lower_squash = float(current_pose["lower_ab_squash"])
	torso.upper_squash = float(current_pose["upper_ab_squash"])
	torso.chest_y_off = float(current_pose["chest_y_off"])
	torso.flank_r_crunch = float(current_pose["flank_r_crunch"])
	torso.flank_l_crunch = float(current_pose["flank_l_crunch"])
	torso.breath_exp = breath_expansion
	torso.queue_redraw()

	var cum_chest_rot := torso.spine_pelvis_rot + torso.spine_lower_rot + torso.spine_upper_rot + torso.spine_chest_rot
	neck.position = torso.get_skinned_anchor(Vector2(2.0, -116.0))
	neck.rotation = cum_chest_rot + float(current_pose["neck_rot"])
	head.position = Vector2(0.0, -30.0 + float(current_pose["head_y_off"]))
	head.rotation = float(current_pose["head_rot"])

	# Drive 2.5D foreshortened boxing arms directly from shoulder anchors + elbow/glove targets!
	var sh_r_anchor := torso.get_skinned_anchor(Vector2(-42.0, -96.0))
	var sh_l_anchor := torso.get_skinned_anchor(Vector2(45.0, -94.0))
	var g_bob := 0.0 if is_ko else sin(_time * 6.4 + 0.5) * 3.0

	arm_r.shoulder_pos = sh_r_anchor
	arm_r.elbow_pos = Vector2(float(current_pose["er_x"]), float(current_pose["er_y"]) + g_bob * 0.5)
	arm_r.glove_pos = Vector2(float(current_pose["gr_x"]), float(current_pose["gr_y"]) + g_bob)
	arm_r.glove_scale = float(current_pose["gr_s"])
	arm_r.queue_redraw()

	arm_l.shoulder_pos = sh_l_anchor
	arm_l.elbow_pos = Vector2(float(current_pose["el_x"]), float(current_pose["el_y"]) - g_bob * 0.5)
	arm_l.glove_pos = Vector2(float(current_pose["gl_x"]), float(current_pose["gl_y"]) - g_bob)
	arm_l.glove_scale = float(current_pose["gl_s"])
	arm_l.queue_redraw()

	# Sync hitboxes to exact live torso & glove/shoulder positions!
	_hb_lower_ab.position = torso.get_skinned_anchor(Vector2(4.0, 6.0))
	_hb_upper_ab.position = torso.get_skinned_anchor(Vector2(4.0, -30.0))
	_hb_liver.position = torso.get_skinned_anchor(Vector2(-32.0, -16.0))
	_hb_spleen.position = torso.get_skinned_anchor(Vector2(36.0, -16.0))
	_hb_sh_r.position = sh_r_anchor
	_hb_sh_l.position = sh_l_anchor
	_hb_guard_r.position = arm_r.glove_pos
	_hb_guard_r.ellipse_radii = Vector2(28.0, 28.0) * arm_r.glove_scale
	_hb_guard_l.position = arm_l.glove_pos
	_hb_guard_l.ellipse_radii = Vector2(28.0, 28.0) * arm_l.glove_scale

	# Hair secondary spring physics
	var head_x := head.global_position.x
	var head_dx := 0.0 if delta <= 0.0 else clampf((head_x - _prev_head_x) / maxf(delta, 0.008), -900.0, 900.0)
	_prev_head_x = head_x
	if delta > 0.0:
		_hair_vel_r += (-55.0 * _hair_angle_r - 6.5 * _hair_vel_r - head_dx * 0.012) * delta
		_hair_angle_r = clampf(_hair_angle_r + _hair_vel_r * delta, -0.75, 0.75)
		_hair_vel_l += (-55.0 * _hair_angle_l - 6.5 * _hair_vel_l - head_dx * 0.012) * delta
		_hair_angle_l = clampf(_hair_angle_l + _hair_vel_l * delta, -0.75, 0.75)
	twintail_r.rotation = 0.25 + _hair_angle_r + sin(_time * 4.0) * 0.04
	twintail_l.rotation = -0.25 + _hair_angle_l - sin(_time * 4.0) * 0.04

func _draw() -> void:
	if _telegraph_flash > 0.0:
		var r := 24.0 + (1.0 - _telegraph_flash) * 52.0
		var col := Color(_telegraph_color.r, _telegraph_color.g, _telegraph_color.b, _telegraph_flash)
		var pts := PackedVector2Array()
		for i in range(8):
			var a := float(i) * (TAU / 8.0)
			var rad := r if (i % 2 == 0) else r * 0.28
			pts.append(_telegraph_pos + Vector2(cos(a) * rad, sin(a) * rad))
		draw_colored_polygon(pts, col)

func _register_part(zone_id: int, shape: DeformablePart) -> void:
	if not part_shapes.has(zone_id):
		part_shapes[zone_id] = []
	part_shapes[zone_id].append(shape)

func _add_hitbox(parent: Node2D, zone_id: BodyZone.ZoneId, priority: int, pos: Vector2, radii: Vector2) -> HitboxPart:
	var hb := HitboxPart.new()
	hb.name = "HB_%s" % BodyZone.get_info(zone_id)["name_en"]
	hb.zone_id = zone_id
	hb.hit_priority = priority
	hb.position = pos
	hb.ellipse_radii = radii
	hb.z_index = 40
	parent.add_child(hb)
	hitboxes.append(hb)
	return hb

func _make_part(parent: Node2D, part_name: String, poly: PackedVector2Array, fill: Color, z_ord: int = 0, softness_val: float = 0.60, skin_flag: bool = true) -> DeformablePart:
	var ps := DeformablePart.new()
	ps.name = part_name
	ps.fill_color = fill
	ps.z_index = z_ord
	ps.softness = softness_val
	ps.is_skin = skin_flag
	ps.set_polygon_smooth(poly, 8.0)
	parent.add_child(ps)
	return ps

func _build_skeleton_and_parts() -> void:
	pelvis_root = Node2D.new()
	pelvis_root.name = "PelvisRoot"
	add_child(pelvis_root)

	# 1. Single Seamless Skinned Torso
	torso = SkinnedTorso.new()
	torso.name = "SkinnedTorso"
	torso.z_index = 5
	pelvis_root.add_child(torso)

	_hb_lower_ab = _add_hitbox(pelvis_root, BodyZone.ZoneId.LOWER_ABDOMEN, 42, Vector2(4, 6), Vector2(28, 20))
	_hb_upper_ab = _add_hitbox(pelvis_root, BodyZone.ZoneId.UPPER_ABDOMEN, 44, Vector2(4, -30), Vector2(27, 21))
	_hb_liver = _add_hitbox(pelvis_root, BodyZone.ZoneId.LIVER_FLANK, 46, Vector2(-32, -16), Vector2(20, 26))
	_hb_spleen = _add_hitbox(pelvis_root, BodyZone.ZoneId.SPLEEN_FLANK, 46, Vector2(36, -16), Vector2(20, 26))

	# 2. Neck & Head + Dynamic Twintails + Expressive Face
	neck = Node2D.new()
	neck.name = "Neck"
	pelvis_root.add_child(neck)
	var neck_p := _make_part(neck, "NeckSkin", PackedVector2Array([
		Vector2(-12, 8), Vector2(12, 8), Vector2(10, -24), Vector2(-10, -24)
	]), SKIN, 4, 0.30, true)
	neck_p.shadow_polygon = PackedVector2Array([
		Vector2(-10, -24), Vector2(10, -24), Vector2(8, -10), Vector2(-8, -10)
	])
	neck_p.shadow_color = SKIN_SHADOW

	head = Node2D.new()
	head.name = "Head"
	neck.add_child(head)

	_make_part(head, "BackHair", PackedVector2Array([
		Vector2(-46, -40), Vector2(0, -62), Vector2(46, -40),
		Vector2(48, 12), Vector2(28, 28), Vector2(-28, 28), Vector2(-48, 12)
	]), HAIR_MAIN, 2, 0.15, false)

	twintail_r = Node2D.new()
	twintail_r.name = "TwinTailR"
	twintail_r.position = Vector2(-42, -28)
	head.add_child(twintail_r)
	var tt_r := _make_part(twintail_r, "TwinTailRShape", PackedVector2Array([
		Vector2(0, -8), Vector2(-28, 10), Vector2(-46, 68), Vector2(-32, 120),
		Vector2(-10, 92), Vector2(-14, 42), Vector2(8, 8)
	]), HAIR_MAIN, 1, 0.15, false)
	tt_r.shadow_polygon = PackedVector2Array([
		Vector2(-24, 22), Vector2(-40, 68), Vector2(-28, 112), Vector2(-14, 70)
	])
	tt_r.shadow_color = HAIR_SHADOW
	_make_part(twintail_r, "RibbonR", PackedVector2Array([
		Vector2(-12, -10), Vector2(8, -6), Vector2(6, 10), Vector2(-14, 6)
	]), TOP_TRIM, 9, 0.1, false)

	twintail_l = Node2D.new()
	twintail_l.name = "TwinTailL"
	twintail_l.position = Vector2(42, -28)
	head.add_child(twintail_l)
	var tt_l := _make_part(twintail_l, "TwinTailLShape", PackedVector2Array([
		Vector2(0, -8), Vector2(28, 10), Vector2(46, 68), Vector2(32, 120),
		Vector2(10, 92), Vector2(14, 42), Vector2(-8, 8)
	]), HAIR_MAIN, 1, 0.15, false)
	tt_l.shadow_polygon = PackedVector2Array([
		Vector2(24, 22), Vector2(40, 68), Vector2(28, 112), Vector2(14, 70)
	])
	tt_l.shadow_color = HAIR_SHADOW
	_make_part(twintail_l, "RibbonL", PackedVector2Array([
		Vector2(-8, -6), Vector2(12, -10), Vector2(14, 6), Vector2(-6, 10)
	]), TOP_TRIM, 9, 0.1, false)

	var face_base := _make_part(head, "FaceBase", PackedVector2Array([
		Vector2(-35, -34), Vector2(0, -44), Vector2(36, -34),
		Vector2(35, 3), Vector2(23, 25), Vector2(2, 35), Vector2(-21, 25), Vector2(-34, 4)
	]), SKIN, 7, 0.65, true)
	face_base.shadow_polygon = PackedVector2Array([
		Vector2(-35, -24), Vector2(-24, -24), Vector2(-22, 12), Vector2(-10, 26), Vector2(-21, 25), Vector2(-34, 4)
	])
	face_base.shadow_color = Color(0.90, 0.72, 0.66, 0.45)
	_register_part(BodyZone.ZoneId.CHIN, face_base)
	_register_part(BodyZone.ZoneId.FACE_CENTER, face_base)
	_register_part(BodyZone.ZoneId.TEMPLE_LEFT, face_base)
	_register_part(BodyZone.ZoneId.TEMPLE_RIGHT, face_base)

	face = BishoujoFace.new()
	face.name = "FaceExpressions"
	face.z_index = 8
	head.add_child(face)

	var bangs := _make_part(head, "FrontHair", PackedVector2Array([
		Vector2(-43, -22), Vector2(-37, -50), Vector2(0, -60), Vector2(37, -50), Vector2(43, -22),
		Vector2(36, 10), Vector2(26, -16), Vector2(16, -5), Vector2(5, -22),
		Vector2(-3, -6), Vector2(-15, -22), Vector2(-26, -6), Vector2(-36, 10)
	]), HAIR_MAIN, 9, 0.15, false)
	bangs.highlight_polygon = PackedVector2Array([
		Vector2(-24, -40), Vector2(0, -46), Vector2(24, -40),
		Vector2(18, -32), Vector2(0, -37), Vector2(-18, -32)
	])
	bangs.highlight_color = HAIR_HIGHLIGHT

	_add_hitbox(head, BodyZone.ZoneId.CHIN, 56, Vector2(2, 25), Vector2(18, 13))
	_add_hitbox(head, BodyZone.ZoneId.FACE_CENTER, 54, Vector2(1, 0), Vector2(20, 18))
	_add_hitbox(head, BodyZone.ZoneId.TEMPLE_RIGHT, 52, Vector2(-28, -8), Vector2(15, 20))
	_add_hitbox(head, BodyZone.ZoneId.TEMPLE_LEFT, 52, Vector2(30, -8), Vector2(15, 20))

	# 3. 2.5D Foreshortened Boxing Arms (Rear Right + Lead Left)
	arm_r = BoxingArm.new()
	arm_r.name = "RearArmR"
	arm_r.is_lead_arm = false
	arm_r.z_index = 14
	pelvis_root.add_child(arm_r)

	arm_l = BoxingArm.new()
	arm_l.name = "LeadArmL"
	arm_l.is_lead_arm = true
	arm_l.z_index = 18
	pelvis_root.add_child(arm_l)

	_hb_sh_r = _add_hitbox(pelvis_root, BodyZone.ZoneId.SHOULDER_RIGHT, 70, Vector2(-42, -96), Vector2(20, 20))
	_hb_sh_l = _add_hitbox(pelvis_root, BodyZone.ZoneId.SHOULDER_LEFT, 70, Vector2(45, -94), Vector2(20, 20))
	_hb_guard_r = _add_hitbox(pelvis_root, BodyZone.ZoneId.GUARD_RIGHT, 100, Vector2(-46, -104), Vector2(28, 28))
	_hb_guard_l = _add_hitbox(pelvis_root, BodyZone.ZoneId.GUARD_LEFT, 100, Vector2(52, -86), Vector2(32, 32))
