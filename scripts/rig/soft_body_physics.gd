class_name SoftBodyPhysics
extends RefCounted

## Real-time 2D/2.5D Soft-Body + Rigid-Body Biomechanical Physics Solver:
## 1. 13x9 Soft Abdominal Mass-Spring-Pressure Grid (real 3D displacement dx/dy/dz,
##    8-neighbor structural/shear wave propagation, rigid ribcage/pelvis boundary reflection,
##    and hydrostatic internal pressure causing volume-preserving outward bulge!).
## 2. Rigid Ribcage & Pelvis Newtonian Inertia Solver (real mass & rotational inertia
##    coupled to lumbar spring + abdominal muscular contraction force).
## 3. Dual 2-Link Spring-Damper Twintail Hair Physics driven by real head acceleration.

const NX := 13
const NY := 9
const U_MIN := 0.24
const U_MAX := 0.76
const V_MIN := 0.655 # Top of solar plexus / costal arch dome
const V_MAX := 0.875 # Bottom pinned boundary = Rigid Pelvis Waistband

# 6-Compartment Anatomical Material Grid + Dynamic Core Tension + Linea Alba Seam Barriers!
const K_RESTORE := 26.0
const K_NEIGHBOR := 72.0
const K_PRESSURE := 0.14
const DAMPING := 11.2
const MAX_DISP_XY := 22.0
const MAX_DISP_Z := 2.60

# Anatomical compartment IDs
const COMP_BONE := 0
const COMP_SOLAR := 1    # Upper epigastrium / diaphragm notch (deepest, softest)
const COMP_STOMACH := 2  # Upper-left soft visceral pouch (slow, high damping)
const COMP_LIVER := 3    # Right under-rib solid organ (firmer oblique compression)
const COMP_ABS := 4      # Central rectus abdominis (DYNAMIC tension: hard when braced, soft when compromised!)
const COMP_FLANK := 5    # Outer oblique waist (ONLY region allowing true C-shaped lateral waist indent!)
const COMP_LOWER := 6    # Lower gut (plush pillow pressing into waistband)

static func torso_midline_u(v: float) -> float:
	# Sakura's orthodox 3/4 stance faces ~25 deg toward screen-left:
	# Sternum/xiphoid midline is at u=0.425 (v=0.67), angling gently to navel u=0.445 (v=0.81).
	return 0.425 + (v - 0.67) * 0.14

static func costal_arch_v(u: float) -> float:
	# Real 3/4-perspective inverted-V bony ribcage lower edge matching sakura_body.png:
	# Apex at solar plexus (u=0.425 -> v=0.668); screen-left (Sakura's right, foreshortened)
	# curves down steeply over 0.105 UV, while screen-right (Sakura's left, camera-facing)
	# sweeps wider over 0.220 UV.
	var du := u - 0.425
	var half_w := 0.105 if du < 0.0 else 0.220
	var t := minf(absf(du) / half_w, 1.15)
	return clampf(0.668 + pow(t, 1.38) * 0.095, 0.668, 0.772)

static func is_ribcage_bone(u: float, v: float) -> bool:
	return v <= costal_arch_v(u)

static func classify_compartment(u: float, v: float) -> int:
	if v <= costal_arch_v(u) or v >= 0.870:
		return COMP_BONE
	var um := torso_midline_u(v)
	if u < um - 0.085 or u > um + 0.185:
		return COMP_FLANK
	if v >= 0.815:
		return COMP_LOWER
	if u >= um - 0.045 and u <= um + 0.065:
		return COMP_SOLAR if v < 0.745 else COMP_ABS
	if u > um + 0.065:
		return COMP_STOMACH
	return COMP_LIVER

# Particle state arrays (size = NX * NY)
var dx: PackedFloat32Array = PackedFloat32Array()
var dy: PackedFloat32Array = PackedFloat32Array()
var dz: PackedFloat32Array = PackedFloat32Array()
var vx: PackedFloat32Array = PackedFloat32Array()
var vy: PackedFloat32Array = PackedFloat32Array()
var vz: PackedFloat32Array = PackedFloat32Array()
var _pinned: PackedByteArray = PackedByteArray()
var _comp: PackedByteArray = PackedByteArray()
var _node_k: PackedFloat32Array = PackedFloat32Array()
var _node_d: PackedFloat32Array = PackedFloat32Array()
var _node_max_z: PackedFloat32Array = PackedFloat32Array()
var _node_lat: PackedFloat32Array = PackedFloat32Array()

