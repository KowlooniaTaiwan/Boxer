class_name BishoujoRig
extends Node2D

## Articulated multi-segment 2D skeletal rig & body parts for an arcade bishoujo boxer.
## Every anatomical hitbox is attached directly to its corresponding moving bone so guard
## arms naturally occlude face/body zones in real time.

const SKIN := Color(1.0, 0.87, 0.80)
const SKIN_SHADOW := Color(0.91, 0.72, 0.65, 0.72)
const HAIR_MAIN := Color(0.96, 0.42, 0.56)
const HAIR_SHADOW := Color(0.76, 0.25, 0.42, 0.78)
const HAIR_HIGHLIGHT := Color(1.0, 0.76, 0.84, 0.72)
const TOP_COLOR := Color(0.16, 0.20, 0.36)
const TOP_TRIM := Color(0.98, 0.78, 0.25)
const SHORTS_COLOR := Color(0.14, 0.18, 0.33)
const GLOVE_COLOR := Color(0.90, 0.16, 0.26)
const GLOVE_HIGHLIGHT := Color(1.0, 0.58, 0.62, 0.65)
const TAPE_COLOR := Color(0.96, 0.96, 0.98)

# Skeletal hierarchy joints
var pelvis_root: Node2D
var hip_r: Node2D
var knee_r: Node2D
var hip_l: Node2D
var knee_l: Node2D

var lower_abdomen: Node2D
var upper_abdomen: Node2D
var flank_liver_r: Node2D
var flank_spleen_l: Node2D
var ribcage_chest: Node2D

var neck: Node2D
var head: Node2D
var twintail_r: Node2D
var twintail_l: Node2D
var face: BishoujoFace

var shoulder_r: Node2D
var upper_arm_r: Node2D
var forearm_r: Node2D
var glove_r: Node2D

var shoulder_l: Node2D
var upper_arm_l: Node2D
var forearm_l: Node2D
var glove_l: Node2D

# Visual part references for impact tinting
var part_shapes: Dictionary = {} # zone_id -> Array[PartShape]
var hitboxes: Array[HitboxPart] = []

# Pose state (blended smoothly each frame)
var current_pose: Dictionary = {}
var target_pose: Dictionary = {}
var pose_blend_speed: float = 14.0

# Secondary physics (hair & idle bounce)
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

const BASE_POSE: Dictionary = {
	"pelvis_x": 0.0,
	"pelvis_y": 0.0,
	"pelvis_rot": 0.0,
	"knee_r": 0.06,
	"knee_l": -0.06,
	"lower_ab_rot": 0.0,
	"lower_ab_squash": 1.0,
	"upper_ab_rot": 0.0,
	"upper_ab_squash": 1.0,
	"flank_r_crunch": 0.0,
	"flank_l_crunch": 0.0,
	"chest_rot": 0.0,
	"chest_y_off": 0.0,
	"neck_rot": 0.0,
	"head_rot": 0.0,
	"head_y_off": 0.0,
	# Right arm (screen left)
	"sh_r_rot": 0.35,
	"el_r_rot": -1.75,
	"gl_r_scale": 1.0,
	# Left arm (screen right)
	"sh_l_rot": -0.35,
	"el_l_rot": 1.75,
	"gl_l_scale": 1.0,
}

