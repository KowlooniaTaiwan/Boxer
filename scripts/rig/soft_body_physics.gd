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
const V_MIN := 0.675 # Top pinned boundary = Rigid Costal Arch (Ribcage)
const V_MAX := 0.875 # Bottom pinned boundary = Rigid Pelvis Waistband

# High-softness abdominal physics constants (tuned for full-size 12oz boxing glove momentum!)
const K_RESTORE := 34.0      # Soft elastic restore so deep glove craters linger & rebound naturally
const K_NEIGHBOR := 155.0    # Wave propagation stiffness between neighboring flesh nodes
const K_PRESSURE := 0.62     # Strong internal hydrostatic pressure (visible volume-preserving outward bulge!)
const DAMPING := 2.85        # Low damping for rich soft-tissue ripple & wobble
const MAX_DISP_XY := 54.0
const MAX_DISP_Z := 2.25     # Normalized Z depth (-2.25 = deep buried glove cave-in, +1.05 = outward bulge)

# Particle state arrays (size = NX * NY)
var dx: PackedFloat32Array = PackedFloat32Array()
var dy: PackedFloat32Array = PackedFloat32Array()
var dz: PackedFloat32Array = PackedFloat32Array()
var vx: PackedFloat32Array = PackedFloat32Array()
var vy: PackedFloat32Array = PackedFloat32Array()
var vz: PackedFloat32Array = PackedFloat32Array()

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
	hair_r_ang1 = 0.0; hair_r_vel1 = 0.0; hair_r_ang2 = 0.0; hair_r_vel2 = 0.0
	hair_l_ang1 = 0.0; hair_l_vel1 = 0.0; hair_l_ang2 = 0.0; hair_l_vel2 = 0.0
	_has_prev_head = false

func apply_abdominal_impulse(uv: Vector2, punch_dir: Vector2, is_heavy: bool, softness_mult: float = 1.0) -> void:
	# Inject real 3D momentum impulse from a full-size boxing glove into the 13x9 soft abdominal grid!
	var radius_u := (0.215 if is_heavy else 0.155) * softness_mult
	var radius_v := (0.102 if is_heavy else 0.076) * softness_mult
	var imp_z := -(22.5 if is_heavy else 13.5) * softness_mult
	var imp_xy := (520.0 if is_heavy else 310.0) * softness_mult

	for iy in range(1, NY - 1): # Top & bottom rows are pinned to rigid ribcage / pelvis
		var pv := lerpf(V_MIN, V_MAX, float(iy) / float(NY - 1))
		for ix in range(NX):
			var pu := lerpf(U_MIN, U_MAX, float(ix) / float(NX - 1))
			var nu := (pu - uv.x) / radius_u
			var nv := (pv - uv.y) / radius_v
			var d2 := nu * nu + nv * nv
			if d2 < 1.0:
				var w := pow(cos(sqrt(d2) * PI * 0.5), 1.25)
				var idx := iy * NX + ix
				vz[idx] += imp_z * w
				vx[idx] += punch_dir.x * imp_xy * w
				vy[idx] += punch_dir.y * imp_xy * w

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
	for iy in range(1, NY - 1):
		var row := iy * NX
		for ix in range(NX):
			var z := dz[row + ix]
			if z < 0.0:
				total_inward_z += -z
			active_count += 1.0

	# Hydrostatic internal abdominal pressure: compressing one spot pushes neighboring soft flesh OUT!
	var pressure_z := (total_inward_z / maxf(active_count, 1.0)) * K_PRESSURE * 235.0

	for i in range(n):
		_fx[i] = 0.0; _fy[i] = 0.0; _fz[i] = 0.0

	for iy in range(1, NY - 1):
		var row := iy * NX
		var v_frac := float(iy) / float(NY - 1)
		var edge_soft := sin(v_frac * PI) # Softest in mid-belly, firmer near ribcage/pelvis
		for ix in range(NX):
			var i := row + ix
			# 1. Elastic restore to rest surface + damping
			var fx := -K_RESTORE * dx[i] - DAMPING * vx[i]
			var fy := -K_RESTORE * dy[i] - DAMPING * vy[i]
			var fz := -K_RESTORE * dz[i] - DAMPING * vz[i]

			# 2. Internal hydrostatic pressure pushes non-caved soft flesh outward (+Z bulge & slight radial expansion)
			if dz[i] > -0.35:
				fz += pressure_z * edge_soft
				var u_rel := (float(ix) / float(NX - 1)) - 0.5
				fx += u_rel * pressure_z * 2.8 * edge_soft

			# 3. 8-neighbor structural & diagonal shear springs -> REAL wave propagation & boundary reflection!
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
	for iy in range(1, NY - 1):
		var row := iy * NX
		for ix in range(NX):
			var i := row + ix
			vx[i] += _fx[i] * dt
			vy[i] += _fy[i] * dt
			vz[i] += _fz[i] * dt
			dx[i] = clampf(dx[i] + vx[i] * dt, -MAX_DISP_XY, MAX_DISP_XY)
			dy[i] = clampf(dy[i] + vy[i] * dt, -MAX_DISP_XY, MAX_DISP_XY)
			dz[i] = clampf(dz[i] + vz[i] * dt, -MAX_DISP_Z, 1.05)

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

	# Newtonian Rigid Ribcage (mass = 1.7 -> holds steady in Phase 1, then snaps down decisively in Phase 2!)
	var target_drop := (muscle_center_drive * 36.0 + (muscle_right_drive + muscle_left_drive) * 16.0) + avg_z_center * 14.0
	var rib_mass := 1.7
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
