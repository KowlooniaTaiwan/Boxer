class_name SkinnedTorso
extends Node2D

## Live2D-grade high-density triangulated Polygon2D mesh driven by anime artwork (sakura_body.png),
## multi-region skeletal spine/head/hair deformation, real-time soft-body vertex indentation,
## volume-preserving rim bulge, 3D overhead-spotlight concave crater lighting, and seamless
## facial expression blending.

const GX := 28
const GY := 38
const BODY_W := 540.0
const BODY_H := 720.0
const BODY_ASPECT := BODY_W / BODY_H

var mesh_poly: Polygon2D
var shader_mat: ShaderMaterial

var tex_body: Texture2D
var face_textures: Dictionary = {}

# Live2D skeletal pose parameters driven by BishoujoRig
var torso_rot: float = 0.0
var head_rot: float = 0.0
var head_dip: float = 0.0
var ab_crunch: float = 0.0
var flank_r: float = 0.0
var flank_l: float = 0.0
var breath_exp: float = 0.5
var anim_time: float = 0.0

var face_blend: float = 0.0
var impact_tint: float = 0.0

# Active soft-body impact dents in normalized UV space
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
	impact_tint = 0.0
	_sync_shader_uniforms()

func screen_to_uv(global_pt: Vector2) -> Vector2:
	var lp := to_local(global_pt)
	var u := clampf(lp.x / BODY_W + 0.5, 0.05, 0.95)
	var v := clampf(lp.y / BODY_H + 0.5, 0.05, 0.95)
	return Vector2(u, v)