# Dynamic physiological & fighter-profile modifiers
var core_tension: float = 0.80    # 0.0 = relaxed/compromised belly, 1.0 = braced athlete rectus abdominis
var diaphragm_spasm: float = 0.0  # >0 = upper epigastrium actively sucked inward by diaphragm lock!
var nausea_spasm: float = 0.0     # >0 = stomach compartment pulses with dry-heave micro-spasms!
var rib_mass_mult: float = 1.0    # Scaled by opponent FighterProfile (petite 0.76, standard 1.0, tall 1.32)
var _phys_time: float = 0.0

# Temporary force accumulators
var _fx: PackedFloat32Array = PackedFloat32Array()
var _fy: PackedFloat32Array = PackedFloat32Array()
var _fz: PackedFloat32Array = PackedFloat32Array()

# Rigid Ribcage Newtonian State (real mass & rotational inertia!)
var rib_drop: float = 0.0
var rib_vdrop: float = 0.0
var rib_pitch: float = 0.0
var rib_vpitch: float = 0.0
var rib_roll: float = 0.0
var rib_vroll: float = 0.0

# Rigid Pelvis Tilt Spring-Damper State
var pel_tilt: float = 0.0
var pel_vtilt: float = 0.0

# Active muscular contraction drive forces (from neurological pain reflex)
var muscle_center_drive: float = 0.0
var muscle_right_drive: float = 0.0
var muscle_left_drive: float = 0.0
var muscle_pitch_drive: float = 0.0
var muscle_pelvis_drive: float = 0.0
var muscle_hold_timer: float = 0.0

# Dual 2-Link Spring-Damper Twintail Hair Physics (Right = screen-left, Left = screen-right)
var hair_r_ang1: float = 0.0
var hair_r_vel1: float = 0.0
var hair_r_ang2: float = 0.0
var hair_r_vel2: float = 0.0
var hair_l_ang1: float = 0.0
var hair_l_vel1: float = 0.0
var hair_l_ang2: float = 0.0
var hair_l_vel2: float = 0.0

var _prev_head_pos: Vector2 = Vector2.ZERO
var _prev_head_vel: Vector2 = Vector2.ZERO
var _has_prev_head: bool = false

func _init() -> void:
	var n := NX * NY
	dx.resize(n); dy.resize(n); dz.resize(n)
	vx.resize(n); vy.resize(n); vz.resize(n)
	_fx.resize(n); _fy.resize(n); _fz.resize(n)
	_pinned.resize(n); _comp.resize(n)
	_node_k.resize(n); _node_d.resize(n); _node_max_z.resize(n); _node_lat.resize(n)
	for iy in range(NY):
		var pv := lerpf(V_MIN, V_MAX, float(iy) / float(NY - 1))
		for ix in range(NX):
			var pu := lerpf(U_MIN, U_MAX, float(ix) / float(NX - 1))
			var idx := iy * NX + ix
			var pin := (iy == 0) or (iy == NY - 1) or (pv <= costal_arch_v(pu))
			_pinned[idx] = 1 if pin else 0
			var cid := COMP_BONE if pin else classify_compartment(pu, pv)
			_comp[idx] = cid
			match cid:
				COMP_SOLAR:
					_node_k[idx] = 18.0; _node_d[idx] = 11.5; _node_max_z[idx] = 2.60; _node_lat[idx] = 0.22
				COMP_STOMACH:
					_node_k[idx] = 16.0; _node_d[idx] = 14.5; _node_max_z[idx] = 2.45; _node_lat[idx] = 0.30
				COMP_LIVER:
					_node_k[idx] = 38.0; _node_d[idx] = 10.5; _node_max_z[idx] = 1.85; _node_lat[idx] = 0.45
				COMP_ABS:
					_node_k[idx] = 22.0; _node_d[idx] = 9.2;  _node_max_z[idx] = 2.35; _node_lat[idx] = 0.20
				COMP_FLANK:
					_node_k[idx] = 24.0; _node_d[idx] = 10.0; _node_max_z[idx] = 2.15; _node_lat[idx] = 1.00
				COMP_LOWER:
					_node_k[idx] = 19.0; _node_d[idx] = 13.0; _node_max_z[idx] = 2.45; _node_lat[idx] = 0.25
				_:
					_node_k[idx] = 26.0; _node_d[idx] = 11.2; _node_max_z[idx] = 0.0;  _node_lat[idx] = 0.0
	reset()

