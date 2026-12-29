class_name ImpactVFXLayer
extends Node2D

## Foreground VFX layer (z_index = 55) rendering starbursts, concave impact rings,
## and radial sweat-droplet spray directly over the opponent's skin.

var _sparks: Array[Dictionary] = []
var _sweat: Array[Dictionary] = []

func _ready() -> void:
	z_index = 55

func clear_all() -> void:
	_sparks.clear()
	_sweat.clear()
	queue_redraw()

func spawn_spark(pos: Vector2, color: Color, scale_mult: float) -> void:
	_sparks.append({
		"pos": pos,
		"color": color,
		"scale": scale_mult,
		"life": 0.24,
		"max_life": 0.24,
	})
	queue_redraw()

func spawn_sweat_burst(pos: Vector2, count: int) -> void:
	for i in range(count):
		var ang := randf_range(-PI * 0.92, -PI * 0.08) + randf_range(-0.4, 0.4)
		var spd := randf_range(160.0, 420.0)
		_sweat.append({
			"pos": pos + Vector2(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0)),
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"radius": randf_range(2.2, 4.4),
			"life": randf_range(0.32, 0.58),
			"max_life": 0.58,
		})
	queue_redraw()

func _process(delta: float) -> void:
	var dirty := false
	for i in range(_sparks.size() - 1, -1, -1):
		_sparks[i]["life"] = float(_sparks[i]["life"]) - delta
		dirty = true
		if float(_sparks[i]["life"]) <= 0.0:
			_sparks.remove_at(i)

	for i in range(_sweat.size() - 1, -1, -1):
		var s := _sweat[i]
		s["life"] = float(s["life"]) - delta
		var vel: Vector2 = s["vel"]
		vel.y += 780.0 * delta # gravity arc on sweat droplets
		s["vel"] = vel
		s["pos"] = Vector2(s["pos"]) + vel * delta
		dirty = true
		if float(s["life"]) <= 0.0:
			_sweat.remove_at(i)

	if dirty:
		queue_redraw()

func _draw() -> void:
	# Expanding shockwave ring + starburst
	for sp in _sparks:
		var ratio := clampf(float(sp["life"]) / float(sp["max_life"]), 0.0, 1.0)
		var r := (24.0 + (1.0 - ratio) * 44.0) * float(sp["scale"])
		var col: Color = sp["color"]
		var pos: Vector2 = sp["pos"]
		draw_arc(pos, r * 0.95, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, ratio * 0.85), 3.0 * ratio, true)
		var pts := PackedVector2Array()
		for i in range(12):
			var a := float(i) * (TAU / 12.0)
			var rad := r if (i % 2 == 0) else r * 0.34
			pts.append(pos + Vector2(cos(a) * rad, sin(a) * rad))
		draw_colored_polygon(pts, Color(col.r, col.g, col.b, ratio * 0.82))

	# Flying anime sweat droplets
	for s in _sweat:
		var ratio := clampf(float(s["life"]) / float(s["max_life"]), 0.0, 1.0)
		var pos: Vector2 = s["pos"]
		var vel: Vector2 = s["vel"]
		var tail := pos - vel.normalized() * minf(vel.length() * 0.032, 14.0)
		var col := Color(0.76, 0.93, 1.0, ratio * 0.92)
		draw_line(tail, pos, col, float(s["radius"]) * 1.15, true)
		draw_circle(pos, float(s["radius"]) * 0.85, Color(1.0, 1.0, 1.0, ratio * 0.95))
