class_name SkinnedTorso
extends Node2D

## Live2D-grade 3-Zone Biomechanical Torso Mesh powered by REAL 2D/2.5D SoftBodyPhysics:
##   Zone A (v <= 0.695): RIGID RIBCAGE with real Newtonian mass & inertia (SoftBodyPhysics)
##   Zone B (0.695 < v < 0.855): REAL 13x9 MASS-SPRING-PRESSURE SOFT ABDOMEN (real wave reflection & hydrostatic bulge!)
##   Zone C (v >= 0.855): RIGID PELVIS anchored to stance with spring-damper posterior tilt
##   Hair (v < 0.48): REAL 2-link spring-damper twintails driven by head acceleration!

const GX := 28
const GY := 38
const BODY_W := 540.0
const BODY_H := 720.0
const BODY_ASPECT := BODY_W / BODY_H

const V_RIB_BOTTOM := 0.695
const V_PELVIS_TOP := 0.855

var mesh_poly: Polygon2D
var shader_mat: ShaderMaterial
var phys: SoftBodyPhysics
var _phys_img: Image
var _phys_tex: ImageTexture

var tex_body: Texture2D
var face_textures: Dictionary = {}
var ab_textures: Dictionary = {}
var head_angle_textures: Dictionary = {}
var chest_textures: Dictionary = {}

# Pose inputs from BishoujoRig
var torso_rot: float = 0.0
var head_rot: float = 0.0
var head_dip: float = 0.0
var breath_exp: float = 0.5
var anim_time: float = 0.0

# Phase-1 -> Phase-2 delayed muscle reflex triggers (for neurological pain reflex!)
var _pending_contractions: Array[Dictionary] = []

var face_blend: float = 0.0
var impact_tint: float = 0.0

# Whole-Abdomen Fighting-Manga 2-frame swap animation state
var ab_anim_zone: String = ""
var ab_anim_frame: String = "f1"
var ab_anim_timer: float = 0.0
var ab_anim_f1_dur: float = 0.26
var ab_anim_f2_dur: float = 0.72
var ab_anim_blend: float = 0.0

# Redrawn 3D-Angle Head Keyframe swap state (rigid skull + true 3D perspective!)
var head_angle_name: String = ""
var head_angle_timer: float = 0.0
var head_angle_dur: float = 0.48
var head_angle_blend: float = 0.0

# Chest / Sternum Fighting-Manga swap + 2-layer soft-over-bone spring rebound
var chest_anim_name: String = ""
var chest_anim_timer: float = 0.0
var chest_anim_dur: float = 0.42
var chest_anim_blend: float = 0.0
var chest_r: float = 0.0
var chest_rv: float = 0.0
var chest_l: float = 0.0
var chest_lv: float = 0.0

var active_dents: Array[Dictionary] = []
var flush_marks: Array[Dictionary] = []

var _base_uvs: PackedVector2Array = PackedVector2Array()
var _verts: PackedVector2Array = PackedVector2Array()

func _ready() -> void:
	phys = SoftBodyPhysics.new()
	_phys_img = Image.create(SoftBodyPhysics.NX, SoftBodyPhysics.NY, false, Image.FORMAT_RGBA8)
	phys.write_heightfield_rgba(_phys_img)
	_phys_tex = ImageTexture.create_from_image(_phys_img)
	_load_textures()
	_build_mesh()