func reset() -> void:
	var n := NX * NY
	for i in range(n):
		dx[i] = 0.0; dy[i] = 0.0; dz[i] = 0.0
		vx[i] = 0.0; vy[i] = 0.0; vz[i] = 0.0
	rib_drop = 0.0; rib_vdrop = 0.0
	rib_pitch = 0.0; rib_vpitch = 0.0
	rib_roll = 0.0; rib_vroll = 0.0
	pel_tilt = 0.0; pel_vtilt = 0.0
	muscle_center_drive = 0.0; muscle_right_drive = 0.0; muscle_left_drive = 0.0
	muscle_pitch_drive = 0.0; muscle_pelvis_drive = 0.0; muscle_hold_timer = 0.0
	core_tension = 0.80; diaphragm_spasm = 0.0; nausea_spasm = 0.0
	hair_r_ang1 = 0.0; hair_r_vel1 = 0.0; hair_r_ang2 = 0.0; hair_r_vel2 = 0.0
	hair_l_ang1 = 0.0; hair_l_vel1 = 0.0; hair_l_ang2 = 0.0; hair_l_vel2 = 0.0
	_has_prev_head = false

func apply_abdominal_impulse(uv: Vector2, punch_dir: Vector2, is_heavy: bool, softness_mult: float = 1.0, foot_mult: float = 1.0, pressure_mult: float = 1.0) -> void:
	# Deep Z-axis fist sink modulated by per-compartment anatomy, glove footprint, pressure & dynamic core tension!
	var radius_u := (0.195 if is_heavy else 0.142) * softness_mult * foot_mult
	var radius_v := (0.092 if is_heavy else 0.068) * softness_mult * foot_mult
	var imp_z := -(28.0 if is_heavy else 16.5) * softness_mult * pressure_mult
	var imp_xy := (165.0 if is_heavy else 95.0) * softness_mult * pressure_mult

	for iy in range(1, NY - 1):
		var pv := lerpf(V_MIN, V_MAX, float(iy) / float(NY - 1))
		for ix in range(NX):
			var idx := iy * NX + ix
			if _pinned[idx] == 1:
				continue # Rigid bony ribcage refuses to cave in!
			var pu := lerpf(U_MIN, U_MAX, float(ix) / float(NX - 1))
			var nu := (pu - uv.x) / radius_u
			var nv := (pv - uv.y) / radius_v
			var d2 := nu * nu + nv * nv
			if d2 < 1.0:
				var w := pow(cos(sqrt(d2) * PI * 0.5), 1.35)
				var cid := _comp[idx]
				# Braced central abs resist Z penetration; relaxed/countered abs yield deeply!
				var z_mod := (1.0 - core_tension * 0.52) if cid == COMP_ABS else (0.78 if cid == COMP_LIVER else 1.05)
				var lat_mod := _node_lat[idx]
				vz[idx] += imp_z * w * z_mod
				vx[idx] += punch_dir.x * imp_xy * w * lat_mod
				vy[idx] += punch_dir.y * imp_xy * w * (0.35 + 0.65 * lat_mod)

func apply_muscle_reflex(center: float, right_f: float, left_f: float, pitch: float, pel: float, hold_s: float) -> void:
	muscle_center_drive = maxf(muscle_center_drive, center)
	muscle_right_drive = maxf(muscle_right_drive, right_f)
	muscle_left_drive = maxf(muscle_left_drive, left_f)
	muscle_pitch_drive = pitch
	muscle_pelvis_drive = maxf(muscle_pelvis_drive, pel)
	muscle_hold_timer = maxf(muscle_hold_timer, hold_s)

