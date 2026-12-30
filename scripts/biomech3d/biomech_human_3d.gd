class_name BiomechHuman3D
extends Node3D

## True 3D Biomechanical Active-Ragdoll Human Model (Zero Canned Hit-Poses!).
## Architecture:
##   Layer 1: 14-segment 3D Articulated Multi-Body Skeleton with gravity, joint limits,
##            angular inertia, and PD-Controller Muscle Actuators maintaining an orthodox guard.
##   Layer 2: 3D Volumetric Soft-Tissue Abdomen Sleeve (18 radial x 9 vertical = 162 3D nodes)
##            pinned to the real 3D rigid costal arch (ribcage) and 3D pelvis iliac crest.
##   Layer 3: 3D Internal Organ Pressure Chambers (Solar Plexus/Diaphragm, Liver, Stomach, Lower Gut)
##            and Autonomic Reflexes that directly modulate real PD muscle stiffness & flexor torques!
##   View Modes: "bishoujo" (Cel-Shaded 3D), "xray" (Translucent Skin + 3D Bones/Organs), "dummy" (Crash-Test).

signal impact_recorded(report: Dictionary)
signal delayed_reflex_triggered(organ: String, intensity: float)

# --- 3D Segment Rigid-Body Joint Node (Euler XYZ local rotation relative to parent, PD Muscle + Limits) ---
class BodyJoint3D:
	var name: String
	var parent: String
	var rest_offset: Vector3     # Local offset from parent joint in meters
	var rest_rot: Vector3        # Target orthodox boxing stance rotation (rad)
	var rot: Vector3 = Vector3.ZERO
	var ang_vel: Vector3 = Vector3.ZERO
	var min_rot: Vector3         # Anatomical joint ROM limits (rad)
	var max_rot: Vector3
	var inertia: Vector3         # Rotational inertia (kg*m^2)
	var kp: float                # PD muscle stiffness (N*m/rad)
	var kd: float                # PD muscle damping (N*m*s/rad)
	var mass: float
	var radius: float            # Collision capsule radius (m)
	var length: float            # Visual/collision segment length (m)
	var world_pos: Vector3 = Vector3.ZERO
	var world_basis: Basis = Basis.IDENTITY
	var reflex_torque: Vector3 = Vector3.ZERO
	var last_stress: float = 0.0

	func _init(p_name: String, p_parent: String, p_off: Vector3, p_rest: Vector3, p_min: Vector3, p_max: Vector3, p_mass: float, p_r: float, p_len: float, p_kp: float, p_kd: float) -> void:
		name = p_name
		parent = p_parent
		rest_offset = p_off
		rest_rot = p_rest
		rot = p_rest
		min_rot = p_min
		max_rot = p_max
		mass = p_mass
		radius = p_r
		length = p_len
		kp = p_kp
		kd = p_kd
		var i_val := maxf(0.015, mass * (p_r * p_r * 0.5 + p_len * p_len * 0.12))
		inertia = Vector3(i_val, i_val * 0.72, i_val)

# --- 3D Volumetric Soft Abdomen Grid (360-deg hourglass sleeve between rigid 3D Ribcage & Pelvis) ---
const AB_RAD := 18
const AB_VER := 9
const AB_N := AB_RAD * AB_VER

var joints: Dictionary = {} # String -> BodyJoint3D
var joint_order: Array[String] = [
	"pelvis", "lumbar_lower", "lumbar_upper", "ribcage", "neck", "head",
	"clavicle_r", "arm_r_upper", "arm_r_forearm",
	"clavicle_l", "arm_l_upper", "arm_l_forearm",
	"thigh_r", "thigh_l"
]

# Root translational dynamics (pelvis center-of-mass balance spring against grounded feet)
var root_pos: Vector3 = Vector3(0.0, 0.94, 0.0)
var root_vel: Vector3 = Vector3.ZERO
var root_rest: Vector3 = Vector3(0.0, 0.94, 0.0)

# 3D Soft-Abdomen node displacements (radial inward/outward & vertical/tangential in local torso space)
var ab_disp: PackedVector3Array = PackedVector3Array()
var ab_vel: PackedVector3Array = PackedVector3Array()
var ab_pinned: PackedByteArray = PackedByteArray()
var ab_comp: PackedByteArray = PackedByteArray() # 0=bone, 1=solar, 2=stomach, 3=liver, 4=abs, 5=flank, 6=lower
var ab_rest_local: PackedVector3Array = PackedVector3Array()
var ab_normal_local: PackedVector3Array = PackedVector3Array()

# Dual 3D Twintail Hair Dynamics (driven by real 3D head acceleration)
var hair_r_rot: Vector2 = Vector2.ZERO
var hair_r_vel: Vector2 = Vector2.ZERO
var hair_l_rot: Vector2 = Vector2.ZERO
var hair_l_vel: Vector2 = Vector2.ZERO
var _prev_head_pos: Vector3 = Vector3.ZERO
var _prev_head_vel: Vector3 = Vector3.ZERO
var _has_prev_head: bool = false

# Real-time Biomechanical & Physiological State (drives PD muscle stiffness & reflex torques directly!)
var toughness_mode: String = "athlete" # "athlete" (default durable boxer), "iron" (never collapses), "fragile" (easy knockdown)
var willpower: float = 100.0           # 0..100 fighting spirit (drives cervical anti-droop & opponent gaze-lock!)
var gaze_lock: float = 1.0             # 0..1 active cervical + ocular righting reflex strength
var poise: float = 100.0               # 0..100 cumulative stance durability (only buckles when poise breaks!)
var core_tension: float = 0.82         # 0.0 = relaxed/compromised belly, 1.0 = braced athlete core
var posture_stiffness: float = 1.0     # Scales overall Active Ragdoll PD muscle gain
var lucidity: float = 100.0            # 0..100
var breath: float = 100.0              # 0..100
var visceral_pain: float = 0.0         # 0..1
var diaphragm_spasm: float = 0.0       # >0 = active abdominal flexor torque pulling ribcage forward/down!
var liver_shock_timer: float = 0.0     # 0.38s delayed vagal collapse
var liver_shock_pending: bool = false
var liver_shock_intensity: float = 0.0
var liver_collapse_timer: float = 0.0
var stomach_cramp_pending: bool = false
var stomach_cramp_timer: float = 0.0
var stomach_cramp_intensity: float = 0.0
var nausea_timer: float = 0.0
var stun_timer: float = 0.0
var breath_phase: float = 0.0

# 3D Organ Pressure Telemetry (0..1 live compression reading)
var organ_pressure: Dictionary = {
	"solar_plexus": 0.0,
	"liver": 0.0,
	"stomach": 0.0,
	"lower_gut": 0.0,
	"brain_g": 0.0,
}

# Visual view mode ("bishoujo" | "xray" | "dummy") + Native GLB/VRM Model Driver
@export var vrm_model_path: String = "res://assets/models/sakura_boxer_vrm.glb"
var view_mode: String = "bishoujo"
var _visual_nodes: Dictionary = {}
var _xray_nodes: Array[Node3D] = []
var _skin_meshes: Array[MeshInstance3D] = []
var _tex3d: Dictionary = {}
var _head_mat: StandardMaterial3D = null
var _ab_mesh_inst: MeshInstance3D = null
var _ab_array_mesh: ArrayMesh = null
var _vrm_root: Node3D = null
var _vrm_skeleton: Skeleton3D = null
var _vrm_face_mesh: MeshInstance3D = null
var _vrm_bone_ids: Dictionary = {}
var _vrm_meshes: Array[MeshInstance3D] = []