func _load_textures() -> void:
	tex_body = load("res://assets/sprites/sakura_body.png")
	face_textures["winded"] = load("res://assets/sprites/sakura_face_winded.png")
	face_textures["teary"] = load("res://assets/sprites/sakura_face_teary.png")
	face_textures["agony"] = load("res://assets/sprites/sakura_face_agony.png")
	face_textures["dizzy"] = load("res://assets/sprites/sakura_face_dizzy.png")
	face_textures["ab_grit"] = load("res://assets/sprites/sakura_face_ab_grit.png")
	face_textures["ab_gasp"] = load("res://assets/sprites/sakura_face_ab_gasp.png")
	face_textures["ab_nausea"] = load("res://assets/sprites/sakura_face_ab_nausea.png")
	face_textures["ab_shock"] = load("res://assets/sprites/sakura_face_ab_shock.png")
	face_textures["ab_exhale_burst"] = load("res://assets/sprites/sakura_face_ab_exhale_burst.png")
	face_textures["ab_wheeze_lock"] = load("res://assets/sprites/sakura_face_ab_wheeze_lock.png")
	face_textures["ab_hollow_gasp"] = load("res://assets/sprites/sakura_face_ab_hollow_gasp.png")
	face_textures["ab_gag_heave"] = load("res://assets/sprites/sakura_face_ab_gag_heave.png")
	for z in ["solar", "liver", "stomach", "lower"]:
		for f in ["f1", "f2"]:
			var k := "%s_%s" % [z, f]
			ab_textures[k] = load("res://assets/sprites/sakura_torso_%s.png" % k)
	ab_textures["navel_f1"] = ab_textures.get("solar_f1")
	ab_textures["navel_f2"] = load("res://assets/sprites/sakura_torso_navel_f2.png")
	ab_textures["spleen_f1"] = ab_textures.get("stomach_f1")
	ab_textures["spleen_f2"] = load("res://assets/sprites/sakura_torso_spleen_f2.png")
	ab_textures["oblique_f1"] = ab_textures.get("lower_f1")
	ab_textures["oblique_f2"] = load("res://assets/sprites/sakura_torso_oblique_f2.png")
	for ck in ["sternum", "chest_r", "chest_l"]:
		ab_textures[ck] = load("res://assets/sprites/sakura_torso_%s.png" % ck)
	for hk in ["head_up", "head_turn_left", "head_turn_right"]:
		head_angle_textures[hk] = load("res://assets/sprites/sakura_%s.png" % hk)
	for ck in ["chest_sternum", "chest_r", "chest_l"]:
		chest_textures[ck] = load("res://assets/sprites/sakura_%s.png" % ck)

func _build_mesh() -> void:
	mesh_poly = Polygon2D.new()
	mesh_poly.name = "Live2DBodyMesh"
	mesh_poly.texture = tex_body
	add_child(mesh_poly)

	var sh: Shader = load("res://shaders/live2d_body_dent.gdshader")
	if sh != null:
		shader_mat = ShaderMaterial.new()
		shader_mat.shader = sh
		shader_mat.set_shader_parameter("body_aspect", BODY_ASPECT)
		shader_mat.set_shader_parameter("phys_field", _phys_tex)
		shader_mat.set_shader_parameter("phys_active", 1.0)
		if face_textures.has("winded"):
			shader_mat.set_shader_parameter("face_tex", face_textures["winded"])
		if ab_textures.has("solar_f1"):
			shader_mat.set_shader_parameter("ab_tex", ab_textures["solar_f1"])
		if head_angle_textures.has("head_up"):
			shader_mat.set_shader_parameter("head_angle_tex", head_angle_textures["head_up"])
		if chest_textures.has("chest_sternum"):
			shader_mat.set_shader_parameter("chest_tex", chest_textures["chest_sternum"])
		mesh_poly.material = shader_mat

	var tex_size := tex_body.get_size() if tex_body != null else Vector2(864.0, 1152.0)
	var uvs_px := PackedVector2Array()
	_base_uvs.clear()
	_verts.clear()

	for y in range(GY + 1):
		var v := float(y) / float(GY)
		for x in range(GX + 1):
			var u := float(x) / float(GX)
			_base_uvs.append(Vector2(u, v))
			uvs_px.append(Vector2(u * tex_size.x, v * tex_size.y))
			_verts.append(Vector2((u - 0.5) * BODY_W, (v - 0.5) * BODY_H))

	var polys: Array = []
	for y in range(GY):
		for x in range(GX):
			var i0 := y * (GX + 1) + x
			var i1 := i0 + 1
			var i2 := i0 + (GX + 1)
			var i3 := i2 + 1
			polys.append(PackedInt32Array([i0, i1, i2]))
			polys.append(PackedInt32Array([i1, i3, i2]))

	mesh_poly.polygon = _verts
	mesh_poly.uv = uvs_px
	mesh_poly.polygons = polys

func set_face_overlay(face_key: String, blend: float) -> void:
	face_blend = clampf(blend, 0.0, 1.0)
	if shader_mat != null:
		if face_textures.has(face_key) and face_textures[face_key] != null:
			shader_mat.set_shader_parameter("face_tex", face_textures[face_key])
		shader_mat.set_shader_parameter("face_blend", face_blend)