func apply_hair_impulse(imp_r: float, imp_l: float) -> void:
	hair_r_vel1 += imp_r
	hair_r_vel2 += imp_r * 1.35
	hair_l_vel1 += imp_l
	hair_l_vel2 += imp_l * 1.35

func step(delta: float, head_pos_local: Vector2 = Vector2.ZERO) -> void:
	var dt := minf(delta, 0.033)
	if dt <= 0.0001:
		return
	_phys_time += dt

	# Sub-step twice for rock-solid spring stability even on deep heavy impacts!
	var sub_dt := dt * 0.5
	for _s in range(2):
		_step_abdomen_springs(sub_dt)
		_step_rigid_ribcage_and_pelvis(sub_dt)
	_step_twintails(dt, head_pos_local)

func _step_abdomen_springs(dt: float) -> void:
	var n := NX * NY
	var total_inward_z := 0.0
	var active_count := 0.0
	for i in range(n):
		if _pinned[i] == 1:
			continue
		var z := dz[i]
		if z < 0.0:
			total_inward_z += -z
		active_count += 1.0

	var pressure_z := (total_inward_z / maxf(active_count, 1.0)) * K_PRESSURE * 90.0

	for i in range(n):
		_fx[i] = 0.0; _fy[i] = 0.0; _fz[i] = 0.0

	for iy in range(1, NY - 1):
		var row := iy * NX
		var v_frac := float(iy) / float(NY - 1)
		var edge_soft := sin(v_frac * PI)
		for ix in range(NX):
			var i := row + ix
			if _pinned[i] == 1:
				continue
			var cid := _comp[i]
			var k_loc := _node_k[i] + (core_tension * 58.0 if cid == COMP_ABS else 0.0)
			var d_loc := _node_d[i]

			# 1. Per-compartment viscoelastic restore + damping
			var fx := -k_loc * dx[i] - d_loc * vx[i]
			var fy := -k_loc * dy[i] - d_loc * vy[i]
			var fz := -k_loc * dz[i] - d_loc * vz[i]

			# Diaphragm spasm actively sucks the solar plexus inward (locked breath)!
			if cid == COMP_SOLAR and diaphragm_spasm > 0.01:
				fz += (-0.75 * diaphragm_spasm - dz[i]) * 22.0
			# Stomach nausea causes rhythmic visceral dry-heave micro-spasms!
			if cid == COMP_STOMACH and nausea_spasm > 0.01:
				var heave := maxf(0.0, sin(_phys_time * 16.0)) * nausea_spasm
				fz -= heave * 18.0

			# 2. Subtle rim cushion around buried glove
			if dz[i] > -0.22:
				fz += pressure_z * edge_soft

			# 3. 8-neighbor springs with Linea Alba & Compartmental Seam Barriers (no uniform blob smearing!)
			var sum_dx := 0.0; var sum_dy := 0.0; var sum_dz := 0.0
			var w_sum := 0.0
			for oy in range(-1, 2):
				var ny := iy + oy
				if ny < 0 or ny >= NY:
					continue
				for ox in range(-1, 2):
					if ox == 0 and oy == 0:
						continue
					var nx := ix + ox
					if nx < 0 or nx >= NX:
						continue
					var w := 1.0 if (ox == 0 or oy == 0) else 0.5
					var ni := ny * NX + nx
					# Attenuate wave coupling across different anatomical compartments or across Linea Alba!
					if _comp[ni] != cid:
						w *= 0.38
					sum_dx += (dx[ni] - dx[i]) * w
					sum_dy += (dy[ni] - dy[i]) * w
					sum_dz += (dz[ni] - dz[i]) * w
					w_sum += w
			if w_sum > 0.0:
				var inv_w := K_NEIGHBOR / w_sum
				fx += sum_dx * inv_w
				fy += sum_dy * inv_w
				fz += sum_dz * inv_w

			_fx[i] = fx; _fy[i] = fy; _fz[i] = fz

	# Semi-implicit Euler integration (symplectic -> energy-stable!)
	for i in range(n):
		if _pinned[i] == 1:
			dx[i] = 0.0; dy[i] = 0.0; dz[i] = 0.0
			vx[i] = 0.0; vy[i] = 0.0; vz[i] = 0.0
			continue
		var cid := _comp[i]
		var max_z := _node_max_z[i] - (core_tension * 1.10 if cid == COMP_ABS else 0.0)
		var max_xy := MAX_DISP_XY * (0.45 + 0.55 * _node_lat[i])
		vx[i] += _fx[i] * dt
		vy[i] += _fy[i] * dt
		vz[i] += _fz[i] * dt
		dx[i] = clampf(dx[i] + vx[i] * dt, -max_xy, max_xy)
		dy[i] = clampf(dy[i] + vy[i] * dt, -max_xy, max_xy)
		dz[i] = clampf(dz[i] + vz[i] * dt, -max_z, 0.24)