func _init() -> void:
	_build_skeleton_data()
	_build_soft_abdomen_data()
	_forward_kinematics()

func _ready() -> void:
	_build_visual_rig()
	set_view_mode(view_mode)

func _build_skeleton_data() -> void:
	joints.clear()
	# Signature 3/4 Boxing Guard Stance (right high cheek guard + left mid-guard, keeping midriff open!)
	joints["pelvis"] = BodyJoint3D.new("pelvis", "", Vector3.ZERO, Vector3(0.03, 0.28, 0.0),
		Vector3(-0.45, -0.85, -0.35), Vector3(0.55, 0.85, 0.35), 11.5, 0.145, 0.16, 260.0, 26.0)
	joints["lumbar_lower"] = BodyJoint3D.new("lumbar_lower", "pelvis", Vector3(0.0, 0.11, 0.0), Vector3(0.04, 0.02, 0.0),
		Vector3(-0.35, -0.32, -0.36), Vector3(0.72, 0.32, 0.36), 4.5, 0.115, 0.11, 145.0, 14.5)
	joints["lumbar_upper"] = BodyJoint3D.new("lumbar_upper", "lumbar_lower", Vector3(0.0, 0.10, 0.0), Vector3(0.05, 0.02, 0.0),
		Vector3(-0.30, -0.34, -0.36), Vector3(0.75, 0.34, 0.36), 4.2, 0.118, 0.10, 140.0, 14.0)
	joints["ribcage"] = BodyJoint3D.new("ribcage", "lumbar_upper", Vector3(0.0, 0.10, 0.0), Vector3(0.06, 0.04, 0.0),
		Vector3(-0.22, -0.30, -0.25), Vector3(0.45, 0.30, 0.25), 13.5, 0.148, 0.24, 210.0, 22.0)
	joints["neck"] = BodyJoint3D.new("neck", "ribcage", Vector3(0.0, 0.25, 0.0), Vector3(-0.08, -0.22, 0.0),
		Vector3(-0.55, -0.85, -0.50), Vector3(0.65, 0.85, 0.50), 1.4, 0.052, 0.09, 18.0, 0.72)
	joints["head"] = BodyJoint3D.new("head", "neck", Vector3(0.0, 0.09, 0.0), Vector3(0.04, -0.14, 0.02),
		Vector3(-0.52, -0.75, -0.45), Vector3(0.58, 0.75, 0.45), 3.6, 0.105, 0.20, 22.0, 0.85)

	# Right Arm (-X, viewer-left): HIGH CHEEK GUARD (raised glove by right cheekbone/jaw!)
	joints["clavicle_r"] = BodyJoint3D.new("clavicle_r", "ribcage", Vector3(-0.145, 0.21, 0.01), Vector3(0.0, 0.0, 0.0),
		Vector3(-0.25, -0.25, -0.25), Vector3(0.25, 0.25, 0.25), 1.2, 0.045, 0.08, 90.0, 9.0)
	joints["arm_r_upper"] = BodyJoint3D.new("arm_r_upper", "clavicle_r", Vector3(-0.03, -0.02, 0.0), Vector3(-0.95, -0.24, -0.44),
		Vector3(-1.6, -1.0, -1.2), Vector3(1.2, 1.0, 0.8), 2.1, 0.048, 0.26, 52.0, 5.8)
	joints["arm_r_forearm"] = BodyJoint3D.new("arm_r_forearm", "arm_r_upper", Vector3(0.0, -0.26, 0.0), Vector3(-2.18, 0.08, 0.14),
		Vector3(-2.5, -0.8, -0.8), Vector3(-0.1, 0.8, 0.8), 1.8, 0.062, 0.24, 48.0, 5.2)

	# Left Arm (+X, viewer-right): MID-GUARD across left flank (keeps belly open!)
	joints["clavicle_l"] = BodyJoint3D.new("clavicle_l", "ribcage", Vector3(0.145, 0.21, 0.01), Vector3(0.0, 0.0, 0.0),
		Vector3(-0.25, -0.25, -0.25), Vector3(0.25, 0.25, 0.25), 1.2, 0.045, 0.08, 90.0, 9.0)
	joints["arm_l_upper"] = BodyJoint3D.new("arm_l_upper", "clavicle_l", Vector3(0.03, -0.02, 0.0), Vector3(-0.45, 0.12, 0.68),
		Vector3(-1.5, -1.0, -0.8), Vector3(1.2, 1.0, 1.4), 2.1, 0.048, 0.26, 52.0, 5.8)
	joints["arm_l_forearm"] = BodyJoint3D.new("arm_l_forearm", "arm_l_upper", Vector3(0.0, -0.26, 0.0), Vector3(-2.20, -0.35, -0.30),
		Vector3(-2.5, -0.9, -0.9), Vector3(-0.1, 0.8, 0.8), 1.8, 0.062, 0.24, 48.0, 5.2)

	# Upper Thighs (for visual knee-buckle & hip weight shift)
	joints["thigh_r"] = BodyJoint3D.new("thigh_r", "pelvis", Vector3(-0.095, -0.06, -0.02), Vector3(-0.16, 0.0, -0.06),
		Vector3(-0.85, -0.3, -0.35), Vector3(0.45, 0.3, 0.25), 6.5, 0.078, 0.38, 120.0, 14.0)
	joints["thigh_l"] = BodyJoint3D.new("thigh_l", "pelvis", Vector3(0.095, -0.06, 0.04), Vector3(0.18, 0.0, 0.06),
		Vector3(-0.85, -0.3, -0.25), Vector3(0.45, 0.3, 0.35), 6.5, 0.078, 0.38, 120.0, 14.0)

static func costal_arch_h(theta: float) -> float:
	# Anatomical inverted-V bony costal arch height frac (0=pelvis iliac crest, 1=xiphoid solar plexus apex)
	# theta=0 is front centerline (+Z). High at center (0.94), curves down to lateral ribs (~0.52) and back (~0.48).
	var a := absf(wrapf(theta, -PI, PI))
	if a > PI * 0.55:
		return 0.48
	var t := clampf(a / (PI * 0.52), 0.0, 1.0)
	return lerpf(0.95, 0.50, pow(t, 1.35))

func _build_soft_abdomen_data() -> void:
	ab_disp.resize(AB_N)
	ab_vel.resize(AB_N)
	ab_pinned.resize(AB_N)
	ab_comp.resize(AB_N)
	ab_rest_local.resize(AB_N)
	ab_normal_local.resize(AB_N)

	for iy in range(AB_VER):
		var h := float(iy) / float(AB_VER - 1) # 0 = pelvis top, 1 = xiphoid / bra-band level
		# Hourglass anatomical cross-section (narrowest at waist h=0.58)
		var tw := (h - 0.58) / 0.58
		var rx := 0.118 + 0.024 * tw * tw + maxf(0.0, 0.45 - h) * 0.045 # width (X)
		var rz := 0.092 + 0.015 * tw * tw + maxf(0.0, 0.35 - h) * 0.020 # front-back depth (Z)
		var y_local := lerpf(0.02, 0.31, h)
		for ix in range(AB_RAD):
			var theta := (float(ix) / float(AB_RAD)) * TAU # 0 = +Z front belly, +PI/2 = +X left flank, -PI/2 = -X right flank (liver)
			var idx := iy * AB_RAD + ix
			var s := sin(theta)
			var c := cos(theta)
			# Subtle anatomical abdominal contour (slight front rectus fullness & dorsal spine groove)
			var contour := 1.0 + 0.04 * maxf(0.0, c) - 0.06 * pow(maxf(0.0, -c), 2.0)
			ab_rest_local[idx] = Vector3(rx * s * contour, y_local, rz * c * contour)
			ab_normal_local[idx] = Vector3(s / rx, 0.0, c / rz).normalized()
			ab_disp[idx] = Vector3.ZERO
			ab_vel[idx] = Vector3.ZERO

			var arch_h := costal_arch_h(theta)
			var pin := (iy == 0) or (iy == AB_VER - 1) or (h >= arch_h)
			ab_pinned[idx] = 1 if pin else 0
			var wtheta := wrapf(theta, -PI, PI)
			if pin:
				ab_comp[idx] = 0
			elif absf(wtheta) > 1.08:
				ab_comp[idx] = 5 # Flank / oblique
			elif h < 0.32:
				ab_comp[idx] = 6 # Lower gut
			elif absf(wtheta) <= 0.42:
				ab_comp[idx] = 1 if h >= 0.64 else 4 # Solar plexus vs Rectus abdominis
			elif wtheta > 0.42:
				ab_comp[idx] = 2 # Stomach (anatomical left = +X)
			else:
				ab_comp[idx] = 3 # Liver (anatomical right = -X)

