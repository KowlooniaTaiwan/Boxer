class_name ShadowRagdollBridge
extends RefCounted

## Invisible 3D Active-Ragdoll physics driver ("Shadow Ragdoll") that runs behind
## the 2.5D Live2D BishoujoRig (Option A: 60% physical reaction + 40% arcade pose).
## Solves real 3D spinal folding, head rotational whip, poise durability, fighter
## willpower, and anisotropic anti-droop cervical righting reflex, then exports
## safe, clamped 2.5D offsets so limbs NEVER detach.

const JOINT_ORDER: Array[String] = [
	"pelvis", "lumbar_lower", "lumbar_upper", "ribcage", "neck", "head"
]

var joints: Dictionary = {}
var willpower: float = 100.0
var gaze_lock: float = 1.0
var poise: float = 100.0
var posture_stiffness: float = 1.0
var pelvis_drop_m: float = 0.0
var pelvis_drop_vel: float = 0.0
var head_whip_omega: float = 0.0
var lucidity_ref: float = 100.0
var is_ko: bool = false

func _init() -> void:
	reset()

func reset() -> void:
	joints = {
		"pelvis":       _mk_joint(Vector3.ZERO,               240.0, 24.0, Vector3(-0.32, -0.35, -0.28), Vector3(0.38, 0.35, 0.28)),
		"lumbar_lower": _mk_joint(Vector3(0.05, 0.0, 0.0),    150.0, 18.0, Vector3(-0.24, -0.32, -0.34), Vector3(0.55, 0.32, 0.34)),
		"lumbar_upper": _mk_joint(Vector3(0.04, 0.0, 0.0),    145.0, 17.5, Vector3(-0.22, -0.35, -0.34), Vector3(0.52, 0.35, 0.34)),
		"ribcage":      _mk_joint(Vector3(0.02, -0.10, 0.0),  190.0, 21.0, Vector3(-0.20, -0.38, -0.30), Vector3(0.38, 0.38, 0.30)),
		"neck":         _mk_joint(Vector3(-0.04, 0.05, 0.0),  115.0, 13.5, Vector3(-0.48, -0.58, -0.40), Vector3(0.52, 0.58, 0.40)),
		"head":         _mk_joint(Vector3(-0.05, 0.05, 0.0),   92.0, 10.5, Vector3(-0.46, -0.68, -0.38), Vector3(0.48, 0.68, 0.38)),
	}
	willpower = 100.0
	gaze_lock = 1.0
	poise = 100.0
	posture_stiffness = 1.0
	pelvis_drop_m = 0.0
	pelvis_drop_vel = 0.0
	head_whip_omega = 0.0
	lucidity_ref = 100.0
	is_ko = false

func _mk_joint(rest: Vector3, k: float, d: float, lim_min: Vector3, lim_max: Vector3) -> Dictionary:
	return {
		"rest": rest,
		"rot": rest,
		"vel": Vector3.ZERO,
		"k": k,
		"d": d,
		"min": lim_min,
		"max": lim_max,
	}

