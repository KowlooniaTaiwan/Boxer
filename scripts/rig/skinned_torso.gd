class_name SkinnedTorso
extends Node2D

## Live2D-grade 3-Zone Biomechanical Torso Mesh (enforces RIGGING_RULES.md Rule 5):
##   Zone A (v <= 0.695): RIGID RIBCAGE (preserves bony cage shape; pitches, rolls & drops ONLY via abdominal contraction!)
##   Zone B (0.695 < v < 0.855): SOFT ABDOMINAL CAVITY (no ribcage, lumbar spine only — absorbs impact craters & contracts!)
##   Zone C (v >= 0.855): RIGID PELVIS (anchored to stance; responds via posterior pelvic tilt, NOT fake whole-body drop!)
## Implements Two-Phase Inertial Coupling:
##   Phase 1 (0..0.07s): Soft abdomen caves in deeply while ribcage & pelvis hold still by inertia.
##   Phase 2 (0.07s+):   Abdominal muscles contract, pulling the rigid ribcage & pelvis together around the lumbar spine!

const GX := 28
const GY := 38
const BODY_W := 540.0
const BODY_H := 720.0
const BODY_ASPECT := BODY_W / BODY_H

const V_RIB_BOTTOM := 0.695    # Costal arch (bottom of rigid ribcage)
const V_PELVIS_TOP := 0.855    # Top of pelvis / boxing shorts gold waistband

var mesh_poly: Polygon2D
var shader_mat: ShaderMaterial

var tex_body: Texture2D
var face_textures: Dictionary = {}

# Pose inputs from BishoujoRig
var torso_rot: float = 0.0
var head_rot: float = 0.0
var head_dip: float = 0.0
var breath_exp: float = 0.5
var anim_time: float = 0.0

# 3-Zone Biomechanical Contraction State (smoothly driven by Phase-2 delayed muscle contraction!)
var ab_contract_center: float = 0.0
var ab_contract_right: float = 0.0  # Liver side (screen-left, u < 0.5)
var ab_contract_left: float = 0.0   # Spleen side (screen-right, u > 0.5)
var ribcage_pitch: float = 0.0      # Forward pitch of rigid ribcage around lumbar spine
var pelvis_tilt: float = 0.0        # Posterior pelvic tilt (waistband curls inward/upward)

# Target contraction values (updated after 0.07s inertial delay!)
var _tgt_contract_center: float = 0.0
var _tgt_contract_right: float = 0.0
var _tgt_contract_left: float = 0.0
var _tgt_ribcage_pitch: float = 0.0
var _tgt_pelvis_tilt: float = 0.0
var _contraction_hold_timer: float = 0.0

# Phase-1 -> Phase-2 delayed inertial triggers: [{ "timer": float, "center": float, "right": float, "left": float, "pitch": float, "pelvis": float, "hold": float }]
var _pending_contractions: Array[Dictionary] = []

var face_blend: float = 0.0
var impact_tint: float = 0.0

var active_dents: Array[Dictionary] = []
var flush_marks: Array[Dictionary] = []

var _base_uvs: PackedVector2Array = PackedVector2Array()
var _verts: PackedVector2Array = PackedVector2Array()

func _ready() -> void:
	_load_textures()
	_build_mesh()

func _load_textures() -> void:
	tex_body = load("res://assets/sprites/sakura_body.png")
	face_textures["winded"] = load("res://assets/sprites/sakura_face_winded.png")
	face_textures["teary"] = load("res://assets/sprites/sakura_face_teary.png")
	face_textures["agony"] = load("res://assets/sprites/sakura_face_agony.png")
	face_textures["dizzy"] = load("res://assets/sprites/sakura_face_dizzy.png")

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
		if face_textures.has("winded"):
			shader_mat.set_shader_parameter("face_tex", face_textures["winded"])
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

func clear_dents() -> void:
	active_dents.clear()
	flush_marks.clear()
	_pending_contractions.clear()
	ab_contract_center = 0.0
	ab_contract_right = 0.0
	ab_contract_left = 0.0
	ribcage_pitch = 0.0
	pelvis_tilt = 0.0
	_tgt_contract_center = 0.0
	_tgt_contract_right = 0.0
	_tgt_contract_left = 0.0
	_tgt_ribcage_pitch = 0.0
	_tgt_pelvis_tilt = 0.0
	_contraction_hold_timer = 0.0
	impact_tint = 0.0
	_sync_shader_uniforms()

func screen_to_uv(global_pt: Vector2) -> Vector2:
	var lp := to_local(global_pt)
	var u := clampf(lp.x / BODY_W + 0.5, 0.05, 0.95)
	var v := clampf(lp.y / BODY_H + 0.5, 0.05, 0.95)
	return Vector2(u, v)