func reset_body() -> void:
	root_pos = root_rest
	root_vel = Vector3.ZERO
	for k in joint_order:
		var j: BodyJoint3D = joints[k]
		j.rot = j.rest_rot
		j.ang_vel = Vector3.ZERO
		j.reflex_torque = Vector3.ZERO
		j.last_stress = 0.0
	for i in range(AB_N):
		ab_disp[i] = Vector3.ZERO
		ab_vel[i] = Vector3.ZERO
	willpower = 100.0
	gaze_lock = 1.0
	poise = 100.0
	core_tension = 0.82
	posture_stiffness = 1.0
	lucidity = 100.0
	breath = 100.0
	visceral_pain = 0.0
	diaphragm_spasm = 0.0
	liver_shock_pending = false; liver_shock_timer = 0.0; liver_shock_intensity = 0.0; liver_collapse_timer = 0.0
	stomach_cramp_pending = false; stomach_cramp_timer = 0.0; stomach_cramp_intensity = 0.0; nausea_timer = 0.0
	stun_timer = 0.0
	hair_r_rot = Vector2.ZERO; hair_r_vel = Vector2.ZERO
	hair_l_rot = Vector2.ZERO; hair_l_vel = Vector2.ZERO
	_has_prev_head = false
	for k in organ_pressure.keys():
		organ_pressure[k] = 0.0
	_forward_kinematics()

func _forward_kinematics() -> void:
	for k in joint_order:
		var j: BodyJoint3D = joints[k]
		var local_b := Basis.from_euler(j.rot)
		if j.parent.is_empty():
			j.world_pos = root_pos
			j.world_basis = local_b
		else:
			var pj: BodyJoint3D = joints[j.parent]
			j.world_pos = pj.world_pos + pj.world_basis * j.rest_offset
			j.world_basis = pj.world_basis * local_b

func get_joint_world_pos(jname: String) -> Vector3:
	if joints.has(jname):
		return (joints[jname] as BodyJoint3D).world_pos
	return root_pos

func get_abdomen_node_world_pos(idx: int) -> Vector3:
	var h := float(int(idx / AB_RAD)) / float(AB_VER - 1)
	var pel: BodyJoint3D = joints["pelvis"]
	var rib: BodyJoint3D = joints["ribcage"]
	# Blend rigid frame smoothly between pelvis (h=0) and ribcage (h=1)
	var p_pel := pel.world_pos + pel.world_basis * (ab_rest_local[idx] + ab_disp[idx])
	var rel_rib := ab_rest_local[idx] - Vector3(0.0, 0.31, 0.0)
	var p_rib := rib.world_pos + rib.world_basis * (rel_rib + ab_disp[idx])
	return p_pel.lerp(p_rib, smoothstep(0.0, 1.0, h))

