class_name BishoujoRig
extends Node2D

## Live2D-grade close-up anime boxer rig for Sakura in Godot 4.
## Combines the triangulated SkinnedTorso anime mesh (with seamless facial expression blending
## and real-time 3D soft-body indentation) with modular Sprite2D boxing arm layers and
## 12 live UV-locked anatomical hitboxes.

var pelvis_root: Node2D
var torso: SkinnedTorso
var arm_right_sprite: Sprite2D
var arm_left_sprite: Sprite2D

var hitboxes: Array[HitboxPart] = []
var _zone_hb_map: Dictionary = {} # BodyZone.ZoneId -> HitboxPart

var current_pose: Dictionary = {}
var target_pose: Dictionary = {}
var pose_blend_speed: float = 13.0

var _time: float = 0.0
var _face_key: String = "winded"
var _face_blend: float = 0.0
var _target_face_blend: float = 0.0
var _shiver_intensity: float = 0.0
var _telegraph_flash: float = 0.0
var _telegraph_color: Color = Color(1.0, 0.88, 0.22)
var _telegraph_pos: Vector2 = Vector2.ZERO

# Normalized UV hit zones on sakura_body.png (864 x 1152)
const BODY_UV_ZONES: Dictionary = {
	BodyZone.ZoneId.CHIN:           { "uv": Vector2(404.0/864.0, 442.0/1152.0), "r": Vector2(31.0, 23.0), "prio": 56 },
	BodyZone.ZoneId.FACE_CENTER:    { "uv": Vector2(408.0/864.0, 372.0/1152.0), "r": Vector2(42.0, 34.0), "prio": 54 },
	BodyZone.ZoneId.TEMPLE_RIGHT:   { "uv": Vector2(326.0/864.0, 344.0/1152.0), "r": Vector2(26.0, 30.0), "prio": 52 },
	BodyZone.ZoneId.TEMPLE_LEFT:    { "uv": Vector2(484.0/864.0, 344.0/1152.0), "r": Vector2(26.0, 30.0), "prio": 52 },
	BodyZone.ZoneId.UPPER_ABDOMEN:  { "uv": Vector2(430.0/864.0, 838.0/1152.0), "r": Vector2(46.0, 32.0), "prio": 46 },
	BodyZone.ZoneId.LOWER_ABDOMEN:  { "uv": Vector2(434.0/864.0, 932.0/1152.0), "r": Vector2(48.0, 32.0), "prio": 44 },
	BodyZone.ZoneId.LIVER_FLANK:    { "uv": Vector2(336.0/864.0, 875.0/1152.0), "r": Vector2(34.0, 48.0), "prio": 48 },
	BodyZone.ZoneId.SPLEEN_FLANK:   { "uv": Vector2(528.0/864.0, 872.0/1152.0), "r": Vector2(34.0, 48.0), "prio": 48 },
	BodyZone.ZoneId.SHOULDER_RIGHT: { "uv": Vector2(302.0/864.0, 535.0/1152.0), "r": Vector2(31.0, 35.0), "prio": 66 },
	BodyZone.ZoneId.SHOULDER_LEFT:  { "uv": Vector2(576.0/864.0, 528.0/1152.0), "r": Vector2(35.0, 36.0), "prio": 66 },
}

const BASE_POSE: Dictionary = {
	"body_x": 0.0, "body_y": 0.0,
	"torso_rot": 0.0, "head_rot": 0.0, "head_dip": 0.0,
	"ab_crunch": 0.0, "flank_r": 0.0, "flank_l": 0.0,
	"ar_x": 0.0, "ar_y": 0.0, "ar_rot": 0.0, "ar_sc": 1.0,
	"al_x": 0.0, "al_y": 0.0, "al_rot": 0.0, "al_sc": 1.0,
}