func apply_zone_impulse(zone_id: int, is_heavy: bool, punch_dir: Vector2 = Vector2.ZERO, is_counter: bool = false) -> void:
	var p := (1.35 if is_heavy else 0.78) * (1.25 if is_counter else 1.0)
	var dx := clampf(punch_dir.x, -1.0, 1.0)
	var dy := clampf(punch_dir.y, -1.0, 1.0)

	match zone_id:
		BodyZone.ZoneId.UPPER_ABDOMEN:
			# Solar plexus: strong forward lumbar jackknife + ribcage tuck
			joints["lumbar_lower"]["vel"] += Vector3(4.8 * p, 0.0, dx * 0.8 * p)
			joints["lumbar_upper"]["vel"] += Vector3(5.6 * p, 0.0, dx * 0.9 * p)
			joints["ribcage"]["vel"]      += Vector3(3.4 * p, 0.0, dx * 0.6 * p)
			poise = maxf(0.0, poise - 16.0 * p)
			willpower = maxf(0.0, willpower - 8.5 * p)
		BodyZone.ZoneId.STOMACH:
			# Left-upper stomach: forward fold + slight twist to left
			joints["lumbar_lower"]["vel"] += Vector3(3.8 * p, -1.4 * p, 1.6 * p)
			joints["lumbar_upper"]["vel"] += Vector3(4.2 * p, -1.6 * p, 1.8 * p)
			poise = maxf(0.0, poise - 14.0 * p)
			willpower = maxf(0.0, willpower - 8.0 * p)
		BodyZone.ZoneId.LOWER_ABDOMEN:
			# Lower gut: posterior pelvic tilt + knee buckle impulse
			joints["pelvis"]["vel"]       += Vector3(-2.6 * p, 0.0, dx * 0.7 * p)
			joints["lumbar_lower"]["vel"] += Vector3(4.4 * p, 0.0, 0.0)
			pelvis_drop_vel += 0.42 * p
			poise = maxf(0.0, poise - 18.0 * p)
			willpower = maxf(0.0, willpower - 7.5 * p)
		BodyZone.ZoneId.LIVER_FLANK:
			# Right flank liver: lateral fold toward struck right side (negative roll) + twist
			joints["lumbar_lower"]["vel"] += Vector3(3.0 * p, 2.2 * p, -4.4 * p)
			joints["lumbar_upper"]["vel"] += Vector3(3.4 * p, 2.6 * p, -4.8 * p)
			joints["ribcage"]["vel"]      += Vector3(2.2 * p, 1.8 * p, -3.2 * p)
			poise = maxf(0.0, poise - 19.0 * p)
			willpower = maxf(0.0, willpower - 9.5 * p)
		BodyZone.ZoneId.SPLEEN_FLANK:
			joints["lumbar_lower"]["vel"] += Vector3(2.8 * p, -2.1 * p, 4.0 * p)
			joints["lumbar_upper"]["vel"] += Vector3(3.1 * p, -2.4 * p, 4.4 * p)
			poise = maxf(0.0, poise - 15.0 * p)
			willpower = maxf(0.0, willpower - 7.5 * p)
		BodyZone.ZoneId.CHIN:
			# Chin hook / uppercut: sharp 3D skull yaw + pitch whip!
			var yaw_s := 1.0 if dx >= 0.0 else -1.0
			joints["head"]["vel"] += Vector3(-5.8 * p + dy * 2.2 * p, yaw_s * 14.5 * p, yaw_s * 3.4 * p)
			joints["neck"]["vel"] += Vector3(-3.0 * p, yaw_s * 6.8 * p, yaw_s * 2.0 * p)
			poise = maxf(0.0, poise - 21.0 * p)
			willpower = maxf(0.0, willpower - 11.5 * p)
		BodyZone.ZoneId.FACE_CENTER:
			joints["head"]["vel"] += Vector3(-7.2 * p, dx * 4.5 * p, dx * 2.2 * p)
			joints["neck"]["vel"] += Vector3(-3.6 * p, dx * 2.0 * p, 0.0)
			poise = maxf(0.0, poise - 14.0 * p)
			willpower = maxf(0.0, willpower - 8.0 * p)
		BodyZone.ZoneId.TEMPLE_LEFT, BodyZone.ZoneId.TEMPLE_RIGHT:
			var side := -1.0 if zone_id == BodyZone.ZoneId.TEMPLE_LEFT else 1.0
			joints["head"]["vel"] += Vector3(1.2 * p, side * 12.8 * p, side * 4.6 * p)
			joints["neck"]["vel"] += Vector3(0.8 * p, side * 5.8 * p, side * 2.8 * p)
			joints["ribcage"]["vel"] += Vector3(0.0, side * 2.4 * p, side * 1.8 * p)
			poise = maxf(0.0, poise - 20.0 * p)
			willpower = maxf(0.0, willpower - 11.0 * p)
		_:
			# Guard/shoulder glance
			joints["ribcage"]["vel"] += Vector3(0.6 * p, dx * 1.4 * p, dx * 1.1 * p)