func _step_rigid_ribcage_and_pelvis(dt: float) -> void:
	if muscle_hold_timer > 0.0:
		muscle_hold_timer = maxf(0.0, muscle_hold_timer - dt)
	else:
		var decay := clampf(dt * 4.5, 0.0, 1.0)
		muscle_center_drive = lerpf(muscle_center_drive, 0.0, decay)
		muscle_right_drive = lerpf(muscle_right_drive, 0.0, decay)
		muscle_left_drive = lerpf(muscle_left_drive, 0.0, decay)
		muscle_pitch_drive = lerpf(muscle_pitch_drive, 0.0, decay)
		muscle_pelvis_drive = lerpf(muscle_pelvis_drive, 0.0, decay)

	# Measure real downward/asymmetric pull exerted by the compressed soft abdominal cavity!
	var avg_z_center := 0.0
	var avg_z_right := 0.0
	var avg_z_left := 0.0
	for iy in range(1, NY - 1):
		var row := iy * NX
		for ix in range(NX):
			var z_in := maxf(0.0, -dz[row + ix])
			if ix < 4:
				avg_z_right += z_in
			elif ix >= NX - 4:
				avg_z_left += z_in
			else:
				avg_z_center += z_in
	avg_z_center /= float((NY - 2) * (NX - 8))
	avg_z_right /= float((NY - 2) * 4)
	avg_z_left /= float((NY - 2) * 4)

	# Newtonian Rigid Ribcage scaled by opponent FighterProfile mass!
	var target_drop := (muscle_center_drive * 36.0 + (muscle_right_drive + muscle_left_drive) * 16.0) + avg_z_center * 14.0
	var rib_mass := 1.7 * maxf(rib_mass_mult, 0.5)
	var f_drop := (target_drop - rib_drop) * 240.0 - rib_vdrop * 22.0
	rib_vdrop += (f_drop / rib_mass) * dt
	rib_drop = clampf(rib_drop + rib_vdrop * dt, -10.0, 56.0)

	var target_pitch := muscle_pitch_drive + avg_z_center * 0.35
	var f_pitch := (target_pitch - rib_pitch) * 140.0 - rib_vpitch * 19.0
	rib_vpitch += (f_pitch / 2.2) * dt
	rib_pitch = clampf(rib_pitch + rib_vpitch * dt, -0.30, 1.05)

	var target_roll := clampf((muscle_left_drive - muscle_right_drive) * 0.21 + (avg_z_left - avg_z_right) * 0.12, -0.22, 0.22)
	var f_roll := (target_roll - rib_roll) * 150.0 - rib_vroll * 18.0
	rib_vroll += (f_roll / 2.0) * dt
	rib_roll = clampf(rib_roll + rib_vroll * dt, -0.24, 0.24)

	# Rigid Pelvis posterior tilt spring-damper
	var target_pel := muscle_pelvis_drive + avg_z_center * 0.22
	var f_pel := (target_pel - pel_tilt) * 155.0 - pel_vtilt * 20.0
	pel_vtilt += (f_pel / 2.1) * dt
	pel_tilt = clampf(pel_tilt + pel_vtilt * dt, 0.0, 1.05)