const NAMED_POSES: Dictionary = {
	"idle_balanced":      { "ar_x": 0.0, "ar_y": 0.0, "ar_rot": 0.0, "ar_sc": 1.0, "al_x": 0.0, "al_y": 0.0, "al_rot": 0.0, "al_sc": 1.0 },
	"guard_high":         { "ar_x": 58.0, "ar_y": -30.0, "ar_rot": 0.12, "ar_sc": 1.06, "al_x": -68.0, "al_y": -95.0, "al_rot": -0.26, "al_sc": 1.08, "head_dip": 12.0 },
	"guard_chest":        { "ar_x": 78.0, "ar_y": 95.0, "ar_rot": 0.25, "ar_sc": 0.98, "al_x": -56.0, "al_y": 28.0, "al_rot": -0.12, "al_sc": 1.00, "ab_crunch": 0.12 },
	"guard_liver":        { "ar_x": 44.0, "ar_y": 110.0, "ar_rot": 0.18, "ar_sc": 1.00, "al_x": -15.0, "al_y": -25.0, "al_rot": -0.08, "al_sc": 1.02, "flank_r": 0.18 },
	"guard_open":         { "ar_x": -92.0, "ar_y": 20.0, "ar_rot": -0.32, "ar_sc": 0.95, "al_x": 95.0, "al_y": 20.0, "al_rot": 0.28, "al_sc": 0.96, "head_rot": 0.08 },
	"solar_plexus":       { "body_y": 32.0, "torso_rot": 0.04, "head_rot": 0.10, "head_dip": 42.0, "ab_crunch": 0.85, "ar_x": 76.0, "ar_y": 115.0, "ar_rot": 0.32, "ar_sc": 0.96, "al_x": -64.0, "al_y": 46.0, "al_rot": -0.20, "al_sc": 0.98 },
	"lower_gut":          { "body_y": 92.0, "torso_rot": -0.05, "head_rot": -0.08, "head_dip": 14.0, "ab_crunch": 0.35, "ar_x": -36.0, "ar_y": -18.0, "ar_rot": -0.16, "ar_sc": 0.98, "al_x": 42.0, "al_y": -18.0, "al_rot": 0.16, "al_sc": 1.00 },
	"liver_wince":        { "body_x": 18.0, "body_y": 18.0, "torso_rot": -0.10, "flank_r": 0.42, "ar_x": 36.0, "ar_y": 65.0, "ar_rot": 0.16, "al_x": 12.0, "al_y": 12.0, "al_rot": 0.05 },
	"liver_agony":        { "body_x": -26.0, "body_y": 112.0, "torso_rot": -0.24, "head_rot": -0.22, "head_dip": 36.0, "ab_crunch": 0.55, "flank_r": 0.95, "ar_x": 64.0, "ar_y": 125.0, "ar_rot": 0.34, "ar_sc": 0.96, "al_x": 58.0, "al_y": 86.0, "al_rot": 0.36, "al_sc": 0.94 },
	"spleen_crunch":      { "body_x": -20.0, "body_y": 24.0, "torso_rot": 0.18, "head_rot": 0.14, "flank_l": 0.85, "ar_x": -38.0, "ar_y": 38.0, "ar_rot": -0.14, "al_x": -48.0, "al_y": 56.0, "al_rot": -0.24 },
	"chin_whip":          { "body_y": -10.0, "torso_rot": 0.12, "head_rot": 0.34, "head_dip": -24.0, "ar_x": -58.0, "ar_y": 12.0, "ar_rot": -0.24, "al_x": 58.0, "al_y": 12.0, "al_rot": 0.24 },
	"nose_snap":          { "body_y": -6.0, "torso_rot": -0.04, "head_rot": -0.10, "head_dip": -22.0, "ar_x": 46.0, "ar_y": -28.0, "ar_rot": 0.10, "al_x": -52.0, "al_y": -80.0, "al_rot": -0.20 },
	"temple_left":        { "body_x": -42.0, "body_y": 20.0, "torso_rot": -0.16, "head_rot": -0.28, "ar_x": -65.0, "ar_y": 16.0, "ar_rot": -0.22, "al_x": 20.0, "al_y": -10.0, "al_rot": 0.08 },
	"temple_right":       { "body_x": 42.0, "body_y": 20.0, "torso_rot": 0.16, "head_rot": 0.28, "ar_x": -15.0, "ar_y": -10.0, "ar_rot": -0.06, "al_x": 70.0, "al_y": 16.0, "al_rot": 0.24 },
	"guard_right":        { "ar_x": -22.0, "ar_y": -8.0, "ar_rot": -0.10, "ar_sc": 0.94, "torso_rot": 0.04 },
	"guard_left":         { "al_x": 24.0, "al_y": -8.0, "al_rot": 0.10, "al_sc": 0.94, "torso_rot": -0.04 },
	"ko_down":            { "body_y": 220.0, "torso_rot": 0.32, "head_rot": 0.42, "ar_x": -70.0, "ar_y": 80.0, "ar_rot": -0.40, "al_x": 75.0, "al_y": 80.0, "al_rot": 0.40 },
	"telegraph_jab":      { "body_x": 18.0, "torso_rot": 0.08, "ar_x": 22.0, "ar_y": -14.0, "ar_rot": 0.06, "al_x": 38.0, "al_y": -24.0, "al_rot": 0.14, "al_sc": 1.06 },
	"strike_jab":         { "body_x": -16.0, "body_y": 10.0, "torso_rot": -0.14, "ar_x": 26.0, "ar_y": -12.0, "ar_rot": 0.06, "al_x": -95.0, "al_y": -68.0, "al_rot": -0.30, "al_sc": 1.52 },
	"telegraph_hook":     { "body_x": -34.0, "body_y": 14.0, "torso_rot": -0.18, "head_rot": -0.08, "ar_x": -82.0, "ar_y": 16.0, "ar_rot": -0.34, "ar_sc": 1.10, "al_x": -24.0, "al_y": -40.0, "al_rot": -0.12 },
	"strike_hook":        { "body_x": 32.0, "body_y": 18.0, "torso_rot": 0.20, "ar_x": 115.0, "ar_y": -18.0, "ar_rot": 0.34, "ar_sc": 1.56, "al_x": 24.0, "al_y": 10.0, "al_rot": 0.10 },
	"telegraph_uppercut": { "body_y": 44.0, "ab_crunch": -0.12, "ar_x": -48.0, "ar_y": 112.0, "ar_rot": -0.26, "ar_sc": 1.12, "al_x": -22.0, "al_y": -48.0, "al_rot": -0.14 },
	"strike_uppercut":    { "body_y": -16.0, "torso_rot": 0.16, "ar_x": 86.0, "ar_y": -66.0, "ar_rot": 0.24, "ar_sc": 1.58, "al_x": 24.0, "al_y": 14.0, "al_rot": 0.12 },
}

