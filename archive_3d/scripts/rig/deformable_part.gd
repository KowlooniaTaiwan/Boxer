class_name DeformablePart
extends Node2D

## High-detail 2D soft-body anime body-part renderer with real-time impact indentation:
## 1. Subdivided smooth silhouette vertices that physically cave IN at impact + bulge OUT at rim
## 2. Damped spring-elastic flesh rebound
## 3. Z-depth concave shadow crater (overhead spotlight top-wall shadow + lower-lip highlight)
## 4. Anime ink compression wrinkle arcs radiating around the dent
## 5. Persistent warm skin flush marks that gradually fade over several seconds

@export var fill_color: Color = Color(1.0, 0.87, 0.80)
@export var outline_color: Color = Color(0.22, 0.12, 0.16)
@export var outline_width: float = 2.4
@export var shadow_color: Color = Color(0.90, 0.71, 0.64, 0.70)
@export var highlight_color: Color = Color(1.0, 0.96, 0.93, 0.52)
@export var accent_color: Color = Color(0.95, 0.25, 0.42)
@export var is_skin: bool = true
@export var softness: float = 1.0 # 1.0 = abdomen/flank, 0.55 = cheek/arm, 0.2 = glove/cloth

# Base geometry (high-resolution subdivided polygons)
var base_polygon: PackedVector2Array = PackedVector2Array()
var shadow_polygon: PackedVector2Array = PackedVector2Array()
var highlight_polygon: PackedVector2Array = PackedVector2Array()
var accent_polygon: PackedVector2Array = PackedVector2Array()
var detail_lines: Array[Dictionary] = [] # [{ "pts": PackedVector2Array, "color": Color, "width": float }]

# Active soft-body dents: [{ "pos": Vector2, "dir": Vector2, "radius": float, "depth": float, "time": float, "duration": float }]
var active_dents: Array[Dictionary] = []
# Persistent skin flush marks: [{ "pos": Vector2, "radius": float, "alpha": float }]
var flush_marks: Array[Dictionary] = []

var impact_tint: float = 0.0
var _centroid: Vector2 = Vector2.ZERO

static func subdivide_polygon(pts: PackedVector2Array, max_seg_len: float = 9.0) -> PackedVector2Array:
	if pts.size() < 3:
		return pts
	var out := PackedVector2Array()
	var n := pts.size()
	for i in range(n):
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var dist := a.distance_to(b)
		var steps := maxi(1, int(ceil(dist / max_seg_len)))
		for s in range(steps):
			out.append(a.lerp(b, float(s) / float(steps)))
	return out

func set_polygon_smooth(raw_poly: PackedVector2Array, seg_len: float = 9.0) -> void:
	base_polygon = subdivide_polygon(raw_poly, seg_len)
	_recompute_centroid()
	queue_redraw()

func add_detail_line(pts: PackedVector2Array, col: Color, width: float = 1.6) -> void:
	detail_lines.append({
		"pts": pts,
		"color": col,
		"width": width,
	})
	queue_redraw()

func _recompute_centroid() -> void:
	if base_polygon.is_empty():
		_centroid = Vector2.ZERO
		return
	var sum := Vector2.ZERO
	for p in base_polygon:
		sum += p
	_centroid = sum / float(base_polygon.size())