func apply_3d_punch(hit_world: Vector3, punch_vel_3d: Vector3, glove_mass_kg: float = 0.34, glove_radius_m: float = 0.075) -> Dictionary:
	# Pure physics 3D collision! Zero canned hit poses:
	# 1) Find closest rigid joint(s) + check 3D volumetric soft abdomen collision
	# 2) Transfer real 3D linear & angular impulse J = m_eff * v across the active ragdoll
	# 3) Compress 3D soft-body vertices along surface normal & measure internal organ pressure!
	_forward_kinematics()
	var speed := punch_vel_3d.length()
	if speed < 0.1:
		return {}
	var p_dir := punch_vel_3d / speed
	var eff_mass := glove_mass_kg * 5.2 # Glove + forearm effective striking mass (~1.7-2.4 kg)
	var impulse_vec := punch_vel_3d * eff_mass # N*s

	# 1. Check 3D Soft-Abdomen Penetration
	var max_ab_sink := 0.0
	var solar_hit := 0.0; var liver_hit := 0.0; var stomach_hit := 0.0; var lower_hit := 0.0
	var hit_abdomen := false
	var r_inf := glove_radius_m * 1.95
	for i in range(AB_N):
		if ab_pinned[i] == 1:
			continue
		var wp := get_abdomen_node_world_pos(i)
		var d := wp.distance_to(hit_world)
		if d < r_inf:
			hit_abdomen = true
			var w := pow(cos((d / r_inf) * PI * 0.5), 1.35)
			var pel: BodyJoint3D = joints["pelvis"]
			var wn := (pel.world_basis * ab_normal_local[i]).normalized()
			var align := clampf(-p_dir.dot(wn), 0.25, 1.15)
			var cid := ab_comp[i]
			var z_mod := (1.0 - core_tension * 0.52) if cid == 4 else (0.78 if cid == 3 else 1.08)
			var sink_vel := -ab_normal_local[i] * (speed * 0.135 * w * align * z_mod)
			ab_vel[i] += sink_vel
			var est_depth := sink_vel.length() * 0.065
			max_ab_sink = maxf(max_ab_sink, est_depth)
			if cid == 1: solar_hit = maxf(solar_hit, w * align)
			elif cid == 3: liver_hit = maxf(liver_hit, w * align)
			elif cid == 2: stomach_hit = maxf(stomach_hit, w * align)
			elif cid == 6: lower_hit = maxf(lower_hit, w * align)

	# 2. Find primary impacted rigid joint & distribute real 3D torque r x J down the kinetic chain!
	var best_j: BodyJoint3D = joints["ribcage"]
	var best_dist := 999.0
	for k in joint_order:
		var j: BodyJoint3D = joints[k]
		var center := j.world_pos + j.world_basis * Vector3(0.0, j.length * 0.45, 0.0)
		var d := center.distance_to(hit_world) - j.radius
		if d < best_dist:
			best_dist = d
			best_j = j

	# Apply real 3D root translational momentum (smaller when absorbed by soft abdomen)
	var body_transfer := 0.55 if hit_abdomen else 0.85
	root_vel += (impulse_vec / 52.0) * body_transfer

	# Walk from hit joint down to pelvis applying real r x J angular impulses!
	var cur: BodyJoint3D = best_j
	var chain_decay := 1.0
	while cur != null:
		var r_world := hit_world - cur.world_pos
		var torque_world := r_world.cross(impulse_vec) * chain_decay
		# Convert torque into joint's local basis and divide by moment of inertia!
		var t_local := cur.world_basis.inverse() * torque_world
		# For head/chin hits, amplify rotational whip slightly for authentic boxing knockout dynamics
		var whip := 1.45 if cur.name in ["head", "neck"] else (0.72 if hit_abdomen and cur.name == "ribcage" else 1.0)
		cur.ang_vel.x += (t_local.x / cur.inertia.x) * whip
		cur.ang_vel.y += (t_local.y / cur.inertia.y) * whip
		cur.ang_vel.z += (t_local.z / cur.inertia.z) * whip
		cur.last_stress = minf(1.0, cur.last_stress + torque_world.length() * 0.14)
		chain_decay *= 0.72
		cur = joints.get(cur.parent, null) as BodyJoint3D

	# 3. Trigger real 3D Physiological Reflexes scaled by toughness_mode ("athlete" / "iron" / "fragile")
	var zone_tag := best_j.name
	var pow_norm := clampf((speed * eff_mass) / 14.0, 0.35, 2.0)
	var dmg_scale := 0.0 if toughness_mode == "iron" else (2.35 if toughness_mode == "fragile" else 0.42)
	willpower = maxf(0.0, willpower - minf(12.0, impulse_vec.length() * 0.42) * dmg_scale)
	if best_j.name in ["head", "neck"]:
		var head_g := (joints["head"] as BodyJoint3D).ang_vel.length() * 2.8
		organ_pressure["brain_g"] = maxf(organ_pressure["brain_g"], clampf(head_g / 35.0, 0.0, 1.0))
		if head_g > 14.0:
			poise = maxf(0.0, poise - head_g * 0.65 * dmg_scale)
			lucidity = maxf(0.0, lucidity - head_g * 0.45 * dmg_scale)
			willpower = maxf(0.0, willpower - head_g * 0.30 * dmg_scale)
			if poise < 42.0 or toughness_mode == "fragile":
				stun_timer = maxf(stun_timer, clampf(head_g * 0.05 * dmg_scale, 0.35, 2.2))
			zone_tag = "head_whiplash"
	elif hit_abdomen:
		var best_org := ""
		var best_val := 0.26
		if solar_hit > best_val: best_val = solar_hit; best_org = "solar_plexus"
		if liver_hit > best_val: best_val = liver_hit; best_org = "liver"
		if stomach_hit > best_val: best_val = stomach_hit; best_org = "stomach"
		if lower_hit > best_val: best_val = lower_hit; best_org = "lower_gut"
		match best_org:
			"solar_plexus":
				zone_tag = "solar_plexus"
				organ_pressure["solar_plexus"] = minf(1.0, organ_pressure["solar_plexus"] + solar_hit * pow_norm * 0.85)
				breath = maxf(0.0, breath - 24.0 * solar_hit * pow_norm * maxf(0.25, dmg_scale))
				poise = maxf(0.0, poise - 26.0 * solar_hit * pow_norm * dmg_scale)
				willpower = maxf(0.0, willpower - 13.0 * solar_hit * pow_norm * dmg_scale)
				diaphragm_spasm = maxf(diaphragm_spasm, 0.95 * pow_norm)
				lucidity = maxf(0.0, lucidity - 10.0 * solar_hit * pow_norm * dmg_scale)
			"liver":
				zone_tag = "liver"
				organ_pressure["liver"] = minf(1.0, organ_pressure["liver"] + liver_hit * pow_norm * 0.90)
				poise = maxf(0.0, poise - 22.0 * liver_hit * pow_norm * dmg_scale)
				willpower = maxf(0.0, willpower - 18.0 * liver_hit * pow_norm * dmg_scale)
				liver_shock_pending = true
				liver_shock_timer = 0.38
				liver_shock_intensity = minf(2.0, liver_shock_intensity + liver_hit * pow_norm)
			"stomach":
				zone_tag = "stomach"
				organ_pressure["stomach"] = minf(1.0, organ_pressure["stomach"] + stomach_hit * pow_norm * 0.85)
				poise = maxf(0.0, poise - 20.0 * stomach_hit * pow_norm * dmg_scale)
				willpower = maxf(0.0, willpower - 10.0 * stomach_hit * pow_norm * dmg_scale)
				stomach_cramp_pending = true
				stomach_cramp_timer = 0.25
				stomach_cramp_intensity = minf(1.8, stomach_cramp_intensity + stomach_hit * pow_norm)
			"lower_gut":
				zone_tag = "lower_gut"
				organ_pressure["lower_gut"] = minf(1.0, organ_pressure["lower_gut"] + lower_hit * pow_norm * 0.85)
				poise = maxf(0.0, poise - 24.0 * lower_hit * pow_norm * dmg_scale)
				willpower = maxf(0.0, willpower - 8.0 * lower_hit * pow_norm * dmg_scale)
				if poise < 48.0 or toughness_mode == "fragile":
					stun_timer = maxf(stun_timer, 0.85 * pow_norm)
				visceral_pain = minf(1.0, visceral_pain + 0.22 * pow_norm)

	var report := {
		"zone": zone_tag,
		"hit_joint": best_j.name,
		"hit_abdomen": hit_abdomen,
		"impulse_ns": impulse_vec.length(),
		"max_ab_sink_m": max_ab_sink,
		"head_ang_vel": (joints["head"] as BodyJoint3D).ang_vel.length(),
	}
	impact_recorded.emit(report)
	return report