func trigger_ab_manga_anim(zone_key: String, is_heavy: bool = false, start_at_f2: bool = false) -> void:
	if not (zone_key in ["solar", "liver", "stomach", "lower"]):
		return
	ab_anim_zone = zone_key
	ab_anim_timer = 0.0
	ab_anim_blend = 1.0
	if start_at_f2:
		ab_anim_frame = "f2"
		ab_anim_f1_dur = 0.0
		ab_anim_f2_dur = 1.05
	else:
		ab_anim_frame = "f1"
		ab_anim_f1_dur = 0.30 if is_heavy else 0.22
		ab_anim_f2_dur = 0.85 if is_heavy else 0.58
	_sync_shader_uniforms()

func trigger_head_angle(angle_key: String, dur: float = 0.48) -> void:
	if angle_key == "" or not head_angle_textures.has(angle_key):
		head_angle_name = ""
		head_angle_blend = 0.0
		return
	head_angle_name = angle_key
	head_angle_timer = 0.0
	head_angle_dur = dur
	head_angle_blend = 1.0
	_sync_shader_uniforms()

func trigger_chest_anim(chest_key: String, dur: float = 0.42, impulse: float = 0.0) -> void:
	if chest_key != "" and chest_textures.has(chest_key):
		chest_anim_name = chest_key
		chest_anim_timer = 0.0
		chest_anim_dur = dur
		chest_anim_blend = 1.0
	if chest_key == "chest_r":
		chest_rv += impulse
	elif chest_key == "chest_l":
		chest_lv += impulse
	_sync_shader_uniforms()

func clear_dents() -> void:
	active_dents.clear()
	flush_marks.clear()
	_pending_contractions.clear()
	ab_anim_zone = ""
	ab_anim_frame = "f1"
	ab_anim_timer = 0.0
	ab_anim_blend = 0.0
	head_angle_name = ""
	head_angle_timer = 0.0
	head_angle_blend = 0.0
	chest_anim_name = ""
	chest_anim_timer = 0.0
	chest_anim_blend = 0.0
	chest_r = 0.0; chest_rv = 0.0; chest_l = 0.0; chest_lv = 0.0
	if phys != null:
		phys.reset()
	impact_tint = 0.0
	_sync_shader_uniforms()

func screen_to_uv(global_pt: Vector2) -> Vector2:
	var lp := to_local(global_pt)
	var u := clampf(lp.x / BODY_W + 0.5, 0.05, 0.95)
	var v := clampf(lp.y / BODY_H + 0.5, 0.05, 0.95)
	return Vector2(u, v)

func queue_abdominal_contraction(center: float, right_flank: float, left_flank: float, pitch: float, p_tilt: float, delay_s: float = 0.07, hold_s: float = 0.42) -> void:
	_pending_contractions.append({
		"timer": delay_s,
		"center": center,
		"right": right_flank,
		"left": left_flank,
		"pitch": pitch,
		"pelvis": p_tilt,
		"hold": hold_s,
	})

func apply_dent(global_hit_pos: Vector2, is_heavy: bool, punch_dir_global: Vector2 = Vector2.ZERO, softness: float = 1.15) -> void:
	var uv := screen_to_uv(global_hit_pos)
	var dir := punch_dir_global.normalized() if punch_dir_global.length_squared() > 0.01 else Vector2(0.5 - uv.x, -0.35).normalized()
	var is_ab := 1.0 if (uv.y > V_RIB_BOTTOM - 0.04 and uv.y < V_PELVIS_TOP + 0.04) else 0.0

	# Inject REAL 3D momentum impulse into the 13x9 SoftBodyPhysics mass-spring grid!
	if phys != null and is_ab > 0.5:
		phys.apply_abdominal_impulse(uv, dir, is_heavy, softness)

	active_dents.append({
		"u": uv.x,
		"v": uv.y,
		"r": (0.175 if is_heavy else 0.128) * clampf(softness, 0.65, 1.35),
		"strength": (1.45 if is_heavy else 0.98) * clampf(softness, 0.65, 1.35),
		"px_depth": (44.0 if is_heavy else 26.0) * softness,
		"dir_x": dir.x,
		"dir_y": dir.y,
		"is_ab": is_ab,
		"time": 0.0,
		"dur": 0.82 if is_heavy else 0.54,
	})
	if active_dents.size() > 4:
		active_dents.pop_front()

	flush_marks.append({
		"u": uv.x,
		"v": uv.y,
		"r": 0.155 if is_heavy else 0.112,
		"alpha": 0.90 if is_heavy else 0.60,
		"age": 0.0,
	})
	if flush_marks.size() > 4:
		flush_marks.pop_front()

	impact_tint = 0.88 if is_heavy else 0.48
	_sync_shader_uniforms()