func apply_dent(global_hit_pos: Vector2, is_heavy: bool, punch_dir_global: Vector2 = Vector2.ZERO) -> void:
	var local_pos := to_local(global_hit_pos)
	# Clamp local dent center inside part's rough bounding box so edge clicks still dent visibly
	var bounds := _get_bounds()
	if bounds.size.x > 1.0 and bounds.size.y > 1.0:
		local_pos.x = clampf(local_pos.x, bounds.position.x, bounds.position.x + bounds.size.x)
		local_pos.y = clampf(local_pos.y, bounds.position.y, bounds.position.y + bounds.size.y)

	var inward_dir := (_centroid - local_pos)
	if inward_dir.length_squared() < 4.0:
		inward_dir = Vector2(0.0, -1.0)
	else:
		inward_dir = inward_dir.normalized()

	if punch_dir_global.length_squared() > 0.01:
		var local_punch := (to_local(global_hit_pos + punch_dir_global) - to_local(global_hit_pos)).normalized()
		inward_dir = (inward_dir * 0.65 + local_punch * 0.35).normalized()

	var radius := (30.0 if is_heavy else 21.0) * lerpf(0.65, 1.15, softness)
	var depth := (16.5 if is_heavy else 10.0) * softness
	var dur := 0.56 if is_heavy else 0.38

	active_dents.append({
		"pos": local_pos,
		"dir": inward_dir,
		"radius": radius,
		"depth": depth,
		"time": 0.0,
		"duration": dur,
	})
	if active_dents.size() > 5:
		active_dents.pop_front()

	if is_skin:
		flush_marks.append({
			"pos": local_pos,
			"radius": radius * 0.92,
			"alpha": 0.58 if is_heavy else 0.38,
		})
		if flush_marks.size() > 6:
			flush_marks.pop_front()

	impact_tint = 0.85 if is_heavy else 0.50
	queue_redraw()

func clear_dents() -> void:
	active_dents.clear()
	flush_marks.clear()
	impact_tint = 0.0
	queue_redraw()

func _get_bounds() -> Rect2:
	if base_polygon.is_empty():
		return Rect2()
	var min_v := base_polygon[0]
	var max_v := base_polygon[0]
	for p in base_polygon:
		min_v.x = minf(min_v.x, p.x)
		min_v.y = minf(min_v.y, p.y)
		max_v.x = maxf(max_v.x, p.x)
		max_v.y = maxf(max_v.y, p.y)
	return Rect2(min_v, max_v - min_v)

func _dent_envelope(d: Dictionary) -> float:
	var t := float(d["time"])
	var dur := float(d["duration"])
	if t >= dur:
		return 0.0
	# Rapid deep cave-in (0..0.055s), brief hold, then elastic soft-tissue damped rebound!
	if t < 0.055:
		return sin((t / 0.055) * PI * 0.5)
	var u := (t - 0.055) / maxf(dur - 0.055, 0.01)
	# Exponential decay with subtle fleshy wobble
	var decay := exp(-u * 3.4) * (1.0 - u)
	var wobble := 1.0 + sin(u * PI * 2.5) * 0.16 * (1.0 - u)
	return clampf(decay * wobble, -0.15, 1.0)

func _deform_point(p: Vector2) -> Vector2:
	if active_dents.is_empty():
		return p
	var offset := Vector2.ZERO
	for d in active_dents:
		var env := _dent_envelope(d)
		if absf(env) < 0.005:
			continue
		var center: Vector2 = d["pos"]
		var dir: Vector2 = d["dir"]
		var radius: float = float(d["radius"])
		var depth: float = float(d["depth"]) * env
		var to_p := p - center
		var dist := to_p.length()

		if dist < radius:
			# Core cave-in: pull vertex inward along impact direction & toward center!
			var w := pow(cos((dist / radius) * PI * 0.5), 1.6)
			var radial_pull := -to_p.normalized() * (depth * 0.35 * w) if dist > 0.5 else Vector2.ZERO
			offset += dir * (depth * w) + radial_pull
		elif dist < radius * 1.85:
			# Volume-preserving rim bulge: surrounding flesh pushes subtly outward!
			var rim_u := (dist - radius) / (radius * 0.85)
			var bulge_w := sin(rim_u * PI) * 0.28
			var out_dir := to_p.normalized()
			offset += out_dir * (depth * bulge_w)
	return p + offset

func _deform_poly(src: PackedVector2Array) -> PackedVector2Array:
	if active_dents.is_empty() or src.is_empty():
		return src
	var out := PackedVector2Array()
	out.resize(src.size())
	for i in range(src.size()):
		out[i] = _deform_point(src[i])
	return out

func get_max_dent_depth() -> float:
	var best := 0.0
	for d in active_dents:
		best = maxf(best, absf(_dent_envelope(d)) * float(d["depth"]))
	return best

