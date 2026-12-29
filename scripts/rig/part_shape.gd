class_name PartShape
extends Node2D

## Crisp cel-shaded 2D anime body-part renderer with base polygon, shadow band, highlight, and ink outline.

@export var polygon: PackedVector2Array = PackedVector2Array()
@export var fill_color: Color = Color(1.0, 0.87, 0.80)
@export var outline_color: Color = Color(0.22, 0.12, 0.16)
@export var outline_width: float = 2.6
@export var shadow_polygon: PackedVector2Array = PackedVector2Array()
@export var shadow_color: Color = Color(0.90, 0.72, 0.66, 0.65)
@export var highlight_polygon: PackedVector2Array = PackedVector2Array()
@export var highlight_color: Color = Color(1.0, 0.96, 0.93, 0.55)
@export var accent_polygon: PackedVector2Array = PackedVector2Array()
@export var accent_color: Color = Color(0.95, 0.25, 0.42)

var impact_tint: float = 0.0:
	set(value):
		impact_tint = clampf(value, 0.0, 1.0)
		queue_redraw()

func _draw() -> void:
	if polygon.size() < 3:
		return

	var base := fill_color.lerp(Color(1.0, 0.45, 0.45), impact_tint * 0.65)
	draw_colored_polygon(polygon, base)

	if shadow_polygon.size() >= 3:
		draw_colored_polygon(shadow_polygon, shadow_color)

	if accent_polygon.size() >= 3:
		draw_colored_polygon(accent_polygon, accent_color)

	if highlight_polygon.size() >= 3:
		draw_colored_polygon(highlight_polygon, highlight_color)

	if outline_width > 0.0:
		var closed := polygon.duplicate()
		closed.append(polygon[0])
		draw_polyline(closed, outline_color, outline_width, true)