func get_max_dent_depth() -> float:
	var best := 0.0
	for d in active_dents:
		best = maxf(best, absf(_dent_env(d)) * float(d["px_depth"]))
	if phys != null:
		best = maxf(best, phys.get_max_depth_z() * 32.0)
	return best

func get_ribcage_drop_px() -> float:
	return phys.rib_drop if phys != null else 0.0

func _dent_env(d: Dictionary) -> float:
	var t := float(d["time"])
	var dur := float(d["dur"])
	if t >= dur:
		return 0.0
	if t < 0.06:
		return sin((t / 0.06) * PI * 0.5)
	if t < 0.16:
		return 1.0 # Brief plush pillow pocket hold
	var u := (t - 0.16) / maxf(dur - 0.16, 0.01)
	# Smooth overdamped viscoelastic pillow puff-back (zero water-bag oscillation!)
	return clampf(pow(1.0 - u, 1.65) * exp(-u * 1.15), 0.0, 1.0)

func deform_uv_to_local(u: float, v: float) -> Vector2:
	var x := (u - 0.5) * BODY_W
	var y := (v - 0.5) * BODY_H

	var rib_drop := phys.rib_drop if phys != null else 0.0
	var rib_pitch := phys.rib_pitch if phys != null else 0.0
	var rib_roll := clampf(torso_rot + (phys.rib_roll if phys != null else 0.0), -0.24, 0.24)
	var pel_tilt := phys.pel_tilt if phys != null else 0.0
	var lumbar_pivot := Vector2(0.0, (0.76 - 0.5) * BODY_H)

	var rib_edge_v := SoftBodyPhysics.costal_arch_v(u)

	# === ZONE C: RIGID PELVIS (v >= 0.855) ===
	if v >= V_PELVIS_TOP:
		var pel_u := 1.0 - smoothstep(V_PELVIS_TOP, 0.96, v)
		y -= pel_tilt * 11.0 * pel_u
		x *= (1.0 - pel_tilt * 0.048 * pel_u)
	# === ZONE B: ELASTIC SKIN + SOFT ABDOMEN BELOW REAL BONY COSTAL ARCH ===
	elif v > rib_edge_v:
		var s := clampf((V_PELVIS_TOP - v) / maxf(V_PELVIS_TOP - rib_edge_v, 0.02), 0.0, 1.0)
		var local_drop := rib_drop * s
		var pel_pull := pel_tilt * 11.0 * (1.0 - s)
		y += local_drop - pel_pull

		# Sample real simulated 3D soft-body displacement (keep outer waist silhouette intact; focus on Z-sink!)
		if phys != null:
			var disp := phys.sample_displacement(u, v)
			var inner_mask := sin(clampf((u - 0.26) / 0.48, 0.0, 1.0) * PI) # Outer waist contour stays taut, inner skin stretches into pocket!
			x += disp.x * (0.28 + 0.72 * inner_mask)
			y += disp.y * (0.28 + 0.72 * inner_mask)

		var rel := Vector2(x - lumbar_pivot.x, y - lumbar_pivot.y).rotated(rib_roll * smoothstep(0.0, 1.0, s))
		x = lumbar_pivot.x + rel.x
		y = lumbar_pivot.y + rel.y
	# === ZONE A: REAL RIGID BONY RIBCAGE + 100% RIGID SKULL + 2-LINK TWINTAILS ===
	else:
		var w_head_rigid := 1.0 - smoothstep(0.445, 0.505, v)
		var w_chest_only := 1.0 - w_head_rigid
		var is_ab_bow := ab_anim_zone != "" and ab_anim_zone not in ["sternum", "chest_r", "chest_l"]
		var bow_amt := clampf((ab_anim_blend * (1.0 if ab_anim_frame == "f2" else 0.42)) if is_ab_bow else maxf(0.0, rib_drop / 48.0), 0.0, 1.15)
		var u_scale := 1.0 + bow_amt * 0.115
		var rib_cy := (0.56 - 0.5) * BODY_H
		x *= u_scale
		y = rib_cy + (y - rib_cy) * u_scale + bow_amt * 18.0 * w_head_rigid
		if v > 0.47:
			var bw := sin(clampf((v - 0.47) / maxf(rib_edge_v - 0.47, 0.05), 0.0, 1.0) * PI) * w_chest_only
			x *= (1.0 + (breath_exp - 0.5) * 0.032 * bw)
			y -= breath_exp * 4.5 * bw

		# 100% Proportions-Preserved Upper Body (ZERO squashing! Forward lean uses redrawn chest-and-above art!)
		y += clampf(rib_drop * 0.5, -6.0, 16.0)

		var head_swap_active := head_angle_blend if head_angle_name != "" else 0.0
		var hair_keep := 1.0 - head_swap_active * 0.78
		# REAL 2-Link Spring-Damper Twintail Hair Physics (driven by head acceleration!)
		if v < 0.48 and phys != null and hair_keep > 0.05:
			var tip_w := smoothstep(0.14, 0.46, v)
			var r_side := 1.0 - smoothstep(0.12, 0.31, u)
			var l_side := smoothstep(0.69, 0.88, u)
			if r_side > 0.01:
				var ang_r := lerpf(phys.hair_r_ang1, phys.hair_r_ang2, tip_w) * r_side * hair_keep
				var piv_r := Vector2((0.32 - 0.5) * BODY_W, (0.16 - 0.5) * BODY_H + rib_drop)
				var rr := Vector2(x - piv_r.x, y - piv_r.y).rotated(ang_r)
				x = piv_r.x + rr.x; y = piv_r.y + rr.y
			elif l_side > 0.01:
				var ang_l := lerpf(phys.hair_l_ang1, phys.hair_l_ang2, tip_w) * l_side * hair_keep
				var piv_l := Vector2((0.68 - 0.5) * BODY_W, (0.16 - 0.5) * BODY_H + rib_drop)
				var rl := Vector2(x - piv_l.x, y - piv_l.y).rotated(ang_l)
				x = piv_l.x + rl.x; y = piv_l.y + rl.y

		var head_w := w_head_rigid
		if head_w > 0.001:
			var nx := (0.48 - 0.5) * BODY_W
			var ny := (0.465 - 0.5) * BODY_H + rib_drop
			var proc_head_rot_keep := 1.0 - head_swap_active * 0.82
			var proc_head_dip_keep := 1.0 - head_swap_active * 0.15
			var rel_h := Vector2(x - nx, y - ny).rotated(head_rot * proc_head_rot_keep * head_w)
			x = nx + rel_h.x
			y = ny + rel_h.y + head_dip * proc_head_dip_keep * head_w

		var rel_r := Vector2(x - lumbar_pivot.x, y - lumbar_pivot.y).rotated(rib_roll)
		x = lumbar_pivot.x + rel_r.x
		y = lumbar_pivot.y + rel_r.y

	# Elastic skin membrane pulling tautly inward toward the sunken fist (NO lateral waist flattening, ZERO ribcage bone dent!)
	var below_rib_w := smoothstep(rib_edge_v - 0.012, rib_edge_v + 0.018, v) * (1.0 - smoothstep(V_PELVIS_TOP - 0.01, V_PELVIS_TOP + 0.03, v))
	var inner_w := sin(clampf((u - 0.26) / 0.48, 0.0, 1.0) * PI)
	var zone_softness := below_rib_w * (0.18 + 0.82 * inner_w)
	for d in active_dents:
		var env := _dent_env(d)
		if absf(env) < 0.005:
			continue
		var du := (u - float(d["u"])) * BODY_ASPECT
		var dv := v - float(d["v"])
		var aniso_dist := sqrt((du / 1.22) * (du / 1.22) + (dv / 0.86) * (dv / 0.86))
		var r := float(d["r"])
		var px_depth := float(d["px_depth"]) * env * zone_softness
		if aniso_dist < r and px_depth > 0.01:
			var w := pow(cos((aniso_dist / r) * PI * 0.5), 1.45)
			# Pull elastic skin INWARD toward the buried fist center (deep pocket tension, NOT sideways squishing!)
			var rx := -(du / maxf(aniso_dist, 0.001)) * px_depth * 0.48 * w
			var ry := -(dv / maxf(aniso_dist, 0.001)) * px_depth * 0.48 * w
			x += float(d["dir_x"]) * px_depth * 0.18 * w + rx
			y += float(d["dir_y"]) * px_depth * 0.18 * w + ry

	return Vector2(x, y)