func _process(delta: float) -> void:
	var dirty := false
	if impact_tint > 0.0:
		impact_tint = maxf(0.0, impact_tint - delta * 4.2)
		dirty = true

	for i in range(active_dents.size() - 1, -1, -1):
		active_dents[i]["time"] = float(active_dents[i]["time"]) + delta
		dirty = true
		if float(active_dents[i]["time"]) >= float(active_dents[i]["duration"]):
			active_dents.remove_at(i)

	for i in range(flush_marks.size() - 1, -1, -1):
		flush_marks[i]["alpha"] = float(flush_marks[i]["alpha"]) - delta * 0.12
		dirty = true
		if float(flush_marks[i]["alpha"]) <= 0.01:
			flush_marks.remove_at(i)

	if dirty:
		queue_redraw()

func _draw() -> void:
	if base_polygon.size() < 3:
		return

	var deformed := _deform_poly(base_polygon)
	var base := fill_color.lerp(Color(1.0, 0.56, 0.56), impact_tint * 0.45)
	draw_colored_polygon(deformed, base)

	if shadow_polygon.size() >= 3:
		draw_colored_polygon(_deform_poly(shadow_polygon), shadow_color)

	if accent_polygon.size() >= 3:
		draw_colored_polygon(_deform_poly(accent_polygon), accent_color)

	if highlight_polygon.size() >= 3:
		draw_colored_polygon(_deform_poly(highlight_polygon), highlight_color)

	# Persistent skin flush marks (warm reddening where punches landed)
	for fm in flush_marks:
		var fpos: Vector2 = _deform_point(fm["pos"])
		var frad: float = float(fm["radius"])
		var fa: float = float(fm["alpha"])
		draw_circle(fpos, frad, Color(0.96, 0.36, 0.42, fa * 0.38))
		draw_circle(fpos, frad * 0.58, Color(0.94, 0.28, 0.36, fa * 0.42))

	# Anatomical surface lines (navel, linea alba, rib arch, folds) warped by dents!
	for dl in detail_lines:
		var dpts := _deform_poly(dl["pts"])
		if dpts.size() >= 2:
			draw_polyline(dpts, dl["color"], float(dl["width"]), true)

	# Z-Depth Concave Crater Shading & Anime Stress Wrinkles (creates unmistakable 3D sink-in!)
	for d in active_dents:
		var env := _dent_envelope(d)
		if env <= 0.04:
			continue
		var cpos: Vector2 = d["pos"]
		var r: float = float(d["radius"]) * lerpf(0.85, 1.08, env)
		var deep_a := env * softness

		# 1. Outer soft concave slope shadow
		draw_circle(cpos, r * 0.95, Color(0.68, 0.40, 0.38, 0.28 * deep_a))
		# 2. Inner deep pit (offset slightly upward toward overhead light for realistic concave illusion!)
		draw_circle(cpos + Vector2(0, -r * 0.14), r * 0.64, Color(0.46, 0.22, 0.24, 0.44 * deep_a))
		# 3. Deepest core shadow right behind the fist
		draw_circle(cpos + Vector2(0, -r * 0.20), r * 0.36, Color(0.32, 0.13, 0.17, 0.52 * deep_a))
		# 4. Overhead spotlight top-wall shadow crescent
		draw_arc(cpos, r * 0.78, PI * 1.12, PI * 1.88, 14, Color(0.40, 0.18, 0.22, 0.58 * deep_a), 3.4 * env, true)
		# 5. Lower-lip specular rim highlight (light catching the bottom edge of the pit!)
		draw_arc(cpos + Vector2(0, r * 0.08), r * 0.84, PI * 0.15, PI * 0.85, 14, Color(1.0, 0.95, 0.90, 0.62 * deep_a), 2.8 * env, true)
		# 6. Anime sakuga skin-compression wrinkle lines radiating inward
		var ink_w := Color(outline_color.r, outline_color.g, outline_color.b, 0.68 * deep_a)
		for k in range(5):
			var ang := float(k) * (TAU / 5.0) + 0.35
			var p_in := cpos + Vector2(cos(ang), sin(ang)) * (r * 0.55)
			var p_out := cpos + Vector2(cos(ang), sin(ang)) * (r * 1.05)
			draw_line(p_in, p_out, ink_w, 1.5, true)

	# Crisp deformed ink silhouette outline
	if outline_width > 0.0:
		var closed := deformed.duplicate()
		closed.append(deformed[0])
		draw_polyline(closed, outline_color, outline_width, true)