func step_physics(delta: float) -> void:
	var dt := minf(delta, 0.033)
	if dt <= 0.0001:
		return

	# Update physiological timers & delayed visceral reflexes
	breath_phase = fmod(breath_phase + dt * (4.2 if breath < 35.0 else 2.5), TAU)
	breath = minf(100.0, breath + dt * (0.0 if diaphragm_spasm > 0.0 else 14.0))
	visceral_pain = maxf(0.0, visceral_pain - dt * 0.42)
	if diaphragm_spasm > 0.0: diaphragm_spasm = maxf(0.0, diaphragm_spasm - dt)
	if liver_collapse_timer > 0.0: liver_collapse_timer = maxf(0.0, liver_collapse_timer - dt)
	if nausea_timer > 0.0: nausea_timer = maxf(0.0, nausea_timer - dt)
	if stun_timer > 0.0: stun_timer = maxf(0.0, stun_timer - dt)
	else:
		lucidity = minf(100.0, lucidity + dt * 10.0)
		poise = minf(100.0, poise + dt * 15.0)
		willpower = minf(100.0, willpower + dt * (80.0 if toughness_mode == "iron" else 9.5))

	for ok in organ_pressure.keys():
		organ_pressure[ok] = maxf(0.0, float(organ_pressure[ok]) - dt * 0.45)

	var dmg_scale := 0.0 if toughness_mode == "iron" else (2.35 if toughness_mode == "fragile" else 0.42)

	if liver_shock_pending:
		liver_shock_timer -= dt
		if liver_shock_timer <= 0.0:
			liver_shock_pending = false
			var inten := liver_shock_intensity
			liver_shock_intensity = 0.0
			poise = maxf(0.0, poise - 32.0 * inten * dmg_scale)
			willpower = maxf(0.0, willpower - 26.0 * inten * dmg_scale)
			liver_collapse_timer = (1.6 if poise < 42.0 or toughness_mode == "fragile" else 0.85) * minf(1.4, inten)
			visceral_pain = minf(1.0, visceral_pain + 0.65 * inten)
			lucidity = maxf(0.0, lucidity - 22.0 * inten * dmg_scale)
			if toughness_mode == "fragile":
				willpower = minf(willpower, 20.0)
			delayed_reflex_triggered.emit("liver", inten)

	if stomach_cramp_pending:
		stomach_cramp_timer -= dt
		if stomach_cramp_timer <= 0.0:
			stomach_cramp_pending = false
			var inten := stomach_cramp_intensity
			stomach_cramp_intensity = 0.0
			poise = maxf(0.0, poise - 20.0 * inten * dmg_scale)
			nausea_timer = 1.3 * minf(1.4, inten)
			visceral_pain = minf(1.0, visceral_pain + 0.45 * inten)
			delayed_reflex_triggered.emit("stomach", inten)

	# Fighting Spirit / Gaze-Lock Reflex (conscious boxer keeps eyes locked on opponent!)
	var concuss_pen := 0.30 if stun_timer > 0.45 else (0.65 if stun_timer > 0.15 else 1.0)
	var grit := 1.0 if toughness_mode == "iron" else clampf((willpower / 100.0) * (lucidity / 100.0) * concuss_pen, 0.0, 1.0)
	var tgt_gaze := clampf((grit - 0.22) / 0.52, 0.0, 1.0)
	gaze_lock = lerpf(gaze_lock, tgt_gaze, clampf(dt * 10.0, 0.0, 1.0))

	# Physiology + Poise + Willpower -> Real Active Ragdoll Muscle Stiffness
	if toughness_mode == "iron":
		posture_stiffness = 0.96
	else:
		var poise_broken := poise < 36.0
		var comp := 1.0
		if liver_collapse_timer > 0.0: comp *= (0.30 if poise_broken else 0.82)
		if stun_timer > 0.0: comp *= (0.45 if poise_broken else 0.85)
		if diaphragm_spasm > 0.0: comp *= (0.62 if poise_broken else 0.88)
		var poise_f := clampf(0.42 + 0.58 * (poise / 100.0), 0.25, 1.0)
		var will_floor := 0.20 + 0.32 * grit
		var target_stiff := clampf(comp * poise_f * (0.55 + 0.45 * (lucidity / 100.0)), will_floor, 1.0)
		posture_stiffness = lerpf(posture_stiffness, target_stiff, clampf(dt * 8.0, 0.0, 1.0))

	# Sub-step 3D physics 2x for unconditional spring stability
	var sub_dt := dt * 0.5
	for _s in range(2):
		_step_ragdoll(sub_dt)
		_step_soft_abdomen(sub_dt)
	_forward_kinematics()
	_step_twintails_3d(dt)
	_sync_visuals()

func _step_ragdoll(dt: float) -> void:
	# 1. Root Pelvis Stance Balance Spring + Real Gravity Knee-Buckle ONLY when poise/stiffness truly breaks!
	var stance_kp := 340.0 * posture_stiffness
	var stance_kd := 30.0
	var knee_sag := (1.0 - posture_stiffness) * (0.16 - 0.05 * gaze_lock) + (0.14 if (liver_collapse_timer > 0.0 and poise < 36.0) else 0.0)
	var target_root := root_rest + Vector3(0.0, -knee_sag, 0.0)
	var f_root := (target_root - root_pos) * stance_kp - root_vel * stance_kd
	# Gravity knee-buckle only engages once posture_stiffness drops below 0.58 (broken poise / fragile KO)!
	f_root.y -= 52.0 * 9.81 * maxf(0.0, 0.58 - posture_stiffness) * 1.65
	root_vel += (f_root / 52.0) * dt
	root_pos += root_vel * dt
	root_pos.y = clampf(root_pos.y, 0.52, 1.08)
	root_pos.x = clampf(root_pos.x, -0.42, 0.42)
	root_pos.z = clampf(root_pos.z, -0.48, 0.35)

	# Compute cumulative torso pitch/yaw/roll deviation so cervical righting reflex keeps eyes on opponent!
	var j_pel: BodyJoint3D = joints["pelvis"]
	var j_ll: BodyJoint3D = joints["lumbar_lower"]
	var j_lu: BodyJoint3D = joints["lumbar_upper"]
	var j_rib: BodyJoint3D = joints["ribcage"]
	var torso_d := (j_pel.rot - j_pel.rest_rot) + (j_ll.rot - j_ll.rest_rot) + (j_lu.rot - j_lu.rest_rot) + (j_rib.rot - j_rib.rest_rot)

	# 2. Per-Joint 3D PD Muscle Controller + Real Involuntary Reflex Torques + Active Anti-Droop Gaze Lock!
	var breath_pitch := sin(breath_phase) * 0.025
	var broken_mult := (1.0 - 0.16 * gaze_lock) if (poise < 36.0 or toughness_mode == "fragile") else (0.56 - 0.10 * gaze_lock)
	for k in joint_order:
		var j: BodyJoint3D = joints[k]
		var target := j.rest_rot
		var local_stiff := posture_stiffness

		var ext_torque := Vector3.ZERO
		if k in ["lumbar_lower", "lumbar_upper"]:
			if diaphragm_spasm > 0.0:
				ext_torque.x += 42.0 * minf(1.2, diaphragm_spasm) * broken_mult
			if nausea_timer > 0.0:
				ext_torque.x += 26.0 * minf(1.0, nausea_timer) * broken_mult
				ext_torque.z += -12.0 * minf(1.0, nausea_timer) * broken_mult
			if liver_collapse_timer > 0.0:
				ext_torque.x += 48.0 * minf(1.2, liver_collapse_timer) * broken_mult
				ext_torque.z += 38.0 * minf(1.2, liver_collapse_timer) * broken_mult
				ext_torque.y += -14.0 * minf(1.0, liver_collapse_timer) * broken_mult
			ext_torque.x += (1.0 - local_stiff) * j.mass * 1.10
		elif k == "ribcage":
			target.x += breath_pitch
			if diaphragm_spasm > 0.0:
				ext_torque.x += 12.0 * minf(1.2, diaphragm_spasm) * broken_mult
		elif k == "neck":
			# ACTIVE CERVICAL RIGHTING REFLEX: counter-pitch UP & counter-yaw toward opponent!
			target.x -= torso_d.x * 0.48 * gaze_lock
			target.y -= torso_d.y * 0.45 * gaze_lock
			target.z -= torso_d.z * 0.42 * gaze_lock
			if gaze_lock < 0.25:
				ext_torque.x += (0.25 - gaze_lock) * j.mass * 4.2
		elif k == "head":
			# ACTIVE GAZE-LOCK: keep chin level & eyes staring fiercely at the opponent!
			target.x -= torso_d.x * 0.46 * gaze_lock
			target.y -= torso_d.y * 0.50 * gaze_lock
			target.z -= torso_d.z * 0.45 * gaze_lock
			if gaze_lock < 0.25:
				ext_torque.x += (0.25 - gaze_lock) * j.mass * 3.8
		elif k == "arm_r_upper" and liver_collapse_timer > 0.0:
			target.x += 0.22 * (1.15 - 0.5 * gaze_lock); target.z += 0.36 * (1.15 - 0.5 * gaze_lock)
		elif k in ["arm_r_upper", "arm_l_upper"] and (diaphragm_spasm > 0.0 or nausea_timer > 0.0):
			target.x -= 0.18 * (1.15 - 0.5 * gaze_lock)

		var g_pitch := (1.0 + 0.90 * gaze_lock) if (k in ["neck", "head"]) else 1.0
		var g_yaw   := (1.0 + 0.22 * gaze_lock) if (k in ["neck", "head"]) else 1.0
		var base_kp := j.kp * (0.28 + 0.72 * local_stiff)
		var base_kd := j.kd * (0.45 + 0.55 * local_stiff)
		var kp_vec := Vector3(base_kp * g_pitch, base_kp * g_yaw, base_kp * g_pitch)
		var kd_vec := Vector3(base_kd * (1.0 + 0.35 * (g_pitch - 1.0)), base_kd * (1.0 + 0.15 * (g_yaw - 1.0)), base_kd * (1.0 + 0.35 * (g_pitch - 1.0)))
		var spring_torque := Vector3(
			(target.x - j.rot.x) * kp_vec.x,
			(target.y - j.rot.y) * kp_vec.y,
			(target.z - j.rot.z) * kp_vec.z
		) + ext_torque + j.reflex_torque
		j.reflex_torque = j.reflex_torque.lerp(Vector3.ZERO, clampf(dt * 8.0, 0.0, 1.0))

		# Semi-implicit Euler with exact exponential angular damping (never explodes even for light joints!)
		j.ang_vel.x = (j.ang_vel.x + (spring_torque.x / j.inertia.x) * dt) * exp(-(kd_vec.x / j.inertia.x) * dt)
		j.ang_vel.y = (j.ang_vel.y + (spring_torque.y / j.inertia.y) * dt) * exp(-(kd_vec.y / j.inertia.y) * dt)
		j.ang_vel.z = (j.ang_vel.z + (spring_torque.z / j.inertia.z) * dt) * exp(-(kd_vec.z / j.inertia.z) * dt)
		j.ang_vel = j.ang_vel.limit_length(24.0)
		j.rot += j.ang_vel * dt

		# Enforce anatomical joint limits with damped stop
		for ax in range(3):
			if j.rot[ax] < j.min_rot[ax]:
				j.rot[ax] = j.min_rot[ax]
				if j.ang_vel[ax] < 0.0: j.ang_vel[ax] *= -0.18
			elif j.rot[ax] > j.max_rot[ax]:
				j.rot[ax] = j.max_rot[ax]
				if j.ang_vel[ax] > 0.0: j.ang_vel[ax] *= -0.18

		j.last_stress = maxf(0.0, j.last_stress - dt * 1.6)