func _ready() -> void:
	current_pose = BASE_POSE.duplicate()
	target_pose = BASE_POSE.duplicate()
	_build_live2d_rig()
	set_pose("idle_balanced", 20.0)
	_apply_pose(0.0, 0.5)

func set_pose(pose_name: String, blend_speed: float = 13.0) -> void:
	var merged := BASE_POSE.duplicate()
	if NAMED_POSES.has(pose_name):
		var overrides: Dictionary = NAMED_POSES[pose_name]
		for k in overrides.keys():
			merged[k] = overrides[k]
	target_pose = merged
	pose_blend_speed = blend_speed

func set_expression(expr: BishoujoFace.Mood) -> void:
	match expr:
		BishoujoFace.Mood.WINDED:
			_face_key = "winded"; _target_face_blend = 1.0
		BishoujoFace.Mood.TEARY:
			_face_key = "teary"; _target_face_blend = 1.0
		BishoujoFace.Mood.LIVER_AGONY, BishoujoFace.Mood.GRIMACE:
			_face_key = "agony"; _target_face_blend = 1.0
		BishoujoFace.Mood.DIZZY, BishoujoFace.Mood.KO:
			_face_key = "dizzy"; _target_face_blend = 1.0
		_:
			_target_face_blend = 0.0

func set_hitbox_debug(enabled: bool) -> void:
	for hb in hitboxes:
		hb.debug_visible = enabled