func update_mesh() -> void:
	if mesh_poly == null or _base_uvs.is_empty():
		return
	for i in range(_base_uvs.size()):
		var uv := _base_uvs[i]
		_verts[i] = deform_uv_to_local(uv.x, uv.y)
	mesh_poly.polygon = _verts
	_sync_shader_uniforms()

func set_face_physiology(pallor: float, flush: float, tremor: Vector2) -> void:
	if shader_mat == null:
		return
	shader_mat.set_shader_parameter("face_pallor", clampf(pallor, 0.0, 1.0))
	shader_mat.set_shader_parameter("face_flush", clampf(flush, 0.0, 1.0))
	shader_mat.set_shader_parameter("face_tremor", tremor)

func _sync_shader_uniforms() -> void:
	if shader_mat == null:
		return
	if phys != null and _phys_img != null and _phys_tex != null:
		phys.write_heightfield_rgba(_phys_img)
		_phys_tex.update(_phys_img)
		shader_mat.set_shader_parameter("phys_field", _phys_tex)
		shader_mat.set_shader_parameter("phys_active", 1.0)
	shader_mat.set_shader_parameter("impact_tint", impact_tint)
	if ab_anim_zone != "":
		var ab_key := "%s_%s" % [ab_anim_zone, ab_anim_frame]
		if ab_textures.has(ab_key) and ab_textures[ab_key] != null:
			shader_mat.set_shader_parameter("ab_tex", ab_textures[ab_key])
		shader_mat.set_shader_parameter("ab_blend", ab_anim_blend)
	else:
		shader_mat.set_shader_parameter("ab_blend", 0.0)
	if head_angle_name != "" and head_angle_textures.has(head_angle_name) and head_angle_textures[head_angle_name] != null:
		shader_mat.set_shader_parameter("head_angle_tex", head_angle_textures[head_angle_name])
		shader_mat.set_shader_parameter("head_angle_rect", Vector4(0.0, 0.0, 1.0, 800.0 / 1152.0) if head_angle_name.begins_with("lean_") else Vector4(32.0 / 864.0, 20.0 / 1152.0, 800.0 / 864.0, 540.0 / 1152.0))
		shader_mat.set_shader_parameter("head_angle_blend", head_angle_blend)
	else:
		shader_mat.set_shader_parameter("head_angle_blend", 0.0)
	if chest_anim_name != "" and chest_textures.has(chest_anim_name) and chest_textures[chest_anim_name] != null:
		shader_mat.set_shader_parameter("chest_tex", chest_textures[chest_anim_name])
		shader_mat.set_shader_parameter("chest_blend", chest_anim_blend)
	else:
		shader_mat.set_shader_parameter("chest_blend", 0.0)
	var brace := clampf(maxf(phys.muscle_center_drive, maxf(phys.muscle_right_drive, phys.muscle_left_drive)) if phys != null else 0.0, 0.0, 1.2)
	shader_mat.set_shader_parameter("ab_brace", brace)
	shader_mat.set_shader_parameter("costal_relief", clampf((phys.rib_drop / 32.0) + (phys.rib_pitch * 0.55) if phys != null else 0.0, 0.0, 1.2))
	for i in range(4):
		var key := "dent%d" % i
		var mkey := "dent_meta%d" % i
		if i < active_dents.size():
			var d := active_dents[i]
			var age_n := clampf(float(d["time"]) / maxf(float(d["dur"]), 0.01), 0.0, 1.0)
			shader_mat.set_shader_parameter(key, Vector4(float(d["u"]), float(d["v"]), float(d["r"]), _dent_env(d) * float(d["strength"])))
			shader_mat.set_shader_parameter(mkey, Vector4(float(d["dir_x"]), float(d["dir_y"]), age_n, float(d["is_ab"])))
		else:
			shader_mat.set_shader_parameter(key, Vector4.ZERO)
			shader_mat.set_shader_parameter(mkey, Vector4.ZERO)
	var ages := Vector4(1.0, 1.0, 1.0, 1.0)
	for i in range(4):
		var fkey := "flush%d" % i
		if i < flush_marks.size():
			var fm := flush_marks[i]
			shader_mat.set_shader_parameter(fkey, Vector4(float(fm["u"]), float(fm["v"]), float(fm["r"]), float(fm["alpha"])))
			if i == 0: ages.x = float(fm["age"])
			elif i == 1: ages.y = float(fm["age"])
			elif i == 2: ages.z = float(fm["age"])
			elif i == 3: ages.w = float(fm["age"])
		else:
			shader_mat.set_shader_parameter(fkey, Vector4.ZERO)
	shader_mat.set_shader_parameter("flush_ages", ages)

