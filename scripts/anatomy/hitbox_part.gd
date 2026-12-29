class_name HitboxPart
extends Area2D

@export var zone_id: BodyZone.ZoneId = BodyZone.ZoneId.UPPER_ABDOMEN
@export var hit_priority: int = 50
@export var ellipse_radii: Vector2 = Vector2(28.0, 22.0)
@export var active: bool = true

var debug_visible: bool = false:
	set(value):
		debug_visible = value
		queue_redraw()

var _flash_timer: float = 0.0
var _hovered: bool = false

func _ready() -> void:
	input_pickable = false
	monitoring = false
	monitorable = true
	_ensure_collision_shape()

func _ensure_collision_shape() -> void:
	if get_node_or_null("CollisionShape2D") != null:
		return
	var shape_node := CollisionShape2D.new()
	shape_node.name = "CollisionShape2D"
	var capsule := CapsuleShape2D.new()
	capsule.radius = minf(ellipse_radii.x, ellipse_radii.y)
	capsule.height = maxf(ellipse_radii.x, ellipse_radii.y) * 2.0
	shape_node.shape = capsule
	if ellipse_radii.x > ellipse_radii.y:
		shape_node.rotation = PI * 0.5
	add_child(shape_node)

func _process(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		queue_redraw()

func trigger_hit_flash() -> void:
	_flash_timer = 0.22
	queue_redraw()

func set_hovered(val: bool) -> void:
	if _hovered != val:
		_hovered = val
		if debug_visible:
			queue_redraw()

func contains_global_point(global_pt: Vector2) -> bool:
	if not active or not is_visible_in_tree():
		return false
	var local_pt := to_local(global_pt)
	var rx := maxf(ellipse_radii.x, 1.0)
	var ry := maxf(ellipse_radii.y, 1.0)
	var nx := local_pt.x / rx
	var ny := local_pt.y / ry
	return (nx * nx + ny * ny) <= 1.0

func _draw() -> void:
	if not debug_visible and _flash_timer <= 0.0:
		return
	var info := BodyZone.get_info(zone_id)
	var base_color: Color = info["color"]
	var pts := PackedVector2Array()
	var segs := 20
	for i in range(segs):
		var a := TAU * float(i) / float(segs)
		pts.append(Vector2(cos(a) * ellipse_radii.x, sin(a) * ellipse_radii.y))

	if debug_visible:
		var fill := Color(base_color.r, base_color.g, base_color.b, 0.38 if _hovered else 0.22)
		draw_colored_polygon(pts, fill)
		var outline := pts.duplicate()
		outline.append(pts[0])
		draw_polyline(outline, Color(base_color.r, base_color.g, base_color.b, 0.95 if _hovered else 0.65), 2.0)

	if _flash_timer > 0.0:
		var alpha := (_flash_timer / 0.22) * 0.65
		draw_colored_polygon(pts, Color(1.0, 1.0, 1.0, alpha))