func _step_twintails(dt: float, head_pos: Vector2) -> void:
	var accel := Vector2.ZERO
	if _has_prev_head:
		var vel := (head_pos - _prev_head_pos) / maxf(dt, 0.008)
		accel = (vel - _prev_head_vel) / maxf(dt, 0.008)
		accel = accel.limit_length(2400.0)
		_prev_head_vel = vel
	else:
		_has_prev_head = true
		_prev_head_vel = Vector2.ZERO
	_prev_head_pos = head_pos

	# Inertial torque from real head acceleration!
	var ext_r := -accel.x * 0.0038 + accel.y * 0.0022
	var ext_l := -accel.x * 0.0038 - accel.y * 0.0022

	# 2-link coupled angular spring-damper for Right & Left Twintails
	hair_r_vel1 += (-62.0 * hair_r_ang1 - 5.2 * hair_r_vel1 + ext_r) * dt
	hair_r_ang1 = clampf(hair_r_ang1 + hair_r_vel1 * dt, -0.55, 0.55)
	hair_r_vel2 += (-44.0 * (hair_r_ang2 - hair_r_ang1 * 1.15) - 4.0 * hair_r_vel2 + ext_r * 1.2) * dt
	hair_r_ang2 = clampf(hair_r_ang2 + hair_r_vel2 * dt, -0.78, 0.78)

	hair_l_vel1 += (-62.0 * hair_l_ang1 - 5.2 * hair_l_vel1 + ext_l) * dt
	hair_l_ang1 = clampf(hair_l_ang1 + hair_l_vel1 * dt, -0.55, 0.55)
	hair_l_vel2 += (-44.0 * (hair_l_ang2 - hair_l_ang1 * 1.15) - 4.0 * hair_l_vel2 + ext_l * 1.2) * dt
	hair_l_ang2 = clampf(hair_l_ang2 + hair_l_vel2 * dt, -0.78, 0.78)

func sample_displacement(u: float, v: float) -> Vector3:
	# Bilinear interpolation of simulated 3D soft-body displacement (dx, dy, dz) at any body UV!
	if u < U_MIN or u > U_MAX or v < V_MIN or v > V_MAX:
		return Vector3.ZERO
	var gx := clampf((u - U_MIN) / (U_MAX - U_MIN) * float(NX - 1), 0.0, float(NX - 1) - 0.001)
	var gy := clampf((v - V_MIN) / (V_MAX - V_MIN) * float(NY - 1), 0.0, float(NY - 1) - 0.001)
	var x0 := int(gx); var y0 := int(gy)
	var x1 := mini(x0 + 1, NX - 1); var y1 := mini(y0 + 1, NY - 1)
	var fx := gx - float(x0); var fy := gy - float(y0)

	var i00 := y0 * NX + x0; var i10 := y0 * NX + x1
	var i01 := y1 * NX + x0; var i11 := y1 * NX + x1

	var ox := lerpf(lerpf(dx[i00], dx[i10], fx), lerpf(dx[i01], dx[i11], fx), fy)
	var oy := lerpf(lerpf(dy[i00], dy[i10], fx), lerpf(dy[i01], dy[i11], fx), fy)
	var oz := lerpf(lerpf(dz[i00], dz[i10], fx), lerpf(dz[i01], dz[i11], fx), fy)
	return Vector3(ox, oy, oz)

func get_max_depth_z() -> float:
	var best := 0.0
	for i in range(NX * NY):
		if dz[i] < -best:
			best = -dz[i]
	return best

func get_max_bulge_z() -> float:
	var best := 0.0
	for i in range(NX * NY):
		if dz[i] > best:
			best = dz[i]
	return best

func get_boundary_wave_energy() -> float:
	# Energy near top/bottom rows (iy=1 and iy=NY-2) to verify real wave propagation to ribcage/pelvis!
	var e := 0.0
	for ix in range(NX):
		e += absf(dz[1 * NX + ix]) + absf(dz[(NY - 2) * NX + ix])
	return e

func write_heightfield_rgba(img: Image) -> void:
	# Encode live simulated (dx, dy, dz) into an RGBA8 13x9 texture for real-time GPU 3D normal lighting!
	for iy in range(NY):
		var row := iy * NX
		for ix in range(NX):
			var i := row + ix
			var r := clampf(dx[i] / MAX_DISP_XY * 0.5 + 0.5, 0.0, 1.0)
			var g := clampf(dy[i] / MAX_DISP_XY * 0.5 + 0.5, 0.0, 1.0)
			var b := clampf(dz[i] / MAX_DISP_Z * 0.5 + 0.5, 0.0, 1.0)
			img.set_pixel(ix, iy, Color(r, g, b, 1.0))