func _step_soft_abdomen(dt: float) -> void:
	# Viscoelastic pillow-like 3D mass-spring shell wrapped 360 deg around lumbar spine!
	var forces: Array[Vector3] = []
	forces.resize(AB_N)
	for i in range(AB_N):
		forces[i] = Vector3.ZERO

	for iy in range(1, AB_VER - 1):
		for ix in range(AB_RAD):
			var i := iy * AB_RAD + ix
			if ab_pinned[i] == 1:
				continue
			var cid := ab_comp[i]
			var k_loc := 32.0 + (core_tension * 52.0 if cid == 4 else (14.0 if cid == 3 else 0.0))
			var d_loc := 12.5 if cid in [2, 6] else 10.8
			var f := -ab_disp[i] * k_loc - ab_vel[i] * d_loc

			# Diaphragm spasm actively sucks the solar plexus inward!
			if cid == 1 and diaphragm_spasm > 0.01:
				f += -ab_normal_local[i] * (0.032 * minf(1.0, diaphragm_spasm) * 24.0)

			# 4-neighbor structural wrap-around springs (wrapping seamlessly 360 deg around ix!)
			var ix_l := (ix - 1 + AB_RAD) % AB_RAD
			var ix_r := (ix + 1) % AB_RAD
			var n_avg := (ab_disp[iy * AB_RAD + ix_l] + ab_disp[iy * AB_RAD + ix_r] +
				ab_disp[(iy - 1) * AB_RAD + ix] + ab_disp[(iy + 1) * AB_RAD + ix]) * 0.25
			f += (n_avg - ab_disp[i]) * 78.0
			forces[i] = f

	for i in range(AB_N):
		if ab_pinned[i] == 1:
			ab_disp[i] = Vector3.ZERO; ab_vel[i] = Vector3.ZERO
			continue
		ab_vel[i] += forces[i] * dt
		ab_disp[i] += ab_vel[i] * dt
		if ab_disp[i].length() > 0.068:
			ab_disp[i] = ab_disp[i].normalized() * 0.068

func _step_twintails_3d(dt: float) -> void:
	var hp := get_joint_world_pos("head")
	var accel := Vector3.ZERO
	if _has_prev_head:
		var vel := (hp - _prev_head_pos) / maxf(dt, 0.008)
		accel = ((vel - _prev_head_vel) / maxf(dt, 0.008)).limit_length(35.0)
		_prev_head_vel = vel
	else:
		_has_prev_head = true
		_prev_head_vel = Vector3.ZERO
	_prev_head_pos = hp
	var ext := Vector2(-accel.x * 0.18, accel.z * 0.18)
	hair_r_vel += (-48.0 * hair_r_rot - 4.8 * hair_r_vel + ext) * dt
	hair_r_rot = (hair_r_rot + hair_r_vel * dt).clamp(Vector2(-0.85, -0.85), Vector2(0.85, 0.85))
	hair_l_vel += (-48.0 * hair_l_rot - 4.8 * hair_l_vel + ext) * dt
	hair_l_rot = (hair_l_rot + hair_l_vel * dt).clamp(Vector2(-0.85, -0.85), Vector2(0.85, 0.85))

func get_max_abdomen_depth_m() -> float:
	var best := 0.0
	for i in range(AB_N):
		if ab_pinned[i] == 1: continue
		var inward := -ab_disp[i].dot(ab_normal_local[i])
		if inward > best: best = inward
	return best

func _load_textures_3d() -> void:
	_tex3d.clear()
	var keys := [
		"head_normal", "head_winded", "head_teary", "head_agony", "head_dizzy",
		"abdomen_skin", "sports_top", "shorts_sakura", "glove_red", "wrist_wrap", "hair_crimson", "skin_limb"
	]
	for k in keys:
		var path := ProjectSettings.globalize_path("res://assets/textures3d/%s.png" % k)
		if FileAccess.file_exists(path):
			var img := Image.load_from_file(path)
			if img != null and not img.is_empty():
				_tex3d[k] = ImageTexture.create_from_image(img)