const NAMED_POSES: Dictionary = {
	# Guard stances
	"idle_balanced": {
		"sh_r_rot": 0.30, "el_r_rot": -1.80,
		"sh_l_rot": -0.38, "el_l_rot": 1.65,
	},
	"guard_high": {
		# Hands shot up to protect nose/face -> ABDOMEN WIDE OPEN!
		"sh_r_rot": -0.15, "el_r_rot": -2.18, "gl_r_scale": 1.08,
		"sh_l_rot": 0.15, "el_l_rot": 2.18, "gl_l_scale": 1.08,
		"head_y_off": 5.0,
	},
	"guard_chest": {
		# Arms pulled inward over solar plexus -> HEAD & CHIN WIDE OPEN!
		"sh_r_rot": 0.62, "el_r_rot": -1.15,
		"sh_l_rot": -0.62, "el_l_rot": 1.15,
		"upper_ab_squash": 0.94, "chest_y_off": 6.0,
	},
	"guard_liver": {
		# Right elbow clamped tight against right flank (liver) -> LEFT TEMPLE & CHIN OPEN!
		"sh_r_rot": 0.82, "el_r_rot": -0.78, "flank_r_crunch": 0.15,
		"sh_l_rot": -0.25, "el_l_rot": 1.85,
	},
	"guard_open": {
		# Guard broken -> arms flung wide, everything exposed!
		"sh_r_rot": 1.15, "el_r_rot": -0.45,
		"sh_l_rot": -1.15, "el_l_rot": 0.45,
		"chest_y_off": 4.0, "head_rot": 0.10,
	},

	# === DISTINCT PHYSIOLOGICAL HIT REACTION POSES ===
	"solar_plexus": {
		# Deep jackknife fold (蝦米折): upper abdomen compresses, chest hunches forward,
		# hands clutch stomach reflexively, head dips forward gasping!
		"pelvis_y": 24.0,
		"knee_r": 0.22, "knee_l": -0.22,
		"lower_ab_rot": 0.04, "lower_ab_squash": 0.88,
		"upper_ab_rot": 0.08, "upper_ab_squash": 0.64,
		"chest_rot": 0.10, "chest_y_off": 26.0,
		"neck_rot": 0.08, "head_rot": 0.12, "head_y_off": 24.0,
		"sh_r_rot": 0.78, "el_r_rot": -1.05, "gl_r_scale": 0.94,
		"sh_l_rot": -0.78, "el_l_rot": 1.05, "gl_l_scale": 0.94,
	},
	"lower_gut": {
		# Lower abdomen shock: pelvis jolts back & down, knees buckle inward/downward,
		# lower abdomen caves in, arms jerk upward in surprise!
		"pelvis_y": 46.0, "pelvis_rot": -0.06,
		"knee_r": 0.58, "knee_l": -0.58,
		"lower_ab_squash": 0.68, "upper_ab_squash": 0.92,
		"chest_y_off": 14.0, "head_y_off": 8.0, "head_rot": -0.08,
		"sh_r_rot": 0.95, "el_r_rot": -1.30,
		"sh_l_rot": -0.95, "el_l_rot": 1.30,
	},
	"liver_wince": {
		# Brief initial wince before the 0.38s delayed liver agony erupts
		"pelvis_x": 14.0, "pelvis_y": 10.0,
		"flank_r_crunch": 0.35, "upper_ab_rot": -0.14,
		"sh_r_rot": 0.68, "el_r_rot": -0.95,
		"sh_l_rot": -0.45, "el_l_rot": 1.50,
	},
	"liver_agony": {
		# Iconic delayed Liver Shot collapse: violent torso torsion right,
		# right elbow clamped into right ribs, left arm drops helplessly, knees fold!
		"pelvis_x": -18.0, "pelvis_y": 64.0, "pelvis_rot": -0.18,
		"knee_r": 0.78, "knee_l": -0.48,
		"lower_ab_rot": -0.22, "lower_ab_squash": 0.80,
		"upper_ab_rot": -0.32, "upper_ab_squash": 0.74,
		"flank_r_crunch": 0.85,
		"chest_rot": -0.28, "chest_y_off": 24.0,
		"head_rot": -0.26, "head_y_off": 18.0,
		"sh_r_rot": 0.88, "el_r_rot": -0.58,
		"sh_l_rot": -1.25, "el_l_rot": 0.45,
	},
	"spleen_crunch": {
		# Left flank / rib crunch: torso bends right (toward opponent's left), right arm drops
		"pelvis_x": -16.0, "pelvis_y": 16.0,
		"upper_ab_rot": 0.24, "flank_l_crunch": 0.75,
		"chest_rot": 0.20, "head_rot": 0.16,
		"sh_r_rot": 0.95, "el_r_rot": -0.80,
		"sh_l_rot": -0.82, "el_l_rot": 0.70,
	},
	"chin_whip": {
		# Sharp rotational head whip from chin uppercut/hook
		"pelvis_y": -6.0,
		"upper_ab_rot": 0.14, "chest_rot": 0.16,
		"neck_rot": 0.34, "head_rot": 0.48, "head_y_off": -12.0,
		"sh_r_rot": 0.92, "el_r_rot": -0.95,
		"sh_l_rot": -0.92, "el_l_rot": 0.95,
	},
	"nose_snap": {
		# Head snaps straight back, hands reflexively shoot up toward face
		"pelvis_y": -4.0,
		"chest_y_off": -6.0, "head_y_off": -14.0, "head_rot": -0.05,
		"sh_r_rot": -0.05, "el_r_rot": -2.15,
		"sh_l_rot": 0.05, "el_l_rot": 2.15,
	},
	"temple_left": {
		# Hit on opponent's left temple (screen right) -> staggers screen-left, exposes liver!
		"pelvis_x": -34.0, "pelvis_y": 14.0, "pelvis_rot": -0.14,
		"upper_ab_rot": -0.18, "chest_rot": -0.20, "head_rot": -0.36,
		"sh_r_rot": 1.10, "el_r_rot": -0.65,
		"sh_l_rot": -0.55, "el_l_rot": 1.40,
	},
	"temple_right": {
		# Hit on opponent's right temple (screen left) -> staggers screen-right, exposes spleen!
		"pelvis_x": 34.0, "pelvis_y": 14.0, "pelvis_rot": 0.14,
		"upper_ab_rot": 0.18, "chest_rot": 0.20, "head_rot": 0.36,
		"sh_r_rot": 0.55, "el_r_rot": -1.40,
		"sh_l_rot": -1.10, "el_l_rot": 0.65,
	},
	"guard_left": {
		"sh_l_rot": -0.62, "el_l_rot": 1.42, "gl_l_scale": 0.90,
		"chest_rot": -0.06,
	},
	"guard_right": {
		"sh_r_rot": 0.62, "el_r_rot": -1.42, "gl_r_scale": 0.90,
		"chest_rot": 0.06,
	},
	"ko_down": {
		"pelvis_y": 135.0, "pelvis_rot": 0.38,
		"knee_r": 0.95, "knee_l": -0.85,
		"upper_ab_rot": 0.25, "chest_rot": 0.32, "head_rot": 0.55,
		"sh_r_rot": 1.35, "el_r_rot": -0.35,
		"sh_l_rot": -1.35, "el_l_rot": 0.35,
	},

	# === ARCADE TELEGRAPH & ATTACK POSES ===
	"telegraph_jab": {
		"pelvis_x": 14.0, "chest_rot": 0.12,
		"sh_l_rot": -0.88, "el_l_rot": 1.25, "gl_l_scale": 1.15,
		"sh_r_rot": 0.22, "el_r_rot": -1.90,
	},
	"strike_jab": {
		"pelvis_x": -12.0, "pelvis_y": 10.0, "chest_rot": -0.18,
		"sh_l_rot": 0.35, "el_l_rot": 0.35, "gl_l_scale": 1.75,
		"sh_r_rot": 0.28, "el_r_rot": -1.85,
	},
	"telegraph_hook": {
		# Wide wind-up! Liver & Solar Plexus wide open for counter!
		"pelvis_x": -36.0, "pelvis_y": 12.0, "chest_rot": -0.26, "head_rot": -0.12,
		"sh_r_rot": 1.48, "el_r_rot": -0.55, "gl_r_scale": 1.22,
		"sh_l_rot": -0.15, "el_l_rot": 1.85,
	},
	"strike_hook": {
		"pelvis_x": 30.0, "pelvis_y": 16.0, "chest_rot": 0.28,
		"sh_r_rot": -0.42, "el_r_rot": -0.40, "gl_r_scale": 1.95,
		"sh_l_rot": -0.75, "el_l_rot": 1.20,
	},
	"telegraph_uppercut": {
		# Deep inhale wind-up! Chest expanded, upper abdomen exposed for INHALE COUNTER!
		"pelvis_y": 28.0, "knee_r": 0.30, "knee_l": -0.30,
		"upper_ab_squash": 1.10, "chest_y_off": -6.0,
		"sh_r_rot": 1.25, "el_r_rot": -0.25, "gl_r_scale": 1.25,
		"sh_l_rot": -1.05, "el_l_rot": 0.55,
	},
	"strike_uppercut": {
		"pelvis_y": -14.0, "chest_rot": 0.22,
		"sh_r_rot": -0.75, "el_r_rot": -0.25, "gl_r_scale": 2.05,
		"sh_l_rot": -0.85, "el_l_rot": 1.10,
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

	if part_shapes.has(zone_id):
		for ps in part_shapes[zone_id]:
			if ps is DeformablePart:
				ps.apply_dent(impact_pos, is_heavy, punch_dir)
			else:
				ps.impact_tint = 1.0

	# Sympathetic soft-tissue ripple across adjacent abdominal segments!
	if zone_id == BodyZone.ZoneId.LIVER_FLANK or zone_id == BodyZone.ZoneId.SPLEEN_FLANK:
		if part_shapes.has(BodyZone.ZoneId.UPPER_ABDOMEN):
			for ps in part_shapes[BodyZone.ZoneId.UPPER_ABDOMEN]:
				if ps is DeformablePart:
					ps.apply_dent(impact_pos, false, punch_dir)
	elif zone_id == BodyZone.ZoneId.UPPER_ABDOMEN:
		if part_shapes.has(BodyZone.ZoneId.LOWER_ABDOMEN):
			for ps in part_shapes[BodyZone.ZoneId.LOWER_ABDOMEN]:
				if ps is DeformablePart:
					ps.apply_dent(impact_pos, false, punch_dir)

	# Whip hair on head/upper impacts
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

	# Decay part impact tints
	for shapes_arr in part_shapes.values():
		for ps in shapes_arr:
			if ps.impact_tint > 0.0:
				ps.impact_tint = maxf(0.0, ps.impact_tint - delta * 4.5)

	# Natural eye blink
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
	var bounce_y := 0.0 if is_ko else sin(_time * 6.2) * 4.5
	var bounce_x := 0.0 if is_ko else cos(_time * 3.1) * 5.0
	var shiver_x := sin(_time * 48.0) * _shiver_intensity * 4.0

	# Pelvis & Lower Body
	pelvis_root.position = Vector2(
		float(current_pose["pelvis_x"]) + bounce_x + shiver_x,
		float(current_pose["pelvis_y"]) + bounce_y
	)
	pelvis_root.rotation = float(current_pose["pelvis_rot"])
	hip_r.rotation = float(current_pose["knee_r"]) * 0.55
	knee_r.rotation = -float(current_pose["knee_r"]) * 0.9
	hip_l.rotation = float(current_pose["knee_l"]) * 0.55
	knee_l.rotation = -float(current_pose["knee_l"]) * 0.9

	# Segmented Abdomen (Lower -> Upper -> Flanks -> Ribcage)
	lower_abdomen.rotation = float(current_pose["lower_ab_rot"])
	var lab_sq := float(current_pose["lower_ab_squash"])
	lower_abdomen.scale = Vector2(1.0 + (1.0 - lab_sq) * 0.25, lab_sq)

	upper_abdomen.rotation = float(current_pose["upper_ab_rot"])
	var uab_sq := float(current_pose["upper_ab_squash"])
	var breath_scale := 1.0 + (breath_expansion - 0.5) * 0.07
	upper_abdomen.scale = Vector2(breath_scale + (1.0 - uab_sq) * 0.22, uab_sq)

	# Side flanks crunch inward on Liver / Spleen hits
	var fl_r := float(current_pose["flank_r_crunch"])
	flank_liver_r.position = Vector2(-34.0 + fl_r * 14.0, -24.0 + fl_r * 6.0)
	flank_liver_r.scale = Vector2(1.0 - fl_r * 0.28, 1.0 - fl_r * 0.20)
	var fl_l := float(current_pose["flank_l_crunch"])
	flank_spleen_l.position = Vector2(34.0 - fl_l * 14.0, -24.0 + fl_l * 6.0)
	flank_spleen_l.scale = Vector2(1.0 - fl_l * 0.28, 1.0 - fl_l * 0.20)

	# Ribcage / Chest expands with breathing
	ribcage_chest.position = Vector2(0.0, -48.0 + float(current_pose["chest_y_off"]) - breath_expansion * 4.5)
	ribcage_chest.rotation = float(current_pose["chest_rot"])
	ribcage_chest.scale = Vector2(1.0 + breath_expansion * 0.05, 1.0 + breath_expansion * 0.04)

	# Neck & Head
	neck.rotation = float(current_pose["neck_rot"])
	head.position = Vector2(0.0, -34.0 + float(current_pose["head_y_off"]))
	head.rotation = float(current_pose["head_rot"])

	# Hair secondary spring physics
	var head_x := head.global_position.x
	var head_dx := 0.0 if delta <= 0.0 else clampf((head_x - _prev_head_x) / maxf(delta, 0.008), -900.0, 900.0)
	_prev_head_x = head_x
	if delta > 0.0:
		var spring_k := 55.0
		var damping := 6.5
		_hair_vel_r += (-spring_k * _hair_angle_r - damping * _hair_vel_r - head_dx * 0.012) * delta
		_hair_angle_r = clampf(_hair_angle_r + _hair_vel_r * delta, -0.75, 0.75)
		_hair_vel_l += (-spring_k * _hair_angle_l - damping * _hair_vel_l - head_dx * 0.012) * delta
		_hair_angle_l = clampf(_hair_angle_l + _hair_vel_l * delta, -0.75, 0.75)
	twintail_r.rotation = 0.22 + _hair_angle_r + sin(_time * 4.0) * 0.04
	twintail_l.rotation = -0.22 + _hair_angle_l - sin(_time * 4.0) * 0.04

	# Arms & Gloves (with dynamic guard movement!)
	shoulder_r.rotation = float(current_pose["sh_r_rot"])
	forearm_r.rotation = float(current_pose["el_r_rot"])
	var grs := float(current_pose["gl_r_scale"])
	glove_r.scale = Vector2(grs, grs)

	shoulder_l.rotation = float(current_pose["sh_l_rot"])
	forearm_l.rotation = float(current_pose["el_l_rot"])
	var gls := float(current_pose["gl_l_scale"])
	glove_l.scale = Vector2(gls, gls)

func _draw() -> void:
	if _telegraph_flash > 0.0:
		# Classic Punch-Out!! arcade star flash cue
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

func _make_part(parent: Node2D, part_name: String, poly: PackedVector2Array, fill: Color, z_ord: int = 0, softness_val: float = 0.75, skin_flag: bool = true) -> DeformablePart:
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
	var skin_line := Color(0.76, 0.54, 0.50, 0.72)

	# 1. Pelvis Root (Boxing Shorts + Sculpted Hips)
	pelvis_root = Node2D.new()
	pelvis_root.name = "PelvisRoot"
	add_child(pelvis_root)

	# Sculpted Thighs & Knees (visibly buckle on Lower Abdomen hits)
	hip_r = Node2D.new()
	hip_r.name = "HipR"
	hip_r.position = Vector2(-28, 34)
	pelvis_root.add_child(hip_r)
	var thigh_r := _make_part(hip_r, "ThighR", PackedVector2Array([
		Vector2(-24, -8), Vector2(18, -8), Vector2(21, 36), Vector2(16, 92),
		Vector2(-19, 92), Vector2(-26, 40)
	]), SKIN, -3, 0.55, true)
	thigh_r.shadow_polygon = PackedVector2Array([
		Vector2(-24, -4), Vector2(-10, -4), Vector2(-11, 90), Vector2(-19, 90), Vector2(-25, 40)
	])
	thigh_r.shadow_color = SKIN_SHADOW
	knee_r = Node2D.new()
	knee_r.name = "KneeR"
	knee_r.position = Vector2(-2, 86)
	hip_r.add_child(knee_r)
	_make_part(knee_r, "ShinR", PackedVector2Array([
		Vector2(-18, -4), Vector2(16, -4), Vector2(18, 30), Vector2(13, 96),
		Vector2(-15, 96), Vector2(-20, 32)
	]), SKIN, -3, 0.35, true)

	hip_l = Node2D.new()
	hip_l.name = "HipL"
	hip_l.position = Vector2(28, 34)
	pelvis_root.add_child(hip_l)
	var thigh_l := _make_part(hip_l, "ThighL", PackedVector2Array([
		Vector2(-18, -8), Vector2(24, -8), Vector2(26, 40), Vector2(19, 92),
		Vector2(-16, 92), Vector2(-21, 36)
	]), SKIN, -3, 0.55, true)
	thigh_l.shadow_polygon = PackedVector2Array([
		Vector2(10, -4), Vector2(24, -4), Vector2(25, 40), Vector2(19, 90), Vector2(11, 90)
	])
	thigh_l.shadow_color = SKIN_SHADOW
	knee_l = Node2D.new()
	knee_l.name = "KneeL"
	knee_l.position = Vector2(2, 86)
	hip_l.add_child(knee_l)
	_make_part(knee_l, "ShinL", PackedVector2Array([
		Vector2(-16, -4), Vector2(18, -4), Vector2(20, 32), Vector2(15, 96),
		Vector2(-13, 96), Vector2(-18, 30)
	]), SKIN, -3, 0.35, true)

	# Boxing Shorts (with gold championship waistband & fabric folds)
	var shorts := _make_part(pelvis_root, "BoxingShorts", PackedVector2Array([
		Vector2(-46, -10), Vector2(46, -10), Vector2(54, 16), Vector2(58, 56),
		Vector2(28, 58), Vector2(7, 50), Vector2(0, 30), Vector2(-7, 50),
		Vector2(-28, 58), Vector2(-58, 56), Vector2(-54, 16)
	]), SHORTS_COLOR, 1, 0.25, false)
	shorts.accent_polygon = PackedVector2Array([
		Vector2(-47, -10), Vector2(47, -10), Vector2(48, 5), Vector2(-48, 5)
	])
	shorts.accent_color = TOP_TRIM
	shorts.add_detail_line(PackedVector2Array([Vector2(-30, 8), Vector2(-34, 46)]), Color(0.08, 0.10, 0.22, 0.7), 1.8)
	shorts.add_detail_line(PackedVector2Array([Vector2(30, 8), Vector2(34, 46)]), Color(0.08, 0.10, 0.22, 0.7), 1.8)

	# 2. Lower Abdomen (Dan-tian / Lower Gut) — High softness (1.15) for deep punch sink-in!
	lower_abdomen = Node2D.new()
	lower_abdomen.name = "LowerAbdomen"
	lower_abdomen.position = Vector2(0, -8)
	pelvis_root.add_child(lower_abdomen)
	var lab_part := _make_part(lower_abdomen, "LowerAbdomenSkin", PackedVector2Array([
		Vector2(-44, 5), Vector2(0, 8), Vector2(44, 5),
		Vector2(41, -18), Vector2(36, -42),
		Vector2(0, -44), Vector2(-36, -42), Vector2(-41, -18)
	]), SKIN, 2, 1.15, true)
	lab_part.shadow_polygon = PackedVector2Array([
		Vector2(-43, 3), Vector2(-26, 3), Vector2(-22, -40), Vector2(-35, -40), Vector2(-40, -18)
	])
	lab_part.shadow_color = SKIN_SHADOW
	# Anatomical navel & iliac lines that warp right into the dent crater!
	lab_part.add_detail_line(PackedVector2Array([Vector2(-2.5, -18), Vector2(0, -13), Vector2(2.5, -18)]), skin_line, 2.0)
	lab_part.add_detail_line(PackedVector2Array([Vector2(-31, -8), Vector2(-20, 2)]), Color(0.84, 0.63, 0.58, 0.55), 1.5)
	lab_part.add_detail_line(PackedVector2Array([Vector2(31, -8), Vector2(20, 2)]), Color(0.84, 0.63, 0.58, 0.55), 1.5)
	_register_part(BodyZone.ZoneId.LOWER_ABDOMEN, lab_part)
	_add_hitbox(lower_abdomen, BodyZone.ZoneId.LOWER_ABDOMEN, 42, Vector2(0, -18), Vector2(28, 20))

	# 3. Upper Abdomen (Solar Plexus / Epigastrium) — High softness (1.2) + linea alba & rib arch!
	upper_abdomen = Node2D.new()
	upper_abdomen.name = "UpperAbdomen"
	upper_abdomen.position = Vector2(0, -38)
	lower_abdomen.add_child(upper_abdomen)
	var uab_part := _make_part(upper_abdomen, "UpperAbdomenSkin", PackedVector2Array([
		Vector2(-36, 7), Vector2(0, 9), Vector2(36, 7),
		Vector2(39, -18), Vector2(44, -46),
		Vector2(0, -49), Vector2(-44, -46), Vector2(-39, -18)
	]), SKIN, 3, 1.20, true)
	uab_part.shadow_polygon = PackedVector2Array([
		Vector2(-43, -44), Vector2(-27, -44), Vector2(-24, 5), Vector2(-35, 5), Vector2(-38, -18)
	])
	uab_part.shadow_color = Color(0.91, 0.72, 0.65, 0.55)
	# Subtle anime linea alba & costal rib arch (visibly bends inward when punched!)
	uab_part.add_detail_line(PackedVector2Array([Vector2(0, -38), Vector2(0, -4)]), Color(0.86, 0.66, 0.60, 0.50), 1.5)
	uab_part.add_detail_line(PackedVector2Array([Vector2(-24, -36), Vector2(-10, -42), Vector2(0, -38), Vector2(10, -42), Vector2(24, -36)]), Color(0.84, 0.63, 0.58, 0.55), 1.5)
	_register_part(BodyZone.ZoneId.UPPER_ABDOMEN, uab_part)
	_add_hitbox(upper_abdomen, BodyZone.ZoneId.UPPER_ABDOMEN, 44, Vector2(0, -22), Vector2(26, 22))

	# 3b. Dedicated Sculpted Flanks (Liver on screen-left / Spleen on screen-right)
	# Softness = 1.25 so side hooks carve a dramatic U-shaped indentation into her waist silhouette!
	flank_liver_r = Node2D.new()
	flank_liver_r.name = "FlankLiverR"
	flank_liver_r.position = Vector2(-34, -24)
	upper_abdomen.add_child(flank_liver_r)
	var liver_part := _make_part(flank_liver_r, "LiverFlankPart", PackedVector2Array([
		Vector2(-11, -24), Vector2(11, -24), Vector2(12, 2), Vector2(9, 27),
		Vector2(-8, 24), Vector2(-13, 4), Vector2(-13, -10)
	]), SKIN, 4, 1.25, true)
	liver_part.shadow_polygon = PackedVector2Array([
		Vector2(-11, -22), Vector2(1, -22), Vector2(1, 25), Vector2(-8, 22), Vector2(-12, 4)
	])
	liver_part.shadow_color = SKIN_SHADOW
	liver_part.add_detail_line(PackedVector2Array([Vector2(-6, -12), Vector2(-2, 4), Vector2(-4, 18)]), Color(0.84, 0.62, 0.56, 0.55), 1.4)
	_register_part(BodyZone.ZoneId.LIVER_FLANK, liver_part)
	_add_hitbox(flank_liver_r, BodyZone.ZoneId.LIVER_FLANK, 46, Vector2(-4, 4), Vector2(19, 25))

	flank_spleen_l = Node2D.new()
	flank_spleen_l.name = "FlankSpleenL"
	flank_spleen_l.position = Vector2(34, -24)
	upper_abdomen.add_child(flank_spleen_l)
	var spleen_part := _make_part(flank_spleen_l, "SpleenFlankPart", PackedVector2Array([
		Vector2(-11, -24), Vector2(11, -24), Vector2(13, -10), Vector2(13, 4),
		Vector2(8, 24), Vector2(-9, 27), Vector2(-12, 2)
	]), SKIN, 4, 1.25, true)
	spleen_part.shadow_polygon = PackedVector2Array([
		Vector2(-1, -22), Vector2(11, -22), Vector2(12, 4), Vector2(8, 22), Vector2(-1, 25)
	])
	spleen_part.shadow_color = SKIN_SHADOW
	spleen_part.add_detail_line(PackedVector2Array([Vector2(6, -12), Vector2(2, 4), Vector2(4, 18)]), Color(0.84, 0.62, 0.56, 0.55), 1.4)
	_register_part(BodyZone.ZoneId.SPLEEN_FLANK, spleen_part)
	_add_hitbox(flank_spleen_l, BodyZone.ZoneId.SPLEEN_FLANK, 46, Vector2(4, 4), Vector2(19, 25))

	# 4. Ribcage / Chest (Sports Boxing Top + Collarbone Detail)
	ribcage_chest = Node2D.new()
	ribcage_chest.name = "RibcageChest"
	ribcage_chest.position = Vector2(0, -48)
	upper_abdomen.add_child(ribcage_chest)

	var collar := _make_part(ribcage_chest, "CollarSkin", PackedVector2Array([
		Vector2(-46, -40), Vector2(-16, -46), Vector2(16, -46), Vector2(46, -40),
		Vector2(43, 4), Vector2(-43, 4)
	]), SKIN, 5, 0.45, true)
	# Subtle collarbone lines
	collar.add_detail_line(PackedVector2Array([Vector2(-32, -34), Vector2(-10, -30)]), skin_line, 1.5)
	collar.add_detail_line(PackedVector2Array([Vector2(32, -34), Vector2(10, -30)]), skin_line, 1.5)

	# Sports boxing crop top
	var top := _make_part(ribcage_chest, "SportsTop", PackedVector2Array([
		Vector2(-46, -32), Vector2(-30, -46), Vector2(-19, -46), Vector2(-15, -24),
		Vector2(0, -21), Vector2(15, -24), Vector2(19, -46), Vector2(30, -46),
		Vector2(46, -32), Vector2(48, -8), Vector2(44, 11), Vector2(0, 14), Vector2(-44, 11), Vector2(-48, -8)
	]), TOP_COLOR, 6, 0.35, false)
	top.accent_polygon = PackedVector2Array([
		Vector2(-44, 2), Vector2(0, 5), Vector2(44, 2), Vector2(44, 11), Vector2(0, 14), Vector2(-44, 11)
	])
	top.accent_color = TOP_TRIM
	top.highlight_polygon = PackedVector2Array([
		Vector2(-32, -16), Vector2(-14, -18), Vector2(-12, -8), Vector2(-30, -6)
	])
	top.highlight_color = Color(0.45, 0.55, 0.82, 0.28)

	# 5. Neck & Head + Dynamic Twintails + Expressive Face
	neck = Node2D.new()
	neck.name = "Neck"
	neck.position = Vector2(0, -42)
	ribcage_chest.add_child(neck)
	var neck_p := _make_part(neck, "NeckSkin", PackedVector2Array([
		Vector2(-12, 4), Vector2(12, 4), Vector2(10, -26), Vector2(-10, -26)
	]), SKIN, 5, 0.30, true)
	neck_p.shadow_polygon = PackedVector2Array([
		Vector2(-10, -26), Vector2(10, -26), Vector2(8, -12), Vector2(-8, -12)
	])
	neck_p.shadow_color = SKIN_SHADOW

	head = Node2D.new()
	head.name = "Head"
	head.position = Vector2(0, -34)
	neck.add_child(head)

	# Back Hair & Dynamic Twintails (behind head)
	_make_part(head, "BackHair", PackedVector2Array([
		Vector2(-48, -42), Vector2(0, -64), Vector2(48, -42),
		Vector2(50, 14), Vector2(30, 30), Vector2(-30, 30), Vector2(-50, 14)
	]), HAIR_MAIN, 2)

	twintail_r = Node2D.new()
	twintail_r.name = "TwinTailR"
	twintail_r.position = Vector2(-44, -28)
	head.add_child(twintail_r)
	var tt_r := _make_part(twintail_r, "TwinTailRShape", PackedVector2Array([
		Vector2(0, -8), Vector2(-28, 12), Vector2(-42, 74), Vector2(-24, 124),
		Vector2(-6, 94), Vector2(-12, 42), Vector2(8, 8)
	]), HAIR_MAIN, 1)
	tt_r.shadow_polygon = PackedVector2Array([
		Vector2(-24, 24), Vector2(-38, 74), Vector2(-22, 118), Vector2(-12, 72)
	])
	tt_r.shadow_color = HAIR_SHADOW
	# Hair ribbon R
	_make_part(twintail_r, "RibbonR", PackedVector2Array([
		Vector2(-10, -10), Vector2(8, -6), Vector2(6, 10), Vector2(-12, 6)
	]), TOP_TRIM, 9)

	twintail_l = Node2D.new()
	twintail_l.name = "TwinTailL"
	twintail_l.position = Vector2(44, -28)
	head.add_child(twintail_l)
	var tt_l := _make_part(twintail_l, "TwinTailLShape", PackedVector2Array([
		Vector2(0, -8), Vector2(28, 12), Vector2(42, 74), Vector2(24, 124),
		Vector2(6, 94), Vector2(12, 42), Vector2(-8, 8)
	]), HAIR_MAIN, 1)
	tt_l.shadow_polygon = PackedVector2Array([
		Vector2(24, 24), Vector2(38, 74), Vector2(22, 118), Vector2(12, 72)
	])
	tt_l.shadow_color = HAIR_SHADOW
	# Hair ribbon L
	_make_part(twintail_l, "RibbonL", PackedVector2Array([
		Vector2(-8, -6), Vector2(10, -10), Vector2(12, 6), Vector2(-6, 10)
	]), TOP_TRIM, 9)

	# Face Base (Anime jawline)
	var face_base := _make_part(head, "FaceBase", PackedVector2Array([
		Vector2(-36, -34), Vector2(0, -44), Vector2(36, -34),
		Vector2(36, 4), Vector2(24, 26), Vector2(0, 36), Vector2(-24, 26), Vector2(-36, 4)
	]), SKIN, 7)
	_register_part(BodyZone.ZoneId.CHIN, face_base)
	_register_part(BodyZone.ZoneId.FACE_CENTER, face_base)
	_register_part(BodyZone.ZoneId.TEMPLE_LEFT, face_base)
	_register_part(BodyZone.ZoneId.TEMPLE_RIGHT, face_base)

	# Expressive Face Layer
	face = BishoujoFace.new()
	face.name = "FaceExpressions"
	face.z_index = 8
	head.add_child(face)

	# Front Anime Bangs
	var bangs := _make_part(head, "FrontHair", PackedVector2Array([
		Vector2(-44, -22), Vector2(-38, -50), Vector2(0, -60), Vector2(38, -50), Vector2(44, -22),
		Vector2(36, 6), Vector2(26, -18), Vector2(16, -6), Vector2(4, -24),
		Vector2(-4, -8), Vector2(-16, -24), Vector2(-28, -8), Vector2(-36, 6)
	]), HAIR_MAIN, 9)
	bangs.highlight_polygon = PackedVector2Array([
		Vector2(-24, -40), Vector2(0, -46), Vector2(24, -40),
		Vector2(18, -32), Vector2(0, -37), Vector2(-18, -32)
	])
	bangs.highlight_color = HAIR_HIGHLIGHT

	# Head Anatomical Hitboxes (Chin, Nose/Face Center, Left & Right Temples)
	_add_hitbox(head, BodyZone.ZoneId.CHIN, 56, Vector2(0, 26), Vector2(18, 13))
	_add_hitbox(head, BodyZone.ZoneId.FACE_CENTER, 54, Vector2(0, 0), Vector2(20, 18))
	_add_hitbox(head, BodyZone.ZoneId.TEMPLE_RIGHT, 52, Vector2(-30, -8), Vector2(15, 20))
	_add_hitbox(head, BodyZone.ZoneId.TEMPLE_LEFT, 52, Vector2(30, -8), Vector2(15, 20))

	# 6. Right Arm (Screen Left -> Protects Liver & Right Face)
	shoulder_r = Node2D.new()
	shoulder_r.name = "ShoulderR"
	shoulder_r.position = Vector2(-50, -32)
	ribcage_chest.add_child(shoulder_r)
	var sh_r_part := _make_part(shoulder_r, "UpperArmR", PackedVector2Array([
		Vector2(-16, -14), Vector2(16, -14), Vector2(14, 72), Vector2(-14, 72)
	]), SKIN, 12)
	_register_part(BodyZone.ZoneId.SHOULDER_RIGHT, sh_r_part)
	_add_hitbox(shoulder_r, BodyZone.ZoneId.SHOULDER_RIGHT, 70, Vector2(-2, 12), Vector2(20, 24))

	forearm_r = Node2D.new()
	forearm_r.name = "ForearmR"
	forearm_r.position = Vector2(0, 68)
	shoulder_r.add_child(forearm_r)
	var fa_r_part := _make_part(forearm_r, "ForearmRPart", PackedVector2Array([
		Vector2(-14, -8), Vector2(14, -8), Vector2(13, 62), Vector2(-13, 62)
	]), SKIN, 15)
	_register_part(BodyZone.ZoneId.GUARD_RIGHT, fa_r_part)

	glove_r = Node2D.new()
	glove_r.name = "GloveR"
	glove_r.position = Vector2(0, 66)
	forearm_r.add_child(glove_r)
	_make_part(glove_r, "WristTapeR", PackedVector2Array([
		Vector2(-15, -14), Vector2(15, -14), Vector2(16, 4), Vector2(-16, 4)
	]), TAPE_COLOR, 17)
	var gl_r_part := _make_part(glove_r, "GloveRPart", PackedVector2Array([
		Vector2(-24, 0), Vector2(24, 0), Vector2(30, 24), Vector2(20, 48),
		Vector2(-18, 48), Vector2(-30, 24)
	]), GLOVE_COLOR, 18)
	gl_r_part.highlight_polygon = PackedVector2Array([
		Vector2(-14, 10), Vector2(6, 10), Vector2(10, 24), Vector2(-12, 24)
	])
	gl_r_part.highlight_color = GLOVE_HIGHLIGHT
	_register_part(BodyZone.ZoneId.GUARD_RIGHT, gl_r_part)
	# High priority (100) so glove naturally blocks clicks to face/liver behind it!
	_add_hitbox(glove_r, BodyZone.ZoneId.GUARD_RIGHT, 100, Vector2(0, 20), Vector2(32, 32))

	# 7. Left Arm (Screen Right -> Protects Spleen & Left Face)
	shoulder_l = Node2D.new()
	shoulder_l.name = "ShoulderL"
	shoulder_l.position = Vector2(50, -32)
	ribcage_chest.add_child(shoulder_l)
	var sh_l_part := _make_part(shoulder_l, "UpperArmL", PackedVector2Array([
		Vector2(-16, -14), Vector2(16, -14), Vector2(14, 72), Vector2(-14, 72)
	]), SKIN, 12)
	_register_part(BodyZone.ZoneId.SHOULDER_LEFT, sh_l_part)
	_add_hitbox(shoulder_l, BodyZone.ZoneId.SHOULDER_LEFT, 70, Vector2(2, 12), Vector2(20, 24))

	forearm_l = Node2D.new()
	forearm_l.name = "ForearmL"
	forearm_l.position = Vector2(0, 68)
	shoulder_l.add_child(forearm_l)
	var fa_l_part := _make_part(forearm_l, "ForearmLPart", PackedVector2Array([
		Vector2(-14, -8), Vector2(14, -8), Vector2(13, 62), Vector2(-13, 62)
	]), SKIN, 15)
	_register_part(BodyZone.ZoneId.GUARD_LEFT, fa_l_part)

	glove_l = Node2D.new()
	glove_l.name = "GloveL"
	glove_l.position = Vector2(0, 66)
	forearm_l.add_child(glove_l)
	_make_part(glove_l, "WristTapeL", PackedVector2Array([
		Vector2(-15, -14), Vector2(15, -14), Vector2(16, 4), Vector2(-16, 4)
	]), TAPE_COLOR, 17)
	var gl_l_part := _make_part(glove_l, "GloveLPart", PackedVector2Array([
		Vector2(-24, 0), Vector2(24, 0), Vector2(30, 24), Vector2(20, 48),
		Vector2(-18, 48), Vector2(-30, 24)
	]), GLOVE_COLOR, 18)
	gl_l_part.highlight_polygon = PackedVector2Array([
		Vector2(-6, 10), Vector2(14, 10), Vector2(12, 24), Vector2(-10, 24)
	])
	gl_l_part.highlight_color = GLOVE_HIGHLIGHT
	_register_part(BodyZone.ZoneId.GUARD_LEFT, gl_l_part)
	_add_hitbox(glove_l, BodyZone.ZoneId.GUARD_LEFT, 100, Vector2(0, 20), Vector2(32, 32))