func clear_all_dents() -> void:
	if torso != null:
		torso.clear_dents()

func trigger_zone_impact(zone_id: int, global_hit_pos: Vector2 = Vector2.ZERO, is_heavy: bool = false, punch_dir: Vector2 = Vector2.ZERO) -> void:
	var impact_pos := global_hit_pos
	if _zone_hb_map.has(zone_id):
		var hb: HitboxPart = _zone_hb_map[zone_id]
		hb.trigger_hit_flash()
		if impact_pos == Vector2.ZERO:
			impact_pos = hb.global_position

	if zone_id in [BodyZone.ZoneId.GUARD_RIGHT, BodyZone.ZoneId.SHOULDER_RIGHT]:
		arm_right_sprite.modulate = Color(1.0, 0.80, 0.82)
	elif zone_id in [BodyZone.ZoneId.GUARD_LEFT, BodyZone.ZoneId.SHOULDER_LEFT]:
		arm_left_sprite.modulate = Color(1.0, 0.80, 0.82)
	else:
		var is_flank := zone_id in [BodyZone.ZoneId.LIVER_FLANK, BodyZone.ZoneId.SPLEEN_FLANK]
		var is_ab := zone_id in [BodyZone.ZoneId.UPPER_ABDOMEN, BodyZone.ZoneId.LOWER_ABDOMEN] or is_flank
		var soft := 1.25 if is_flank else (1.12 if is_ab else 0.65)
		torso.apply_dent(impact_pos, is_heavy, punch_dir, soft)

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

func update_rig(delta: float, breath_expansion: float, _is_winded: bool, is_ko: bool) -> void:
	_time += delta
	var t := clampf(delta * pose_blend_speed, 0.0, 1.0)
	for k in BASE_POSE.keys():
		current_pose[k] = lerpf(float(current_pose[k]), float(target_pose[k]), t)

	_face_blend = lerpf(_face_blend, _target_face_blend, clampf(delta * 16.0, 0.0, 1.0))
	torso.set_face_overlay(_face_key, _face_blend)

	arm_right_sprite.modulate = arm_right_sprite.modulate.lerp(Color.WHITE, clampf(delta * 10.0, 0.0, 1.0))
	arm_left_sprite.modulate = arm_left_sprite.modulate.lerp(Color.WHITE, clampf(delta * 10.0, 0.0, 1.0))

	if _telegraph_flash > 0.0:
		_telegraph_flash = maxf(0.0, _telegraph_flash - delta * 3.2)
		queue_redraw()

	_apply_pose(delta, breath_expansion, is_ko)