func _make_mat(col: Color, alpha: float = 1.0, unshaded: bool = false, tex_key: String = "") -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var tex: Texture2D = _tex3d.get(tex_key, null) as Texture2D
	if tex != null:
		m.albedo_texture = tex
		m.albedo_color = Color(1.0, 1.0, 1.0, alpha)
	else:
		m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.roughness = 0.55
	if alpha < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _build_visual_rig() -> void:
	_visual_nodes.clear(); _xray_nodes.clear(); _skin_meshes.clear()
	_load_textures_3d()
	for k in joint_order:
		var anchor := Node3D.new()
		anchor.name = "Vis_" + k
		add_child(anchor)
		_visual_nodes[k] = anchor

	# Textured 3D skin & championship boxing outfit meshes
	_add_capsule("pelvis", Vector3(0, 0.01, 0), 0.145, 0.19, Color(0.14, 0.18, 0.36), "shorts_sakura")
	_add_capsule("ribcage", Vector3(0, 0.12, 0), 0.138, 0.27, Color(0.14, 0.18, 0.36), "sports_top")
	_add_capsule("neck", Vector3(0, 0.04, 0), 0.038, 0.11, Color(0.99, 0.84, 0.77), "skin_limb")
	var head_mi := _add_sphere("head", Vector3(0, 0.10, 0), 0.102, Color(0.99, 0.84, 0.77), "head_normal")
	_head_mat = head_mi.material_override as StandardMaterial3D
	_add_sphere("arm_r_upper", Vector3(0, 0.0, 0), 0.046, Color(0.99, 0.84, 0.77), "skin_limb")
	_add_capsule("arm_r_upper", Vector3(0, -0.13, 0), 0.042, 0.26, Color(0.99, 0.84, 0.77), "skin_limb")
	_add_capsule("arm_r_forearm", Vector3(0, -0.11, 0), 0.038, 0.21, Color(0.99, 0.84, 0.77), "skin_limb")
	_add_capsule("arm_r_forearm", Vector3(0, -0.18, 0), 0.045, 0.09, Color(0.95, 0.95, 0.96), "wrist_wrap")
	_add_sphere("arm_r_forearm", Vector3(0, -0.24, 0), 0.075, Color(0.88, 0.16, 0.24), "glove_red")
	_add_sphere("arm_l_upper", Vector3(0, 0.0, 0), 0.046, Color(0.99, 0.84, 0.77), "skin_limb")
	_add_capsule("arm_l_upper", Vector3(0, -0.13, 0), 0.042, 0.26, Color(0.99, 0.84, 0.77), "skin_limb")
	_add_capsule("arm_l_forearm", Vector3(0, -0.11, 0), 0.038, 0.21, Color(0.99, 0.84, 0.77), "skin_limb")
	_add_capsule("arm_l_forearm", Vector3(0, -0.18, 0), 0.045, 0.09, Color(0.95, 0.95, 0.96), "wrist_wrap")
	_add_sphere("arm_l_forearm", Vector3(0, -0.24, 0), 0.075, Color(0.88, 0.16, 0.24), "glove_red")
	_add_capsule("thigh_r", Vector3(0, -0.18, 0), 0.074, 0.36, Color(0.99, 0.84, 0.77), "skin_limb")
	_add_capsule("thigh_l", Vector3(0, -0.18, 0), 0.074, 0.36, Color(0.99, 0.84, 0.77), "skin_limb")

	# Internal X-Ray 3D Skeleton & Organs (visible in "xray" mode!)
	_add_xray_sphere("lumbar_lower", Vector3(0, 0.05, -0.05), 0.028, Color(1.0, 0.86, 0.38))
	_add_xray_sphere("lumbar_upper", Vector3(0, 0.05, -0.05), 0.028, Color(1.0, 0.86, 0.38))
	_add_xray_sphere("ribcage", Vector3(-0.06, -0.04, 0.03), 0.048, Color(1.0, 0.36, 0.22)) # Liver (-X right)
	_add_xray_sphere("ribcage", Vector3(0.055, -0.05, 0.035), 0.044, Color(0.35, 0.92, 0.56)) # Stomach (+X left)
	_add_xray_sphere("ribcage", Vector3(0.0, -0.01, 0.045), 0.038, Color(1.0, 0.88, 0.32)) # Solar Plexus

	# Dynamic UV-Mapped 3D Soft-Abdomen MeshInstance
	_ab_mesh_inst = MeshInstance3D.new()
	_ab_mesh_inst.name = "SoftAbdomen3DMesh"
	_ab_array_mesh = ArrayMesh.new()
	_ab_mesh_inst.mesh = _ab_array_mesh
	_ab_mesh_inst.material_override = _make_mat(Color(0.99, 0.83, 0.75), 1.0, false, "abdomen_skin")
	_ab_mesh_inst.set_meta("tex_key", "abdomen_skin")
	_ab_mesh_inst.set_meta("base_col", Color(0.99, 0.83, 0.75))
	add_child(_ab_mesh_inst)
	_skin_meshes.append(_ab_mesh_inst)
	if vrm_model_path != "":
		load_vrm_model(vrm_model_path)
	_sync_visuals()

func load_vrm_model(path: String) -> bool:
	var abs_path := ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(abs_path):
		return false
	if _vrm_root != null:
		_vrm_root.queue_free()
		_vrm_root = null
	_vrm_skeleton = null
	_vrm_face_mesh = null
	_vrm_bone_ids.clear()
	_vrm_meshes.clear()

	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(abs_path, state) != OK:
		return false
	var scene := doc.generate_scene(state)
	if scene == null:
		return false
	_vrm_root = Node3D.new()
	_vrm_root.name = "VRMCharacterRoot"
	_vrm_root.rotation.y = PI # VRM 0.x faces -Z -> rotate 180 deg to face +Z camera
	_vrm_root.add_child(scene)
	add_child(_vrm_root)

	_scan_vrm_nodes(_vrm_root)
	if _vrm_skeleton != null:
		# Hide primitive fallback skin capsules when real VRM humanoid is loaded
		for sm in _skin_meshes:
			sm.visible = false
		_map_vrm_bones()
	return _vrm_skeleton != null

func _scan_vrm_nodes(node: Node) -> void:
	if node is Skeleton3D and _vrm_skeleton == null:
		_vrm_skeleton = node as Skeleton3D
	elif node is MeshInstance3D:
		var mi := node as MeshInstance3D
		_vrm_meshes.append(mi)
		if mi.get_blend_shape_count() > 0 or mi.name.to_lower().contains("face"):
			_vrm_face_mesh = mi
	for ch in node.get_children():
		_scan_vrm_nodes(ch)

func _map_vrm_bones() -> void:
	if _vrm_skeleton == null:
		return
	var patterns := {
		"pelvis": ["hips", "pelvis"],
		"lumbar_lower": ["spine"],
		"lumbar_upper": ["chest"],
		"ribcage": ["upperchest", "upper_chest"],
		"neck": ["neck"],
		"head": ["head"],
		"clavicle_r": ["r_shoulder", "rightshoulder"],
		"arm_r_upper": ["r_upperarm", "rightupperarm"],
		"arm_r_forearm": ["r_lowerarm", "rightlowerarm"],
		"clavicle_l": ["l_shoulder", "leftshoulder"],
		"arm_l_upper": ["l_upperarm", "leftupperarm"],
		"arm_l_forearm": ["l_lowerarm", "leftlowerarm"],
		"thigh_r": ["r_upperleg", "rightupperleg"],
		"thigh_l": ["l_upperleg", "leftupperleg"],
	}
	for bi in range(_vrm_skeleton.get_bone_count()):
		var bn := _vrm_skeleton.get_bone_name(bi).to_lower()
		for jkey in patterns.keys():
			if _vrm_bone_ids.has(jkey):
				continue
			for pat in patterns[jkey]:
				if bn.ends_with(pat) or bn.contains("_" + pat):
					_vrm_bone_ids[jkey] = bi
					break

