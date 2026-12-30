class_name BishoujoRig
extends Node2D

## Live2D-grade close-up anime boxer rig for Sakura in Godot 4.
## Enforces RIGGING_RULES.md: shoulder sockets are mathematically locked to SkinnedTorso
## (max clavicle drift <= 10px), arms deform via shoulder-pinned DeformableArm meshes
## so limbs NEVER detach or fall apart during any guard, hit reaction, or attack.

const MAX_SHOULDER_DRIFT := 10.0
const MAX_TORSO_ROT := 0.22
const MAX_HEAD_ROT := 0.28
const ABDOMEN_MAX_SCREEN_Y := 692.0

const SHOULDER_R_TORSO_UV := Vector2(0.345, 0.505)
const SHOULDER_L_TORSO_UV := Vector2(0.66, 0.47)

var pelvis_root: Node2D
var torso: SkinnedTorso
var arm_r: DeformableArm
var arm_l: DeformableArm
var shadow_ragdoll: ShadowRagdollBridge = ShadowRagdollBridge.new()

var hitboxes: Array[HitboxPart] = []
var _zone_hb_map: Dictionary = {}

var current_pose: Dictionary = {}
var target_pose: Dictionary = {}
var pose_blend_speed: float = 13.0
var cam_lift_y: float = 0.0

var _time: float = 0.0
var _face_key: String = "winded"
var _face_blend: float = 0.0
var _target_face_blend: float = 0.0
var _shiver_intensity: float = 0.0
var _telegraph_flash: float = 0.0
var _telegraph_color: Color = Color(1.0, 0.88, 0.22)
var _telegraph_pos: Vector2 = Vector2.ZERO

const BODY_UV_ZONES: Dictionary = {
	BodyZone.ZoneId.CHIN:           { "uv": Vector2(404.0/864.0, 442.0/1152.0), "r": Vector2(31.0, 23.0), "prio": 56 },
	BodyZone.ZoneId.FACE_CENTER:    { "uv": Vector2(408.0/864.0, 372.0/1152.0), "r": Vector2(42.0, 34.0), "prio": 54 },
	BodyZone.ZoneId.TEMPLE_RIGHT:   { "uv": Vector2(326.0/864.0, 344.0/1152.0), "r": Vector2(26.0, 30.0), "prio": 52 },
	BodyZone.ZoneId.TEMPLE_LEFT:    { "uv": Vector2(484.0/864.0, 344.0/1152.0), "r": Vector2(26.0, 30.0), "prio": 52 },
	BodyZone.ZoneId.CHEST_STERNUM:  { "uv": Vector2(388.0/864.0, 608.0/1152.0), "r": Vector2(37.0, 30.0), "prio": 50 },
	BodyZone.ZoneId.CHEST_SOFT_R:   { "uv": Vector2(326.0/864.0, 680.0/1152.0), "r": Vector2(35.0, 33.0), "prio": 51 },
	BodyZone.ZoneId.CHEST_SOFT_L:   { "uv": Vector2(458.0/864.0, 688.0/1152.0), "r": Vector2(35.0, 33.0), "prio": 51 },
	BodyZone.ZoneId.UPPER_ABDOMEN:  { "uv": Vector2(426.0/864.0, 796.0/1152.0), "r": Vector2(35.0, 24.0), "prio": 49 },
	BodyZone.ZoneId.NAVEL_CENTER:   { "uv": Vector2(432.0/864.0, 864.0/1152.0), "r": Vector2(36.0, 25.0), "prio": 50 },
	BodyZone.ZoneId.STOMACH:        { "uv": Vector2(498.0/864.0, 830.0/1152.0), "r": Vector2(31.0, 26.0), "prio": 50 },
	BodyZone.ZoneId.LOWER_ABDOMEN:  { "uv": Vector2(432.0/864.0, 938.0/1152.0), "r": Vector2(39.0, 28.0), "prio": 46 },
	BodyZone.ZoneId.LIVER_FLANK:    { "uv": Vector2(340.0/864.0, 858.0/1152.0), "r": Vector2(31.0, 40.0), "prio": 49 },
	BodyZone.ZoneId.SPLEEN_FLANK:   { "uv": Vector2(544.0/864.0, 860.0/1152.0), "r": Vector2(28.0, 35.0), "prio": 49 },
	BodyZone.ZoneId.OBLIQUE_LOW:    { "uv": Vector2(524.0/864.0, 930.0/1152.0), "r": Vector2(30.0, 32.0), "prio": 48 },
	BodyZone.ZoneId.SHOULDER_RIGHT: { "uv": Vector2(302.0/864.0, 535.0/1152.0), "r": Vector2(31.0, 35.0), "prio": 66 },
	BodyZone.ZoneId.SHOULDER_LEFT:  { "uv": Vector2(576.0/864.0, 528.0/1152.0), "r": Vector2(35.0, 36.0), "prio": 66 },
}