func _apply_pose(_delta: float, breath_expansion: float, is_ko: bool = false) -> void:
	var bob_y := 0.0 if is_ko else sin(_time * 6.2) * 5.5
	var sway_x := 0.0 if is_ko else cos(_time * 3.1) * 9.0
	var shiv_x := sin(_time * 48.0) * _shiver_intensity * 6.0

	pelvis_root.position = Vector2(
		float(current_pose["body_x"]) + sway_x + shiv_x,
		float(current_pose["body_y"]) + bob_y
	)

	torso.torso_rot = float(current_pose["torso_rot"])
	torso.head_rot = float(current_pose["head_rot"])
	torso.head_dip = float(current_pose["head_dip"])
	torso.ab_crunch = float(current_pose["ab_crunch"])
	torso.flank_r = float(current_pose["flank_r"])
	torso.flank_l = float(current_pose["flank_l"])
	torso.breath_exp = breath_expansion
	torso.update_mesh()

	# Position modular anime boxing arm sprites locked to Sakura's deformed shoulder anchors!
	var g_bob := 0.0 if is_ko else sin(_time * 6.2 + 0.6) * 5.0
	var sh_r := torso.deform_uv_to_local(0.32, 0.49)
	arm_right_sprite.position = sh_r + Vector2(-46.0 + float(current_pose["ar_x"]), 58.0 + float(current_pose["ar_y"]) + g_bob)
	arm_right_sprite.rotation = torso.torso_rot * 0.5 + float(current_pose["ar_rot"])
	var ar_s := 0.55 * float(current_pose["ar_sc"])
	arm_right_sprite.scale = Vector2(ar_s, ar_s)

	var sh_l := torso.deform_uv_to_local(0.67, 0.47)
	arm_left_sprite.position = sh_l + Vector2(64.0 + float(current_pose["al_x"]), 92.0 + float(current_pose["al_y"]) - g_bob)
	arm_left_sprite.rotation = torso.torso_rot * 0.5 + float(current_pose["al_rot"])
	var al_s := 0.58 * float(current_pose["al_sc"])
	arm_left_sprite.scale = Vector2(al_s, al_s)

	# Sync all 12 anatomical hitboxes to exact live deformed mesh & glove coordinates!
	for z_id in BODY_UV_ZONES.keys():
		var cfg: Dictionary = BODY_UV_ZONES[z_id]
		var uv: Vector2 = cfg["uv"]
		var hb: HitboxPart = _zone_hb_map[z_id]
		hb.position = torso.deform_uv_to_local(uv.x, uv.y)

	var hb_gr: HitboxPart = _zone_hb_map[BodyZone.ZoneId.GUARD_RIGHT]
	hb_gr.position = arm_right_sprite.position + Vector2(0.0, -78.0).rotated(arm_right_sprite.rotation) * float(current_pose["ar_sc"])
	hb_gr.ellipse_radii = Vector2(64.0, 66.0) * float(current_pose["ar_sc"])

	var hb_gl: HitboxPart = _zone_hb_map[BodyZone.ZoneId.GUARD_LEFT]
	hb_gl.position = arm_left_sprite.position + Vector2(-34.0, 82.0).rotated(arm_left_sprite.rotation) * float(current_pose["al_sc"])
	hb_gl.ellipse_radii = Vector2(76.0, 64.0) * float(current_pose["al_sc"])

func _draw() -> void:
	if _telegraph_flash > 0.0:
		var r := 28.0 + (1.0 - _telegraph_flash) * 60.0
		var col := Color(_telegraph_color.r, _telegraph_color.g, _telegraph_color.b, _telegraph_flash)
		var pts := PackedVector2Array()
		for i in range(8):
			var a := float(i) * (TAU / 8.0)
			var rad := r if (i % 2 == 0) else r * 0.28
			pts.append(_telegraph_pos + Vector2(cos(a) * rad, sin(a) * rad))
		draw_colored_polygon(pts, col)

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
	_zone_hb_map[zone_id] = hb
	return hb

func _build_live2d_rig() -> void:
	pelvis_root = Node2D.new()
	pelvis_root.name = "PelvisRoot"
	add_child(pelvis_root)

	torso = SkinnedTorso.new()
	torso.name = "SkinnedTorso"
	torso.z_index = 5
	pelvis_root.add_child(torso)

	arm_right_sprite = Sprite2D.new()
	arm_right_sprite.name = "RearArmRight"
	arm_right_sprite.texture = load("res://assets/sprites/sakura_arm_right.png")
	arm_right_sprite.z_index = 14
	pelvis_root.add_child(arm_right_sprite)

	arm_left_sprite = Sprite2D.new()
	arm_left_sprite.name = "LeadArmLeft"
	arm_left_sprite.texture = load("res://assets/sprites/sakura_arm_left.png")
	arm_left_sprite.z_index = 18
	pelvis_root.add_child(arm_left_sprite)

	for z_id in BODY_UV_ZONES.keys():
		var cfg: Dictionary = BODY_UV_ZONES[z_id]
		_add_hitbox(pelvis_root, z_id, int(cfg["prio"]), Vector2.ZERO, cfg["r"])

	_add_hitbox(pelvis_root, BodyZone.ZoneId.GUARD_RIGHT, 100, Vector2.ZERO, Vector2(64.0, 66.0))
	_add_hitbox(pelvis_root, BodyZone.ZoneId.GUARD_LEFT, 100, Vector2.ZERO, Vector2(76.0, 64.0))