func _sync_vrm_skeleton_and_blendshapes() -> void:
	if _vrm_skeleton == null:
		return
	if _vrm_root != null:
		_vrm_root.position = root_pos - root_rest
	# Retarget real 14-joint Active Ragdoll deltas onto Skeleton3D humanoid bones!
	for jkey in _vrm_bone_ids.keys():
		var bi: int = _vrm_bone_ids[jkey]
		var j: BodyJoint3D = joints[jkey]
		var delta := j.rot - j.rest_rot
		var base_e := Vector3.ZERO
		if jkey == "pelvis": base_e = Vector3(0.02, 0.28, 0.0)
		elif jkey == "neck": base_e = Vector3(-0.04, -0.18, 0.0)
		elif jkey == "head": base_e = Vector3(0.06, -0.16, 0.02)
		var q := Quaternion.from_euler(Vector3(-(base_e.x + delta.x), base_e.y + delta.y, -(base_e.z + delta.z)))
		_vrm_skeleton.set_bone_pose_rotation(bi, q)

	# Drive real 3D facial BlendShapes from live physiological state + fighting willpower!
	if _vrm_face_mesh != null and _vrm_face_mesh.get_blend_shape_count() > 0:
		var conscious_grit := gaze_lock > 0.38
		var bs_angry := 0.30
		var bs_sorrow := 0.0
		var bs_surp := 0.0
		var bs_blink := 0.0
		var bs_o := 0.0
		var bs_e := 0.0
		if (stun_timer > 0.35 or lucidity < 42.0) and not conscious_grit:
			bs_surp = 0.65; bs_blink = 0.45; bs_angry = 0.0
		elif liver_collapse_timer > 0.08 or visceral_pain > 0.58:
			if conscious_grit:
				bs_angry = 0.82; bs_sorrow = 0.55; bs_blink = 0.22; bs_e = 0.72
			else:
				bs_sorrow = 1.0; bs_blink = 0.94; bs_e = 0.85; bs_angry = 0.35
		elif diaphragm_spasm > 0.10 or breath < 64.0:
			if conscious_grit:
				bs_angry = 0.68; bs_surp = 0.55; bs_o = 0.65; bs_sorrow = 0.30; bs_blink = 0.08
			else:
				bs_surp = 0.88; bs_o = 0.82; bs_sorrow = 0.45; bs_angry = 0.0
		elif visceral_pain > 0.18 or nausea_timer > 0.12:
			if conscious_grit:
				bs_angry = 0.74; bs_sorrow = 0.42; bs_blink = 0.16
			else:
				bs_sorrow = 0.86; bs_blink = 0.50; bs_angry = 0.0
		var am := _vrm_face_mesh.mesh as ArrayMesh
		if am != null:
			for bsi in range(_vrm_face_mesh.get_blend_shape_count()):
				var bsn: String = String(am.get_blend_shape_name(bsi)).to_lower()
				if bsn.contains("angry"): _vrm_face_mesh.set_blend_shape_value(bsi, bs_angry)
				elif bsn.contains("sorrow") or bsn.contains("sad"): _vrm_face_mesh.set_blend_shape_value(bsi, bs_sorrow)
				elif bsn.contains("surprised"): _vrm_face_mesh.set_blend_shape_value(bsi, bs_surp)
				elif bsn.ends_with("blink") or bsn.contains("close"): _vrm_face_mesh.set_blend_shape_value(bsi, bs_blink)
				elif bsn.ends_with("_o") or bsn == "o": _vrm_face_mesh.set_blend_shape_value(bsi, bs_o)
				elif bsn.ends_with("_e") or bsn == "e": _vrm_face_mesh.set_blend_shape_value(bsi, bs_e)

func _add_capsule(jname: String, offset: Vector3, r: float, h: float, col: Color, tex_key: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = r; cm.height = h
	mi.mesh = cm
	mi.position = offset
	mi.material_override = _make_mat(col, 1.0, false, tex_key)
	mi.set_meta("tex_key", tex_key)
	mi.set_meta("base_col", col)
	(_visual_nodes[jname] as Node3D).add_child(mi)
	_skin_meshes.append(mi)
	return mi

func _add_sphere(jname: String, offset: Vector3, r: float, col: Color, tex_key: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r; sm.height = r * 2.0
	mi.mesh = sm
	mi.position = offset
	mi.material_override = _make_mat(col, 1.0, false, tex_key)
	mi.set_meta("tex_key", tex_key)
	mi.set_meta("base_col", col)
	(_visual_nodes[jname] as Node3D).add_child(mi)
	_skin_meshes.append(mi)
	return mi

func _add_xray_sphere(jname: String, offset: Vector3, r: float, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r; sm.height = r * 2.0
	mi.mesh = sm
	mi.position = offset
	mi.material_override = _make_mat(col, 0.88, true)
	(_visual_nodes[jname] as Node3D).add_child(mi)
	_xray_nodes.append(mi)

func set_view_mode(mode: String) -> void:
	view_mode = mode
	var show_xray := (mode == "xray")
	for xn in _xray_nodes:
		xn.visible = show_xray
	if _vrm_root != null:
		for vm in _vrm_meshes:
			if mode == "xray":
				vm.material_override = _make_mat(Color(0.35, 0.72, 0.96), 0.24, false)
			elif mode == "dummy":
				vm.material_override = _make_mat(Color(0.95, 0.78, 0.14), 1.0, false)
			else:
				vm.material_override = null
		return
	for sm in _skin_meshes:
		var mat := sm.material_override as StandardMaterial3D
		if mat == null: continue
		var tk := String(sm.get_meta("tex_key", ""))
		var bc: Color = sm.get_meta("base_col", Color(0.99, 0.83, 0.75))
		if mode == "xray":
			mat.albedo_texture = null
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(0.35, 0.72, 0.96, 0.24)
		elif mode == "dummy":
			mat.albedo_texture = null
			mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			mat.albedo_color = Color(0.95, 0.78, 0.14, 1.0)
		else:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			var tex: Texture2D = _tex3d.get(tk, null) as Texture2D
			mat.albedo_texture = tex
			mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0) if tex != null else Color(bc.r, bc.g, bc.b, 1.0)

func _sync_visuals() -> void:
	if _visual_nodes.is_empty():
		return
	for k in joint_order:
		var j: BodyJoint3D = joints[k]
		var n: Node3D = _visual_nodes[k]
		n.position = j.world_pos
		n.basis = j.world_basis

	if _vrm_skeleton != null:
		_sync_vrm_skeleton_and_blendshapes()
		return

	# Dynamic 5-expression head skin switching in Bishoujo fallback mode
	if view_mode == "bishoujo" and _head_mat != null:
		var expr_key := "head_normal"
		if stun_timer > 0.22 or lucidity < 44.0:
			expr_key = "head_dizzy"
		elif liver_collapse_timer > 0.08 or visceral_pain > 0.60:
			expr_key = "head_agony"
		elif diaphragm_spasm > 0.10 or breath < 62.0:
			expr_key = "head_winded"
		elif visceral_pain > 0.20 or nausea_timer > 0.12:
			expr_key = "head_teary"
		var htex: Texture2D = _tex3d.get(expr_key, null) as Texture2D
		if htex != null and _head_mat.albedo_texture != htex:
			_head_mat.albedo_texture = htex

	if _ab_array_mesh != null:
		var cols := AB_RAD + 1
		var vn := cols * AB_VER
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var indices := PackedInt32Array()
		verts.resize(vn); normals.resize(vn); uvs.resize(vn)
		var pel: BodyJoint3D = joints["pelvis"]
		for iy in range(AB_VER):
			var v := 1.0 - float(iy) / float(AB_VER - 1)
			for col in range(cols):
				var ix := (col + (AB_RAD >> 1)) % AB_RAD
				var i := iy * AB_RAD + ix
				var vi := iy * cols + col
				verts[vi] = get_abdomen_node_world_pos(i)
				normals[vi] = (pel.world_basis * ab_normal_local[i]).normalized()
				uvs[vi] = Vector2(float(col) / float(AB_RAD), v)
		for iy in range(AB_VER - 1):
			for col in range(AB_RAD):
				var i0 := iy * cols + col
				var i1 := i0 + 1
				var i2 := (iy + 1) * cols + col
				var i3 := i2 + 1
				indices.append_array([i0, i1, i2, i1, i3, i2])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = indices
		_ab_array_mesh.clear_surfaces()
		_ab_array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