# Joint-Locked Pose Parameters (ONLY clavicle shrug <= 10px, rotation, glove pull, and foreshorten scale!)
const BASE_POSE: Dictionary = {
	"body_x": 0.0, "body_y": 0.0,
	"torso_rot": 0.0, "head_rot": 0.0, "head_dip": 0.0,
	"ab_crunch": 0.0, "flank_r": 0.0, "flank_l": 0.0,
	# Right rear arm (screen-left)
	"ar_sh_x": 0.0, "ar_sh_y": 0.0, "ar_rot": 0.0, "ar_px": 0.0, "ar_py": 0.0, "ar_sc": 1.0,
	# Left lead arm (screen-right)
	"al_sh_x": 0.0, "al_sh_y": 0.0, "al_rot": 0.0, "al_px": 0.0, "al_py": 0.0, "al_sc": 1.0,
}

const NAMED_POSES: Dictionary = {
	"idle_balanced":      {},
	"guard_high":         { "ar_sh_y": -6.0, "ar_rot": 0.24, "ar_px": 28.0, "ar_py": -18.0, "ar_sc": 1.06, "al_sh_y": -6.0, "al_rot": -0.30, "al_px": -32.0, "al_py": -34.0, "al_sc": 1.08, "head_dip": 10.0 },
	"guard_chest":        { "ar_sh_y": 5.0,  "ar_rot": 0.28, "ar_px": 34.0, "ar_py": 32.0,  "ar_sc": 0.98, "al_sh_y": 4.0,  "al_rot": -0.18, "al_px": -34.0, "al_py": 18.0,  "al_sc": 1.00, "ab_crunch": 0.14 },
	"guard_liver":        { "ar_sh_y": 6.0,  "ar_rot": 0.22, "ar_px": 22.0, "ar_py": 38.0,  "ar_sc": 1.00, "al_rot": -0.10, "al_px": -12.0, "al_py": -16.0, "al_sc": 1.02, "flank_r": 0.18 },
	"guard_open":         { "ar_rot": -0.34, "ar_px": -36.0, "ar_py": 8.0,  "ar_sc": 0.95, "al_rot": 0.32, "al_px": 38.0, "al_py": 8.0, "al_sc": 0.96, "head_rot": 0.08 },
	# === DISTINCT PHYSIOLOGICAL HIT POSES (Guard slackens & opens outward on impact!) ===
	"jab_flinch":         { "body_y": 2.0, "torso_rot": 0.02, "head_rot": 0.03, "head_dip": 12.0, "ab_crunch": 0.22, "ar_sh_y": 3.0, "ar_rot": -0.08, "ar_px": -8.0, "ar_py": 14.0, "ar_sc": 1.02, "al_sh_y": 3.0, "al_rot": 0.08, "al_px": 10.0, "al_py": 14.0, "al_sc": 1.02 },
	"straight_bow":       { "body_y": 4.0, "torso_rot": 0.03, "head_rot": 0.06, "head_dip": 48.0, "ab_crunch": 1.00, "ar_sh_y": 9.0, "ar_rot": -0.26, "ar_px": -24.0, "ar_py": 48.0, "ar_sc": 1.13, "al_sh_y": 9.0, "al_rot": 0.26, "al_px": 26.0, "al_py": 46.0, "al_sc": 1.13 },
	"hook_crunch_l":      { "body_x": 26.0, "body_y": 6.0, "torso_rot": 0.19, "head_rot": 0.22, "head_dip": 32.0, "ab_crunch": 0.75, "flank_r": 0.85, "ar_sh_y": 8.0, "ar_rot": -0.24, "ar_px": -24.0, "ar_py": 38.0, "ar_sc": 1.09, "al_sh_y": 6.0, "al_rot": 0.30, "al_px": 30.0, "al_py": 34.0, "al_sc": 1.09 },
	"hook_crunch_r":      { "body_x": -26.0, "body_y": 6.0, "torso_rot": -0.19, "head_rot": -0.22, "head_dip": 32.0, "ab_crunch": 0.75, "flank_l": 0.85, "ar_sh_y": 6.0, "ar_rot": -0.30, "ar_px": -30.0, "ar_py": 34.0, "ar_sc": 1.09, "al_sh_y": 8.0, "al_rot": 0.24, "al_px": 24.0, "al_py": 38.0, "al_sc": 1.09 },
	"solar_plexus":       { "body_y": 0.0, "torso_rot": 0.03, "head_rot": 0.08, "head_dip": 42.0, "ab_crunch": 0.85, "ar_sh_y": 8.0, "ar_rot": -0.20, "ar_px": -20.0, "ar_py": 42.0, "ar_sc": 1.10, "al_sh_y": 8.0, "al_rot": 0.20, "al_px": 22.0, "al_py": 40.0, "al_sc": 1.10 },
	"stomach_wince":      { "body_x": -6.0, "body_y": 0.0, "torso_rot": 0.05, "head_rot": 0.06, "head_dip": 34.0, "ab_crunch": 0.75, "ar_sh_y": 7.0, "ar_rot": -0.16, "ar_px": -16.0, "ar_py": 36.0, "ar_sc": 1.08, "al_sh_y": 7.0, "al_rot": 0.18, "al_px": 18.0, "al_py": 36.0, "al_sc": 1.08 },
	"stomach_cramp":      { "body_x": -10.0, "body_y": 20.0, "torso_rot": 0.09, "head_rot": 0.12, "head_dip": 46.0, "ab_crunch": 0.95, "ar_sh_y": 9.0, "ar_rot": -0.24, "ar_px": -22.0, "ar_py": 46.0, "ar_sc": 1.12, "al_sh_y": 9.0, "al_rot": 0.24, "al_px": 24.0, "al_py": 44.0, "al_sc": 1.12 },
	"lower_gut":          { "body_y": 0.0, "torso_rot": -0.04, "head_rot": -0.06, "head_dip": 32.0, "ab_crunch": 0.72, "ar_sh_y": 7.0, "ar_rot": -0.22, "ar_px": -20.0, "ar_py": 36.0, "ar_sc": 1.08, "al_sh_y": 7.0, "al_rot": 0.22, "al_px": 22.0, "al_py": 36.0, "al_sc": 1.08 },
	"liver_wince":        { "body_x": 8.0, "body_y": 0.0, "torso_rot": -0.05, "head_dip": 30.0, "ab_crunch": 0.70, "ar_sh_y": 7.0, "ar_rot": -0.14, "ar_px": -14.0, "ar_py": 34.0, "ar_sc": 1.08, "al_sh_y": 6.0, "al_rot": 0.16, "al_px": 16.0, "al_py": 30.0, "al_sc": 1.08 },
	"liver_agony":        { "body_x": -18.0, "body_y": 64.0, "torso_rot": -0.14, "head_rot": -0.18, "head_dip": 44.0, "ab_crunch": 0.95, "ar_sh_y": 9.0, "ar_rot": -0.18, "ar_px": -14.0, "ar_py": 48.0, "ar_sc": 1.12, "al_sh_y": 9.0, "al_rot": 0.30, "al_px": 28.0, "al_py": 46.0, "al_sc": 1.11 },
	"spleen_crunch":      { "body_x": -10.0, "body_y": 0.0, "torso_rot": 0.08, "head_rot": 0.10, "head_dip": 32.0, "ab_crunch": 0.74, "ar_sh_y": 7.0, "ar_rot": -0.22, "ar_px": -22.0, "ar_py": 36.0, "ar_sc": 1.08, "al_sh_y": 8.0, "al_rot": 0.20, "al_px": 20.0, "al_py": 38.0, "al_sc": 1.08 },
	"chin_whip":          { "body_y": -8.0, "torso_rot": 0.10, "head_rot": 0.26, "head_dip": -20.0, "ar_sh_y": 4.0, "ar_rot": -0.28, "ar_px": -30.0, "ar_py": 22.0, "ar_sc": 0.95, "al_sh_y": 4.0, "al_rot": 0.28, "al_px": 30.0, "al_py": 22.0, "al_sc": 0.95 },
	"nose_snap":          { "body_y": -5.0, "torso_rot": -0.04, "head_rot": -0.09, "head_dip": -18.0, "ar_sh_y": 3.0, "ar_rot": -0.22, "ar_px": -26.0, "ar_py": 18.0, "ar_sc": 0.96, "al_sh_y": 3.0, "al_rot": 0.22, "al_px": 26.0, "al_py": 18.0, "al_sc": 0.96 },
	"temple_left":        { "body_x": -34.0, "body_y": 16.0, "torso_rot": -0.14, "head_rot": -0.24, "ar_sh_y": 5.0, "ar_rot": -0.26, "ar_px": -30.0, "ar_py": 26.0, "ar_sc": 0.95, "al_sh_y": 5.0, "al_rot": 0.22, "al_px": 24.0, "al_py": 24.0, "al_sc": 0.96 },
	"temple_right":       { "body_x": 34.0,  "body_y": 16.0, "torso_rot": 0.14,  "head_rot": 0.24,  "ar_sh_y": 5.0, "ar_rot": -0.20, "ar_px": -22.0, "ar_py": 24.0, "ar_sc": 0.96, "al_sh_y": 5.0, "al_rot": 0.28, "al_px": 30.0, "al_py": 26.0, "al_sc": 0.95 },
	"chest_jolt":         { "body_y": -12.0, "torso_rot": -0.04, "head_rot": -0.08, "head_dip": -12.0, "ar_sh_y": -4.0, "ar_rot": -0.36, "ar_px": -38.0, "ar_py": 10.0, "ar_sc": 0.94, "al_sh_y": -4.0, "al_rot": 0.36, "al_px": 38.0, "al_py": 10.0, "al_sc": 0.94 },
	"chest_wince_r":      { "body_x": 12.0,  "body_y": 4.0, "torso_rot": -0.09, "head_rot": -0.06, "head_dip": 8.0, "ar_sh_y": 4.0, "ar_rot": 0.16, "ar_px": 16.0, "ar_py": 22.0, "ar_sc": 0.96, "al_sh_y": 3.0, "al_rot": -0.10, "al_px": -12.0, "al_py": 16.0, "al_sc": 0.96 },
	"chest_wince_l":      { "body_x": -12.0, "body_y": 4.0, "torso_rot": 0.09,  "head_rot": 0.06,  "head_dip": 8.0, "ar_sh_y": 3.0, "ar_rot": 0.10, "ar_px": 12.0, "ar_py": 16.0, "ar_sc": 0.96, "al_sh_y": 4.0, "al_rot": -0.16, "al_px": -16.0, "al_py": 22.0, "al_sc": 0.96 },
	"guard_right":        { "ar_sh_x": -4.0, "ar_rot": -0.12, "ar_px": -14.0, "ar_sc": 0.94, "torso_rot": 0.03 },
	"guard_left":         { "al_sh_x": 4.0,  "al_rot": 0.12,  "al_px": 14.0,  "al_sc": 0.94, "torso_rot": -0.03 },
	"uppercut_chin":      { "body_y": -24.0, "torso_rot": 0.12, "head_rot": 0.22, "head_dip": -24.0, "ar_sh_y": -4.0, "ar_rot": -0.36, "ar_px": -38.0, "ar_py": 20.0, "ar_sc": 0.94, "al_sh_y": -4.0, "al_rot": 0.36, "al_px": 38.0, "al_py": 20.0, "al_sc": 0.94 },
	"uppercut_solar":     { "body_y": -26.0, "torso_rot": 0.05, "head_rot": 0.08, "head_dip": 44.0, "ab_crunch": 0.90, "ar_sh_y": -2.0, "ar_rot": -0.34, "ar_px": -36.0, "ar_py": -12.0, "ar_sc": 1.10, "al_sh_y": -2.0, "al_rot": 0.34, "al_px": 36.0, "al_py": -12.0, "al_sc": 1.10 },
	"uppercut_gut":       { "body_y": -26.0, "torso_rot": -0.06, "head_rot": -0.06, "head_dip": 38.0, "ab_crunch": 0.85, "ar_sh_y": -2.0, "ar_rot": -0.34, "ar_px": -36.0, "ar_py": -10.0, "ar_sc": 1.09, "al_sh_y": -2.0, "al_rot": 0.34, "al_px": 36.0, "al_py": -10.0, "al_sc": 1.09 },
	"uppercut_guard_split":{ "body_y": -8.0, "torso_rot": 0.02, "ar_sh_y": -6.0, "ar_rot": -0.38, "ar_px": -40.0, "ar_py": -14.0, "ar_sc": 0.95, "al_sh_y": -6.0, "al_rot": 0.38, "al_px": 40.0, "al_py": -14.0, "al_sc": 0.95 },
	"ko_down":            { "body_y": 195.0, "torso_rot": 0.22, "head_rot": 0.28, "ar_rot": -0.36, "ar_px": -28.0, "ar_py": 32.0, "al_rot": 0.36, "al_px": 28.0, "al_py": 32.0 },
	# === TELEGRAPH & STRIKE POSES (Shoulder welded, glove thrusts forward via foreshortening!) ===
	"telegraph_jab":      { "body_x": 14.0, "torso_rot": 0.07, "ar_rot": 0.10, "ar_px": 14.0, "al_sh_x": 5.0, "al_rot": 0.18, "al_px": 22.0, "al_py": -14.0, "al_sc": 1.05 },
	"strike_jab":         { "body_x": -14.0, "body_y": 8.0, "torso_rot": -0.12, "ar_rot": 0.10, "ar_px": 14.0, "al_sh_x": -6.0, "al_rot": -0.30, "al_px": -42.0, "al_py": -24.0, "al_sc": 1.36 },
	"telegraph_hook":     { "body_x": -28.0, "body_y": 12.0, "torso_rot": -0.16, "head_rot": -0.08, "ar_sh_x": -6.0, "ar_rot": -0.34, "ar_px": -36.0, "ar_py": 8.0, "ar_sc": 1.08, "al_rot": -0.14, "al_px": -16.0, "al_py": -18.0 },
	"strike_hook":        { "body_x": 26.0,  "body_y": 14.0, "torso_rot": 0.18,  "ar_sh_x": 6.0,  "ar_rot": 0.34,  "ar_px": 44.0,  "ar_py": -10.0, "ar_sc": 1.36, "al_rot": 0.12, "al_px": 16.0 },
	"telegraph_uppercut": { "body_y": 38.0, "ab_crunch": -0.10, "ar_sh_y": 6.0, "ar_rot": -0.26, "ar_px": -20.0, "ar_py": 42.0, "ar_sc": 1.10, "al_rot": -0.16, "al_px": -16.0, "al_py": -20.0 },
	"strike_uppercut":    { "body_y": -14.0, "torso_rot": 0.14, "ar_sh_y": -6.0, "ar_rot": 0.28, "ar_px": 36.0, "ar_py": -34.0, "ar_sc": 1.38, "al_rot": 0.14, "al_px": 16.0 },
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
		BishoujoFace.Mood.AB_GRIT:
			_face_key = "ab_grit"; _target_face_blend = 1.0
		BishoujoFace.Mood.AB_EXHALE_BURST:
			_face_key = "ab_exhale_burst"; _target_face_blend = 1.0
		BishoujoFace.Mood.AB_WHEEZE_LOCK:
			_face_key = "ab_wheeze_lock"; _target_face_blend = 1.0
		BishoujoFace.Mood.AB_HOLLOW_GASP:
			_face_key = "ab_hollow_gasp"; _target_face_blend = 1.0
		BishoujoFace.Mood.AB_GASP, BishoujoFace.Mood.WINDED:
			_face_key = "ab_gasp"; _target_face_blend = 1.0
		BishoujoFace.Mood.AB_GAG_HEAVE:
			_face_key = "ab_gag_heave"; _target_face_blend = 1.0
		BishoujoFace.Mood.AB_NAUSEA:
			_face_key = "ab_nausea"; _target_face_blend = 1.0
		BishoujoFace.Mood.AB_SHOCK, BishoujoFace.Mood.LIVER_AGONY:
			_face_key = "ab_shock"; _target_face_blend = 1.0
		BishoujoFace.Mood.TEARY:
			_face_key = "teary"; _target_face_blend = 1.0
		BishoujoFace.Mood.GRIMACE:
			_face_key = "ab_grit"; _target_face_blend = 1.0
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
	if shadow_ragdoll != null:
		shadow_ragdoll.reset()

func trigger_zone_impact(zone_id: int, global_hit_pos: Vector2 = Vector2.ZERO, is_heavy: bool = false, punch_dir: Vector2 = Vector2.ZERO) -> void:
	if shadow_ragdoll != null:
		shadow_ragdoll.apply_zone_impulse(zone_id, is_heavy, punch_dir)
	var impact_pos := global_hit_pos
	if _zone_hb_map.has(zone_id):
		var hb: HitboxPart = _zone_hb_map[zone_id]
		hb.trigger_hit_flash()
		if impact_pos == Vector2.ZERO:
			impact_pos = hb.global_position

	if zone_id in [BodyZone.ZoneId.GUARD_RIGHT, BodyZone.ZoneId.SHOULDER_RIGHT]:
		arm_r.trigger_impact()
	elif zone_id in [BodyZone.ZoneId.GUARD_LEFT, BodyZone.ZoneId.SHOULDER_LEFT]:
		arm_l.trigger_impact()
	else:
		var is_flank := zone_id in [BodyZone.ZoneId.LIVER_FLANK, BodyZone.ZoneId.SPLEEN_FLANK, BodyZone.ZoneId.OBLIQUE_LOW]
		var is_ab := zone_id in [BodyZone.ZoneId.UPPER_ABDOMEN, BodyZone.ZoneId.NAVEL_CENTER, BodyZone.ZoneId.STOMACH, BodyZone.ZoneId.LOWER_ABDOMEN] or is_flank
		var soft := 1.25 if is_flank else (1.15 if is_ab else 0.55)
		torso.apply_dent(impact_pos, is_heavy, punch_dir, soft)
		# Rule 5: Queue Phase-2 muscular contraction after 0.07s inertial hold!
		var p_mult := 1.0 if is_heavy else 0.65
		match zone_id:
			BodyZone.ZoneId.UPPER_ABDOMEN:
				torso.trigger_ab_manga_anim("solar", is_heavy, false)
				torso.trigger_head_angle("", 0.0)
				torso.queue_abdominal_contraction(0.92 * p_mult, 0.15 * p_mult, 0.15 * p_mult, 0.85 * p_mult, 0.18 * p_mult, 0.07, 0.48)
			BodyZone.ZoneId.NAVEL_CENTER:
				torso.trigger_ab_manga_anim("navel", is_heavy, false)
				torso.trigger_head_angle("", 0.0)
				torso.queue_abdominal_contraction(1.02 * p_mult, 0.22 * p_mult, 0.22 * p_mult, 0.96 * p_mult, 0.52 * p_mult, 0.07, 0.54)
			BodyZone.ZoneId.STOMACH:
				torso.trigger_ab_manga_anim("stomach", is_heavy, false)
				torso.trigger_head_angle("", 0.0)
				torso.queue_abdominal_contraction(0.55 * p_mult, 0.0, 0.55 * p_mult, 0.58 * p_mult, 0.28 * p_mult, 0.07, 0.52)
			BodyZone.ZoneId.LOWER_ABDOMEN:
				torso.trigger_ab_manga_anim("lower", is_heavy, false)
				torso.trigger_head_angle("", 0.0)
				torso.queue_abdominal_contraction(0.42 * p_mult, 0.0, 0.0, -0.18 * p_mult, 0.95 * p_mult, 0.07, 0.45)
			BodyZone.ZoneId.LIVER_FLANK:
				torso.trigger_ab_manga_anim("liver", is_heavy, false)
				torso.trigger_head_angle("", 0.0)
				torso.queue_abdominal_contraction(0.18 * p_mult, 0.62 * p_mult, 0.0, 0.25 * p_mult, 0.20 * p_mult, 0.07, 0.36)
			BodyZone.ZoneId.SPLEEN_FLANK:
				torso.trigger_ab_manga_anim("spleen", is_heavy, false)
				torso.trigger_head_angle("", 0.0)
				torso.queue_abdominal_contraction(0.18 * p_mult, 0.0, 0.85 * p_mult, 0.22 * p_mult, 0.18 * p_mult, 0.07, 0.46)
			BodyZone.ZoneId.OBLIQUE_LOW:
				torso.trigger_ab_manga_anim("oblique", is_heavy, false)
				torso.trigger_head_angle("", 0.0)
				torso.queue_abdominal_contraction(0.30 * p_mult, 0.0, 0.82 * p_mult, 0.20 * p_mult, 0.72 * p_mult, 0.07, 0.48)
			BodyZone.ZoneId.CHEST_STERNUM:
				torso.trigger_chest_anim("chest_sternum", 0.56 if is_heavy else 0.38, 0.0)
				if is_heavy:
					torso.trigger_head_angle("head_up", 0.22)
				else:
					torso.trigger_head_angle("", 0.0)
			BodyZone.ZoneId.CHEST_SOFT_R:
				torso.trigger_chest_anim("chest_r", 0.56 if is_heavy else 0.38, 13.5 if is_heavy else 8.5)
				torso.trigger_head_angle("", 0.0)
			BodyZone.ZoneId.CHEST_SOFT_L:
				torso.trigger_chest_anim("chest_l", 0.56 if is_heavy else 0.38, 13.5 if is_heavy else 8.5)
				torso.trigger_head_angle("", 0.0)
			BodyZone.ZoneId.CHIN:
				torso.trigger_head_angle("head_up", 0.30 if is_heavy else 0.22)
				if torso.phys != null:
					var h_imp := 7.5 if is_heavy else 4.5
			BodyZone.ZoneId.FACE_CENTER:
				torso.trigger_head_angle("", 0.0)
				if torso.phys != null:
					var h_imp := 7.5 if is_heavy else 4.5
					torso.phys.apply_hair_impulse(h_imp, -h_imp)
			BodyZone.ZoneId.TEMPLE_RIGHT:
				torso.trigger_head_angle("head_turn_right", 0.56 if is_heavy else 0.38)
				if torso.phys != null:
					var h_imp := 7.5 if is_heavy else 4.5
					torso.phys.apply_hair_impulse(h_imp, -h_imp)
			BodyZone.ZoneId.TEMPLE_LEFT:
				torso.trigger_head_angle("head_turn_left", 0.56 if is_heavy else 0.38)
				if torso.phys != null:
					var h_imp := 7.5 if is_heavy else 4.5
					torso.phys.apply_hair_impulse(h_imp, -h_imp)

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
	# Proposal C (Seamless Body Coverage): bridge tiny inter-zone seams inside Sakura's silhouette,
	# while strictly returning null on empty arena background!
	var near: HitboxPart = null
	var best_d2: float = 1.96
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

func update_rig(delta: float, breath_expansion: float, _is_winded: bool, is_ko: bool, lucidity: float = 100.0) -> void:
	_time += delta
	var t := clampf(delta * pose_blend_speed, 0.0, 1.0)
	for k in BASE_POSE.keys():
		current_pose[k] = lerpf(float(current_pose[k]), float(target_pose[k]), t)

	if shadow_ragdoll != null:
		shadow_ragdoll.step(delta, lucidity, is_ko)

	_face_blend = lerpf(_face_blend, _target_face_blend, clampf(delta * 42.0, 0.0, 1.0))
	torso.set_face_overlay(_face_key, _face_blend)

	if _telegraph_flash > 0.0:
		_telegraph_flash = maxf(0.0, _telegraph_flash - delta * 3.2)
		queue_redraw()

	_apply_pose(delta, breath_expansion, is_ko)

func _apply_pose(_delta: float, breath_expansion: float, is_ko: bool = false) -> void:
	var bob_y := 0.0 if is_ko else sin(_time * 6.2) * 5.5
	var sway_x := 0.0 if is_ko else cos(_time * 3.1) * 9.0
	var shiv_x := sin(_time * 48.0) * _shiver_intensity * 6.0

	# Option A Hybrid: 60% Shadow 3D Active-Ragdoll physics + 40% Original 2.5D Pose
	var rag := shadow_ragdoll.get_25d_offsets() if shadow_ragdoll != null else {}
	var glk: float = float(rag.get("gaze_lock", 1.0))
	var rag_roll: float = float(rag.get("torso_roll", 0.0))
	var rag_hrot: float = float(rag.get("head_rot_add", 0.0))
	var rag_hdip: float = float(rag.get("head_dip_px", 0.0))
	var rag_bdrop: float = float(rag.get("body_drop_px", 0.0))

	pelvis_root.position = Vector2(
		float(current_pose["body_x"]) + sway_x + shiv_x,
		float(current_pose["body_y"]) + bob_y + rag_bdrop * 0.45
	)

	# Enforce Rule 3 & Rule 5: Spine clamps; willpower anti-droop resists head_dip while gaze_lock is high!
	var blended_torso_rot := float(current_pose["torso_rot"]) * 0.45 + rag_roll * 0.60
	var blended_head_rot := float(current_pose["head_rot"]) * 0.45 + rag_hrot * 0.60
	var blended_head_dip := float(current_pose["head_dip"]) * (1.0 - 0.60 * glk) + rag_hdip * 0.65
	torso.torso_rot = clampf(blended_torso_rot, -MAX_TORSO_ROT, MAX_TORSO_ROT)
	torso.head_rot = clampf(blended_head_rot, -MAX_HEAD_ROT, MAX_HEAD_ROT)
	torso.head_dip = clampf(blended_head_dip, -26.0, 44.0)
	torso.breath_exp = breath_expansion
	torso.update_mesh()

	# Rule 6 (Hard Abdomen-In-Frame Rule): Abdomen NEVER leaves the 720px viewport!
	# Whenever bending/folding pushes lower abdomen past ABDOMEN_MAX_SCREEN_Y (692px), lift framing upward immediately.
	if not is_ko:
		var ab_bot_y := get_abdomen_bottom_screen_y()
		var needed_lift := maxf(0.0, ab_bot_y - ABDOMEN_MAX_SCREEN_Y)
		if needed_lift >= cam_lift_y:
			cam_lift_y = needed_lift
		else:
			cam_lift_y = lerpf(cam_lift_y, needed_lift, clampf(_delta * 9.0, 0.0, 1.0))
			if cam_lift_y < 0.25:
				cam_lift_y = 0.0
	else:
		cam_lift_y = lerpf(cam_lift_y, 0.0, clampf(_delta * 6.0, 0.0, 1.0))
	pelvis_root.position.y -= cam_lift_y

	# Enforce Rule 1 & Rule 2: Weld shoulder-pinned DeformableArm meshes directly to deformed torso sockets!
	var g_bob := 0.0 if is_ko else sin(_time * 6.2 + 0.6) * 4.5
	var sh_r := torso.deform_uv_to_local(SHOULDER_R_TORSO_UV.x, SHOULDER_R_TORSO_UV.y)
	arm_r.shoulder_anchor = sh_r
	arm_r.clavicle_shift = Vector2(float(current_pose["ar_sh_x"]), float(current_pose["ar_sh_y"]))
	arm_r.arm_rot = torso.torso_rot * 0.45 + float(current_pose["ar_rot"])
	arm_r.glove_pull = Vector2(float(current_pose["ar_px"]), float(current_pose["ar_py"]) + g_bob)
	arm_r.glove_scale = float(current_pose["ar_sc"])
	arm_r.update_arm_mesh()

	var sh_l := torso.deform_uv_to_local(SHOULDER_L_TORSO_UV.x, SHOULDER_L_TORSO_UV.y)
	arm_l.shoulder_anchor = sh_l
	arm_l.clavicle_shift = Vector2(float(current_pose["al_sh_x"]), float(current_pose["al_sh_y"]))
	arm_l.arm_rot = torso.torso_rot * 0.45 + float(current_pose["al_rot"])
	arm_l.glove_pull = Vector2(float(current_pose["al_px"]), float(current_pose["al_py"]) - g_bob)
	arm_l.glove_scale = float(current_pose["al_sc"])
	arm_l.update_arm_mesh()

	# Sync all 12 anatomical hitboxes to exact live deformed mesh & glove coordinates!
	for z_id in BODY_UV_ZONES.keys():
		var cfg: Dictionary = BODY_UV_ZONES[z_id]
		var uv: Vector2 = cfg["uv"]
		var hb: HitboxPart = _zone_hb_map[z_id]
		hb.position = torso.deform_uv_to_local(uv.x, uv.y)

	var hb_gr: HitboxPart = _zone_hb_map[BodyZone.ZoneId.GUARD_RIGHT]
	hb_gr.position = arm_r.get_glove_local_position()
	hb_gr.ellipse_radii = Vector2(62.0, 64.0) * clampf(arm_r.glove_scale, 0.92, 1.38)

	var hb_gl: HitboxPart = _zone_hb_map[BodyZone.ZoneId.GUARD_LEFT]
	hb_gl.position = arm_l.get_glove_local_position()
	hb_gl.ellipse_radii = Vector2(72.0, 62.0) * clampf(arm_l.glove_scale, 0.92, 1.38)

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

	# Shoulder-pinned mesh arms (Rule 1 & Rule 2)
	arm_r = DeformableArm.new()
	arm_r.name = "RearArmRight"
	arm_r.is_lead_arm = false
	arm_r.z_index = 14
	arm_r.modulate.a = 0.55
	pelvis_root.add_child(arm_r)
	arm_r.setup(
		load("res://assets/sprites/sakura_arm_right.png"),
		191.0, 333.0,
		Vector2(0.65, 0.44), # Snug shoulder/chest weld point on arm_right texture
		Vector2(0.50, 0.25), # Red boxing glove center
		0.45
	)

	arm_l = DeformableArm.new()
	arm_l.name = "LeadArmLeft"
	arm_l.is_lead_arm = true
	arm_l.z_index = 18
	arm_l.modulate.a = 0.55
	pelvis_root.add_child(arm_l)
	arm_l.setup(
		load("res://assets/sprites/sakura_arm_left.png"),
		256.0, 304.0,
		Vector2(0.20, 0.20), # Deltoid shoulder cap weld point on arm_left texture
		Vector2(0.40, 0.72), # Red boxing glove center
		0.44
	)

	for z_id in BODY_UV_ZONES.keys():
		var cfg: Dictionary = BODY_UV_ZONES[z_id]
		_add_hitbox(pelvis_root, z_id, int(cfg["prio"]), Vector2.ZERO, cfg["r"])

	_add_hitbox(pelvis_root, BodyZone.ZoneId.GUARD_RIGHT, 100, Vector2.ZERO, Vector2(62.0, 64.0))
	_add_hitbox(pelvis_root, BodyZone.ZoneId.GUARD_LEFT, 100, Vector2.ZERO, Vector2(72.0, 62.0))

func get_abdomen_bottom_screen_y() -> float:
	if torso == null:
		return 0.0
	var y_l := torso.to_global(torso.deform_uv_to_local(0.36, 0.855)).y
	var y_c := torso.to_global(torso.deform_uv_to_local(0.50, 0.855)).y
	var y_r := torso.to_global(torso.deform_uv_to_local(0.64, 0.855)).y
	return maxf(y_l, maxf(y_c, y_r))