func apply_dent(global_hit_pos: Vector2, is_heavy: bool, punch_dir_global: Vector2 = Vector2.ZERO, softness: float = 1.15) -> void:
	var uv := screen_to_uv(global_hit_pos)
	var dir := punch_dir_global.normalized() if punch_dir_global.length_squared() > 0.01 else Vector2(0.5 - uv.x, -0.35).normalized()

	active_dents.append({
		"u": uv.x,
		"v": uv.y,
		"r": (0.125 if is_heavy else 0.090) * clampf(softness, 0.6, 1.3),
		"strength": (1.15 if is_heavy else 0.75) * clampf(softness, 0.6, 1.3),
		"px_depth": (28.0 if is_heavy else 16.5) * softness,
		"dir_x": dir.x,
		"dir_y": dir.y,
		"time": 0.0,
		"dur": 0.68 if is_heavy else 0.44,
	})
	if active_dents.size() > 4:
		active_dents.pop_front()

	flush_marks.append({
		"u": uv.x,
		"v": uv.y,
		"r": 0.115 if is_heavy else 0.082,
		"alpha": 0.85 if is_heavy else 0.55,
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

	# 1. Natural breathing ribcage expansion
	if v > 0.42 and v < 0.84:
		var bw := sin(clampf((v - 0.42) / 0.42, 0.0, 1.0) * PI)
		x += x * (breath_exp - 0.5) * 0.036 * bw
		y -= breath_exp * 6.0 * bw

	# 2. Solar Plexus jackknife fold compression
	if absf(ab_crunch) > 0.005:
		var upper_w := 1.0 - smoothstep(0.55, 0.86, v)
		y += ab_crunch * 44.0 * upper_w
		var mid_w := sin(clampf((v - 0.58) / 0.30, 0.0, 1.0) * PI)
		x += (-x) * ab_crunch * 0.06 * mid_w

	# 3. Liver / Spleen flank side crunch
	if v > 0.52 and v < 0.88:
		var fw := sin(clampf((v - 0.52) / 0.36, 0.0, 1.0) * PI)
		if flank_r > 0.01 and u < 0.55:
			var sw := 1.0 - smoothstep(0.28, 0.55, u)
			x += flank_r * 26.0 * fw * sw
			y += flank_r * 18.0 * fw * sw
		if flank_l > 0.01 and u > 0.45:
			var sw := smoothstep(0.45, 0.72, u)
			x -= flank_l * 26.0 * fw * sw
			y += flank_l * 18.0 * fw * sw

	# 4. Twin-tail hair lively sway
	if v < 0.48:
		var hw := 1.0 - smoothstep(0.10, 0.48, v)
		var side_w := maxf(1.0 - smoothstep(0.14, 0.32, u), smoothstep(0.68, 0.86, u))
		x += sin(anim_time * 4.2 + v * 5.0) * 6.0 * hw * side_w
		y += cos(anim_time * 3.8 + u * 6.0) * 4.0 * hw * side_w

	# 5. Head rotation & dip around neck pivot
	var head_w := 1.0 - smoothstep(0.36, 0.48, v)
	if head_w > 0.001:
		var nx := (0.48 - 0.5) * BODY_W
		var ny := (0.43 - 0.5) * BODY_H
		var rel := Vector2(x - nx, y - ny).rotated(head_rot * head_w)
		x = nx + rel.x
		y = ny + rel.y + head_dip * head_w

	# 6. Spine torso tilt around hip pivot
	var torso_w := 1.0 - smoothstep(0.74, 0.96, v)
	if absf(torso_rot) > 0.001 and torso_w > 0.001:
		var px := 0.0
		var py := (0.92 - 0.5) * BODY_H
		var rel := Vector2(x - px, y - py).rotated(torso_rot * torso_w)
		x = px + rel.x
		y = py + rel.y

	# 7. Real-time soft-body impact indentation + volume-preserving rim bulge
	for d in active_dents:
		var env := _dent_env(d)
		if absf(env) < 0.005:
			continue
		var du := (u - float(d["u"])) * BODY_ASPECT
		var dv := v - float(d["v"])
		var dist := sqrt(du * du + dv * dv)
		var r := float(d["r"])
		var px_depth := float(d["px_depth"]) * env
		if dist < r:
			var w := pow(cos((dist / r) * PI * 0.5), 1.5)
			var rx := -(du / dist) * px_depth * 0.38 * w if dist > 0.001 else 0.0
			var ry := -(dv / dist) * px_depth * 0.38 * w if dist > 0.001 else 0.0
			x += float(d["dir_x"]) * px_depth * w + rx
			y += float(d["dir_y"]) * px_depth * w + ry
		elif dist < r * 1.75:
			var rim_u := (dist - r) / (r * 0.75)
			var bulge := sin(rim_u * PI) * 0.30 * px_depth
			x += (du / dist) * bulge
			y += (dv / dist) * bulge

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
	for i in range(4):
		var key := "dent%d" % i
		if i < active_dents.size():
			var d := active_dents[i]
			shader_mat.set_shader_parameter(key, Vector4(float(d["u"]), float(d["v"]), float(d["r"]), _dent_env(d) * float(d["strength"])))
		else:
			shader_mat.set_shader_parameter(key, Vector4.ZERO)
	for i in range(4):
		var fkey := "flush%d" % i
		if i < flush_marks.size():
			var fm := flush_marks[i]
			shader_mat.set_shader_parameter(fkey, Vector4(float(fm["u"]), float(fm["v"]), float(fm["r"]), float(fm["alpha"])))
		else:
			shader_mat.set_shader_parameter(fkey, Vector4.ZERO)

func _process(delta: float) -> void:
	anim_time += delta
	if impact_tint > 0.0:
		impact_tint = maxf(0.0, impact_tint - delta * 4.0)
	for i in range(active_dents.size() - 1, -1, -1):
		active_dents[i]["time"] = float(active_dents[i]["time"]) + delta
		if float(active_dents[i]["time"]) >= float(active_dents[i]["dur"]):
			active_dents.remove_at(i)
	for i in range(flush_marks.size() - 1, -1, -1):
		flush_marks[i]["alpha"] = float(flush_marks[i]["alpha"]) - delta * 0.11
		if float(flush_marks[i]["alpha"]) <= 0.01:
			flush_marks.remove_at(i)
	update_mesh()