func queue_abdominal_contraction(center: float, right_flank: float, left_flank: float, pitch: float, p_tilt: float, delay_s: float = 0.07, hold_s: float = 0.42) -> void:
	# Phase 1 holds ribcage & pelvis steady for delay_s (0.07s) while soft belly absorbs impact!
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

	active_dents.append({
		"u": uv.x,
		"v": uv.y,
		"r": (0.125 if is_heavy else 0.092) * clampf(softness, 0.6, 1.3),
		"strength": (1.20 if is_heavy else 0.80) * clampf(softness, 0.6, 1.3),
		"px_depth": (29.5 if is_heavy else 18.0) * softness,
		"dir_x": dir.x,
		"dir_y": dir.y,
		"is_ab": is_ab,
		"time": 0.0,
		"dur": 0.70 if is_heavy else 0.46,
	})
	if active_dents.size() > 4:
		active_dents.pop_front()

	flush_marks.append({
		"u": uv.x,
		"v": uv.y,
		"r": 0.115 if is_heavy else 0.082,
		"alpha": 0.85 if is_heavy else 0.55,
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
	return best

func get_ribcage_drop_px() -> float:
	# Derived physically from how much the soft abdominal cavity contracted!
	return ab_contract_center * 32.0 + (ab_contract_right + ab_contract_left) * 14.0

func _dent_env(d: Dictionary) -> float:
	var t := float(d["time"])
	var dur := float(d["dur"])
	if t >= dur:
		return 0.0
	if t < 0.055:
		return sin((t / 0.055) * PI * 0.5)
	var u := (t - 0.055) / maxf(dur - 0.055, 0.01)
	return clampf(exp(-u * 2.9) * (1.0 - u) * (1.0 + sin(u * PI * 2.5) * 0.18 * (1.0 - u)), -0.14, 1.0)

func deform_uv_to_local(u: float, v: float) -> Vector2:
	var x := (u - 0.5) * BODY_W
	var y := (v - 0.5) * BODY_H

	var rib_drop := get_ribcage_drop_px()
	var rib_roll := clampf(torso_rot + (ab_contract_left - ab_contract_right) * 0.20, -0.24, 0.24)
	var lumbar_pivot := Vector2(0.0, (0.76 - 0.5) * BODY_H)

	# === ZONE C: RIGID PELVIS (v >= 0.855) ===
	if v >= V_PELVIS_TOP:
		var pel_u := 1.0 - smoothstep(V_PELVIS_TOP, 0.96, v)
		y -= pelvis_tilt * 11.0 * pel_u
		x *= (1.0 - pelvis_tilt * 0.048 * pel_u)
	# === ZONE B: SOFT ABDOMINAL CAVITY (0.695 < v < 0.855) ===
	elif v > V_RIB_BOTTOM:
		var s := clampf((V_PELVIS_TOP - v) / (V_PELVIS_TOP - V_RIB_BOTTOM), 0.0, 1.0)
		var right_w := 1.0 - smoothstep(0.32, 0.52, u)
		var left_w := smoothstep(0.48, 0.68, u)
		var center_w := 1.0 - maxf(right_w, left_w) * 0.5

		var local_drop := (ab_contract_center * 32.0 * center_w + ab_contract_right * 28.0 * right_w + ab_contract_left * 28.0 * left_w) * s
		var pel_pull := pelvis_tilt * 11.0 * (1.0 - s)
		y += local_drop - pel_pull

		var belly_mid := sin(s * PI)
		var total_c := clampf(ab_contract_center * 0.7 + ab_contract_right * right_w + ab_contract_left * left_w, 0.0, 1.2)
		x *= (1.0 - total_c * 0.068 * belly_mid)

		# Post-hit abdominal muscle spasm micro-tremor during contraction!
		if total_c > 0.15:
			var spasm := sin(anim_time * 44.0 + v * 28.0) * total_c * 2.2 * belly_mid
			x += spasm
			y += cos(anim_time * 38.0 + u * 22.0) * total_c * 1.4 * belly_mid

		var rel := Vector2(x - lumbar_pivot.x, y - lumbar_pivot.y).rotated(rib_roll * smoothstep(0.0, 1.0, s))
		x = lumbar_pivot.x + rel.x
		y = lumbar_pivot.y + rel.y
	# === ZONE A: RIGID RIBCAGE + HEAD + HAIR (v <= 0.695) ===
	else:
		if v > 0.44:
			var bw := sin(clampf((v - 0.44) / (V_RIB_BOTTOM - 0.44), 0.0, 1.0) * PI)
			x *= (1.0 + (breath_exp - 0.5) * 0.032 * bw)
			y -= breath_exp * 4.5 * bw

		var rib_center_y := (0.57 - 0.5) * BODY_H
		x *= (1.0 + ribcage_pitch * 0.042)
		y = rib_center_y + (y - rib_center_y) * (1.0 - ribcage_pitch * 0.055)
		y += rib_drop

		if v < 0.48:
			var hw := 1.0 - smoothstep(0.10, 0.48, v)
			var side_w := maxf(1.0 - smoothstep(0.14, 0.32, u), smoothstep(0.68, 0.86, u))
			x += sin(anim_time * 4.2 + v * 5.0) * 6.0 * hw * side_w
			y += cos(anim_time * 3.8 + u * 6.0) * 4.0 * hw * side_w

		var head_w := 1.0 - smoothstep(0.36, 0.48, v)
		if head_w > 0.001:
			var nx := (0.48 - 0.5) * BODY_W
			var ny := (0.43 - 0.5) * BODY_H + rib_drop
			var rel_h := Vector2(x - nx, y - ny).rotated(head_rot * head_w)
			x = nx + rel_h.x
			y = ny + rel_h.y + head_dip * head_w

		var rel_r := Vector2(x - lumbar_pivot.x, y - lumbar_pivot.y).rotated(rib_roll)
		x = lumbar_pivot.x + rel_r.x
		y = lumbar_pivot.y + rel_r.y

	# === SOFT-BODY ANISOTROPIC INDENTATION + CLOTHING-EDGE COUPLING (Crop-Top Hem & Gold Waistband!) ===
	var zone_softness := 1.0 if (v > V_RIB_BOTTOM - 0.01 and v < V_PELVIS_TOP + 0.01) else (
		0.58 if (v > V_RIB_BOTTOM - 0.045 and v < V_PELVIS_TOP + 0.045) else 0.34
	)
	for d in active_dents:
		var env := _dent_env(d)
		if absf(env) < 0.005:
			continue
		var du := (u - float(d["u"])) * BODY_ASPECT
		var dv := v - float(d["v"])
		# Anisotropic glove-shaped pocket (wider horizontally across knuckles!)
		var aniso_dist := sqrt((du / 1.22) * (du / 1.22) + (dv / 0.86) * (dv / 0.86))
		var r := float(d["r"])
		var px_depth := float(d["px_depth"]) * env * zone_softness
		if aniso_dist < r:
			var w := pow(cos((aniso_dist / r) * PI * 0.5), 1.5)
			var rx := -(du / maxf(aniso_dist, 0.001)) * px_depth * 0.40 * w
			var ry := -(dv / maxf(aniso_dist, 0.001)) * px_depth * 0.40 * w
			x += float(d["dir_x"]) * px_depth * w + rx
			y += float(d["dir_y"]) * px_depth * w + ry
		elif aniso_dist < r * 1.75:
			var rim_u := (aniso_dist - r) / (r * 0.75)
			var bulge := sin(rim_u * PI) * 0.34 * px_depth
			x += (du / maxf(aniso_dist, 0.001)) * bulge
			y += (dv / maxf(aniso_dist, 0.001)) * bulge

	return Vector2(x, y)

func update_mesh() -> void:
	if mesh_poly == null or _base_uvs.is_empty():
		return
	for i in range(_base_uvs.size()):
		var uv := _base_uvs[i]
		_verts[i] = deform_uv_to_local(uv.x, uv.y)
	mesh_poly.polygon = _verts
	_sync_shader_uniforms()

func _sync_shader_uniforms() -> void:
	if shader_mat == null:
		return
	shader_mat.set_shader_parameter("impact_tint", impact_tint)
	var brace := clampf(maxf(ab_contract_center, maxf(ab_contract_right, ab_contract_left)), 0.0, 1.2)
	shader_mat.set_shader_parameter("ab_brace", brace)
	shader_mat.set_shader_parameter("costal_relief", clampf(ab_contract_center + ribcage_pitch * 0.65, 0.0, 1.2))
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

	for i in range(_pending_contractions.size() - 1, -1, -1):
		_pending_contractions[i]["timer"] = float(_pending_contractions[i]["timer"]) - delta
		if float(_pending_contractions[i]["timer"]) <= 0.0:
			var pc := _pending_contractions[i]
			_tgt_contract_center = maxf(_tgt_contract_center, float(pc["center"]))
			_tgt_contract_right = maxf(_tgt_contract_right, float(pc["right"]))
			_tgt_contract_left = maxf(_tgt_contract_left, float(pc["left"]))
			_tgt_ribcage_pitch = float(pc["pitch"])
			_tgt_pelvis_tilt = maxf(_tgt_pelvis_tilt, float(pc["pelvis"]))
			_contraction_hold_timer = maxf(_contraction_hold_timer, float(pc["hold"]))
			_pending_contractions.remove_at(i)

	if _contraction_hold_timer > 0.0:
		_contraction_hold_timer -= delta
	else:
		_tgt_contract_center = 0.0
		_tgt_contract_right = 0.0
		_tgt_contract_left = 0.0
		_tgt_ribcage_pitch = 0.0
		_tgt_pelvis_tilt = 0.0

	var c_rate := clampf(delta * (18.0 if _contraction_hold_timer > 0.0 else 7.5), 0.0, 1.0)
	ab_contract_center = lerpf(ab_contract_center, _tgt_contract_center, c_rate)
	ab_contract_right = lerpf(ab_contract_right, _tgt_contract_right, c_rate)
	ab_contract_left = lerpf(ab_contract_left, _tgt_contract_left, c_rate)
	ribcage_pitch = lerpf(ribcage_pitch, _tgt_ribcage_pitch, c_rate)
	pelvis_tilt = lerpf(pelvis_tilt, _tgt_pelvis_tilt, c_rate)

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
