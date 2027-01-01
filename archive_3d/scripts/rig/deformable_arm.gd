class_name DeformableArm
extends Node2D

## Shoulder-pinned Live2D mesh limb (enforces RIGGING_RULES.md Rule 1 & Rule 2).
## Shoulder/armpit vertices (pin_w = 1.0) stay 100% welded to the torso shoulder socket,
## while elbow & glove vertices (pin_w = 0.0) smoothly rotate, bend inward to guard,
## and foreshorten forward on punches — making limb detachment mathematically impossible.

const GX := 10
const GY := 14

@export var is_lead_arm: bool = false
var sprite_w: float = 217.0
var sprite_h: float = 378.0
var shoulder_uv: Vector2 = Vector2(0.82, 0.48)
var glove_uv: Vector2 = Vector2(0.48, 0.24)
var pin_radius: float = 0.42

var mesh_poly: Polygon2D
var _base_uvs: PackedVector2Array = PackedVector2Array()
var _pin_weights: PackedFloat32Array = PackedFloat32Array()
var _verts: PackedVector2Array = PackedVector2Array()

# Live pose parameters (strictly clamped by Anatomical Constraints)
var shoulder_anchor: Vector2 = Vector2.ZERO
var clavicle_shift: Vector2 = Vector2.ZERO # Hard-clamped <= 10px
var arm_rot: float = 0.0                   # Hard-clamped [-0.42, +0.42] rad
var glove_pull: Vector2 = Vector2.ZERO     # Hard-clamped <= 48px (smoothly absorbed by mesh!)
var glove_scale: float = 1.0               # Hard-clamped [0.92, 1.38] (applied ONLY to glove end!)
var impact_tint: float = 0.0

func setup(tex: Texture2D, display_w: float, display_h: float, sh_uv: Vector2, gl_uv: Vector2, p_rad: float) -> void:
	sprite_w = display_w
	sprite_h = display_h
	shoulder_uv = sh_uv
	glove_uv = gl_uv
	pin_radius = p_rad

	if mesh_poly == null:
		mesh_poly = Polygon2D.new()
		mesh_poly.name = "ArmMesh"
		add_child(mesh_poly)
	mesh_poly.texture = tex

	var tex_size := tex.get_size() if tex != null else Vector2(display_w, display_h)
	var uvs_px := PackedVector2Array()
	_base_uvs.clear()
	_pin_weights.clear()
	_verts.clear()

	for y in range(GY + 1):
		var v := float(y) / float(GY)
		for x in range(GX + 1):
			var u := float(x) / float(GX)
			_base_uvs.append(Vector2(u, v))
			uvs_px.append(Vector2(u * tex_size.x, v * tex_size.y))
			_verts.append(Vector2.ZERO)
			var dist := Vector2(u, v).distance_to(shoulder_uv)
			# Smooth weight: 1.0 welded at shoulder socket -> 0.0 free at elbow/glove
			var pw := 1.0 - smoothstep(0.10, pin_radius, dist)
			_pin_weights.append(pw)

	var polys: Array = []
	for y in range(GY):
		for x in range(GX):
			var i0 := y * (GX + 1) + x
			var i1 := i0 + 1
			var i2 := i0 + (GX + 1)
			var i3 := i2 + 1
			polys.append(PackedInt32Array([i0, i1, i2]))
			polys.append(PackedInt32Array([i1, i3, i2]))

	mesh_poly.uv = uvs_px
	mesh_poly.polygons = polys
	update_arm_mesh()

func get_clamped_clavicle_shift() -> Vector2:
	if clavicle_shift.length() > 10.0:
		return clavicle_shift.normalized() * 10.0
	return clavicle_shift

func get_socket_position() -> Vector2:
	return shoulder_anchor + get_clamped_clavicle_shift()

func deform_uv_to_local(u: float, v: float) -> Vector2:
	var socket := get_socket_position()
	var dist := Vector2(u, v).distance_to(shoulder_uv)
	var pin_w := 1.0 - smoothstep(0.10, pin_radius, dist)
	var flex_w := 1.0 - pin_w

	var clamped_rot := clampf(arm_rot, -0.42, 0.42)
	var clamped_pull := glove_pull if glove_pull.length() <= 48.0 else glove_pull.normalized() * 48.0
	var clamped_scale := clampf(glove_scale, 0.92, 1.38)

	# Local vector from shoulder socket
	var rel := Vector2((u - shoulder_uv.x) * sprite_w, (v - shoulder_uv.y) * sprite_h)
	# Scale ONLY toward the glove/forearm end (shoulder stays 1.0 welded!)
	var sc := lerpf(1.0, clamped_scale, flex_w)
	rel *= sc
	# Rotate smoothly around shoulder socket (0 at shoulder, full arm_rot at elbow/glove)
	rel = rel.rotated(clamped_rot * flex_w)
	# Smooth bend/pull toward guard target (0 at shoulder, full at glove!)
	rel += clamped_pull * (flex_w * flex_w)
	return socket + rel

func get_glove_local_position() -> Vector2:
	return deform_uv_to_local(glove_uv.x, glove_uv.y)

func trigger_impact() -> void:
	impact_tint = 0.85

func update_arm_mesh() -> void:
	if mesh_poly == null or _base_uvs.is_empty():
		return
	for i in range(_base_uvs.size()):
		var uv := _base_uvs[i]
		_verts[i] = deform_uv_to_local(uv.x, uv.y)
	mesh_poly.polygon = _verts
	mesh_poly.modulate = Color.WHITE.lerp(Color(1.0, 0.78, 0.80), impact_tint)

func _process(delta: float) -> void:
	if impact_tint > 0.0:
		impact_tint = maxf(0.0, impact_tint - delta * 4.5)
	update_arm_mesh()