func trigger_visceral_shock(intensity: float) -> void:
	# Called on delayed liver eruption / stomach cramp: drains poise & willpower sharply
	var inten := clampf(intensity, 0.3, 2.0)
	joints["lumbar_lower"]["vel"] += Vector3(4.5 * inten, 1.5 * inten, -3.5 * inten)
	joints["lumbar_upper"]["vel"] += Vector3(5.2 * inten, 1.8 * inten, -4.0 * inten)
	poise = maxf(0.0, poise - 32.0 * inten)
	willpower = maxf(0.0, willpower - 24.0 * inten)
	pelvis_drop_vel += 0.65 * inten

func step(delta: float, lucidity: float = 100.0, ko_state: bool = false) -> void:
	var dt := minf(delta, 0.05)
	lucidity_ref = clampf(lucidity, 0.0, 100.0)
	is_ko = ko_state

	if is_ko:
		willpower = maxf(0.0, willpower - dt * 65.0)
		poise = maxf(0.0, poise - dt * 80.0)
	else:
		willpower = minf(100.0, willpower + dt * 9.5)
		poise = minf(100.0, poise + dt * 13.0)

	gaze_lock = 0.0 if is_ko else clampf((willpower / 100.0) * (0.45 + 0.55 * (lucidity_ref / 100.0)), 0.0, 1.0)
	var target_stiff := 0.14 if is_ko else (0.36 + 0.64 * clampf(poise / 100.0, 0.0, 1.0))
	posture_stiffness = lerpf(posture_stiffness, target_stiff, clampf(dt * 8.0, 0.0, 1.0))

	# Sub-step 4x for rock-solid PD stability
	var sub_dt := dt * 0.25
	for _s in range(4):
		var torso_pitch := float(joints["pelvis"]["rot"].x) + float(joints["lumbar_lower"]["rot"].x) + float(joints["lumbar_upper"]["rot"].x) + float(joints["ribcage"]["rot"].x)
		var torso_yaw   := float(joints["pelvis"]["rot"].y) + float(joints["lumbar_lower"]["rot"].y) + float(joints["lumbar_upper"]["rot"].y) + float(joints["ribcage"]["rot"].y)
		var torso_roll  := float(joints["pelvis"]["rot"].z) + float(joints["lumbar_lower"]["rot"].z) + float(joints["lumbar_upper"]["rot"].z) + float(joints["ribcage"]["rot"].z)

		for jn in JOINT_ORDER:
			var j: Dictionary = joints[jn]
			var target: Vector3 = j["rest"]
			var gain_x := posture_stiffness
			var gain_y := posture_stiffness
			var gain_z := posture_stiffness

			if jn == "neck":
				# Active Cervical Righting Reflex: counter-pitch & counter-yaw to keep face/eyes on opponent!
				target += Vector3(
					-torso_pitch * 0.50 * gaze_lock + (0.28 * (1.0 - gaze_lock)),
					-torso_yaw * 0.45 * gaze_lock,
					-torso_roll * 0.42 * gaze_lock
				)
				gain_x = maxf(0.22, posture_stiffness) * (1.0 + 0.90 * gaze_lock)
				gain_y = maxf(0.22, posture_stiffness) * (1.0 + 0.22 * gaze_lock)
				gain_z = maxf(0.22, posture_stiffness) * (1.0 + 0.85 * gaze_lock)
			elif jn == "head":
				target += Vector3(
					-torso_pitch * 0.46 * gaze_lock + (0.34 * (1.0 - gaze_lock)),
					-torso_yaw * 0.50 * gaze_lock,
					-torso_roll * 0.45 * gaze_lock
				)
				gain_x = maxf(0.20, posture_stiffness) * (1.0 + 0.90 * gaze_lock)
				gain_y = maxf(0.20, posture_stiffness) * (1.0 + 0.22 * gaze_lock)
				gain_z = maxf(0.20, posture_stiffness) * (1.0 + 0.85 * gaze_lock)

			var rot: Vector3 = j["rot"]
			var vel: Vector3 = j["vel"]
			var k: float = float(j["k"])
			var d: float = float(j["d"])
			var acc := Vector3(
				(target.x - rot.x) * k * gain_x - vel.x * d * sqrt(maxf(0.2, gain_x)),
				(target.y - rot.y) * k * gain_y - vel.y * d * sqrt(maxf(0.2, gain_y)),
				(target.z - rot.z) * k * gain_z - vel.z * d * sqrt(maxf(0.2, gain_z))
			)
			# Passive droop gravity ONLY when willpower/gaze_lock fails!
			if (jn == "neck" or jn == "head") and gaze_lock < 0.25:
				acc.x += 5.5 * (1.0 - gaze_lock / 0.25)

			vel += acc * sub_dt
			rot += vel * sub_dt
			var mn: Vector3 = j["min"]
			var mx: Vector3 = j["max"]
			if rot.x < mn.x: rot.x = mn.x; vel.x = maxf(0.0, vel.x * -0.2)
			elif rot.x > mx.x: rot.x = mx.x; vel.x = minf(0.0, vel.x * -0.2)
			if rot.y < mn.y: rot.y = mn.y; vel.y = maxf(0.0, vel.y * -0.2)
			elif rot.y > mx.y: rot.y = mx.y; vel.y = minf(0.0, vel.y * -0.2)
			if rot.z < mn.z: rot.z = mn.z; vel.z = maxf(0.0, vel.z * -0.2)
			elif rot.z > mx.z: rot.z = mx.z; vel.z = minf(0.0, vel.z * -0.2)
			j["rot"] = rot
			j["vel"] = vel

		# Pelvis vertical support spring (only drops deeply when poise/stiffness collapses)
		var target_drop := 0.24 if is_ko else (maxf(0.0, (0.45 - posture_stiffness) * 0.42))
		var drop_acc := (target_drop - pelvis_drop_m) * (35.0 + 90.0 * posture_stiffness) - pelvis_drop_vel * 14.0
		pelvis_drop_vel += drop_acc * sub_dt
		pelvis_drop_m = clampf(pelvis_drop_m + pelvis_drop_vel * sub_dt, -0.04, 0.35)

	head_whip_omega = (joints["head"]["vel"] as Vector3).length()