func _process(delta: float) -> void:
	anim_time += delta
	if impact_tint > 0.0:
		impact_tint = maxf(0.0, impact_tint - delta * 4.0)

	if ab_anim_zone != "":
		ab_anim_timer += delta
		if ab_anim_frame == "f1":
			ab_anim_blend = 1.0
			if ab_anim_timer >= ab_anim_f1_dur:
				ab_anim_frame = "f2"
				ab_anim_timer = 0.0
		else:
			var hold_t := ab_anim_f2_dur * 0.62
			if ab_anim_timer <= hold_t:
				ab_anim_blend = 1.0
			else:
				var fade_t := (ab_anim_timer - hold_t) / maxf(0.05, ab_anim_f2_dur - hold_t)
				ab_anim_blend = maxf(0.0, 1.0 - fade_t)
				if fade_t >= 1.0:
					ab_anim_zone = ""
					ab_anim_blend = 0.0
	if head_angle_name != "":
		head_angle_timer += delta
		if head_angle_timer >= head_angle_dur:
			head_angle_name = ""
			head_angle_blend = 0.0
		else:
			head_angle_blend = 1.0
	if chest_anim_name != "":
		chest_anim_timer += delta
		var ch_hold := chest_anim_dur * 0.58
		if chest_anim_timer <= ch_hold:
			chest_anim_blend = 1.0
		else:
			var ch_ft := (chest_anim_timer - ch_hold) / maxf(0.05, chest_anim_dur - ch_hold)
			chest_anim_blend = maxf(0.0, 1.0 - ch_ft)
			if ch_ft >= 1.0:
				chest_anim_name = ""
				chest_anim_blend = 0.0
	var sdt := minf(delta, 0.033)
	chest_rv += (-260.0 * chest_r - 14.0 * chest_rv) * sdt
	chest_r = clampf(chest_r + chest_rv * sdt, -1.0, 1.4)
	chest_lv += (-260.0 * chest_l - 14.0 * chest_lv) * sdt
	chest_l = clampf(chest_l + chest_lv * sdt, -1.0, 1.4)

	for i in range(_pending_contractions.size() - 1, -1, -1):
		_pending_contractions[i]["timer"] = float(_pending_contractions[i]["timer"]) - delta
		if float(_pending_contractions[i]["timer"]) <= 0.0:
			var pc := _pending_contractions[i]
			if phys != null:
				phys.apply_muscle_reflex(float(pc["center"]), float(pc["right"]), float(pc["left"]), float(pc["pitch"]), float(pc["pelvis"]), float(pc["hold"]))
			_pending_contractions.remove_at(i)

	if phys != null:
		var head_local := Vector2(sin(head_rot) * 45.0, phys.rib_drop + head_dip)
		phys.step(delta, head_local)

	for i in range(active_dents.size() - 1, -1, -1):
		active_dents[i]["time"] = float(active_dents[i]["time"]) + delta
		if float(active_dents[i]["time"]) >= float(active_dents[i]["dur"]):
			active_dents.remove_at(i)
	for i in range(flush_marks.size() - 1, -1, -1):
		flush_marks[i]["age"] = float(flush_marks[i]["age"]) + delta
		flush_marks[i]["alpha"] = float(flush_marks[i]["alpha"]) - delta * 0.11
		if float(flush_marks[i]["alpha"]) <= 0.01:
			flush_marks.remove_at(i)
	update_mesh()