func get_25d_offsets() -> Dictionary:
	var ll_r: Vector3 = joints["lumbar_lower"]["rot"]
	var ll_0: Vector3 = joints["lumbar_lower"]["rest"]
	var lu_r: Vector3 = joints["lumbar_upper"]["rot"]
	var lu_0: Vector3 = joints["lumbar_upper"]["rest"]
	var rb_r: Vector3 = joints["ribcage"]["rot"]
	var rb_0: Vector3 = joints["ribcage"]["rest"]
	var nk_r: Vector3 = joints["neck"]["rot"]
	var nk_0: Vector3 = joints["neck"]["rest"]
	var hd_r: Vector3 = joints["head"]["rot"]
	var hd_0: Vector3 = joints["head"]["rest"]

	var torso_pitch: float = (ll_r.x - ll_0.x) + (lu_r.x - lu_0.x) + (rb_r.x - rb_0.x)
	var torso_roll: float  = (ll_r.z - ll_0.z) + (lu_r.z - lu_0.z) + (rb_r.z - rb_0.z)
	var head_pitch: float  = (nk_r.x - nk_0.x) + (hd_r.x - hd_0.x)
	var head_yaw: float    = (nk_r.y - nk_0.y) + (hd_r.y - hd_0.y)
	var head_roll: float   = (nk_r.z - nk_0.z) + (hd_r.z - hd_0.z)

	return {
		"torso_pitch": torso_pitch,
		"torso_roll": clampf(torso_roll, -0.22, 0.22),
		"head_pitch": head_pitch,
		"head_yaw": head_yaw,
		"head_rot_add": clampf(head_roll * 0.55 + head_yaw * 0.45, -0.26, 0.26),
		"head_dip_px": clampf(head_pitch * 36.0, -24.0, 38.0),
		"rib_drop_px": clampf(torso_pitch * 44.0, -8.0, 34.0),
		"body_drop_px": clampf(pelvis_drop_m * 320.0, -10.0, 88.0),
		"gaze_lock": gaze_lock,
		"willpower": willpower,
		"poise": poise,
		"head_whip_omega": head_whip_omega,
	}
