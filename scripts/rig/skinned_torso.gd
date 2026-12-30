class_name SkinnedTorso
extends Node2D

## Single seamless anatomical 2D torso mesh driven by multi-segment spine bones.
## Eliminates blocky segmented seams between chest, upper abdomen, lower abdomen, and flanks
## while supporting real-time soft-body indentation, rim bulge, overhead-spotlight concave craters,
## warped linea alba / rib arch / navel, and persistent skin flush across the entire torso.

const SKIN := Color(1.0, 0.87, 0.80)
const SKIN_SHADOW := Color(0.88, 0.68, 0.62, 0.72)
const SKIN_DEEP_SHADOW := Color(0.76, 0.52, 0.48, 0.55)
const SKIN_LINE := Color(0.72, 0.48, 0.45, 0.72)
const OUTLINE := Color(0.22, 0.12, 0.16)
const TOP_MAIN := Color(0.15, 0.20, 0.37)
const TOP_SHADOW := Color(0.09, 0.12, 0.25, 0.78)
const TOP_TRIM := Color(0.98, 0.78, 0.26)
const SHORTS_MAIN := Color(0.14, 0.18, 0.34)
const SHORTS_SHADOW := Color(0.08, 0.11, 0.22, 0.75)

# Spine bone transform parameters updated every frame by BishoujoRig
var spine_pelvis_rot: float = 0.0
var spine_lower_rot: float = 0.0
var spine_upper_rot: float = 0.0
var spine_chest_rot: float = 0.0
var lower_squash: float = 1.0
var upper_squash: float = 1.0
var chest_y_off: float = 0.0
var breath_exp: float = 0.5
var flank_r_crunch: float = 0.0
var flank_l_crunch: float = 0.0
var stance_yaw: float = 0.24 # 3/4 bladed orthodox boxing turn (right side slightly back, left side slightly forward)

# Soft-body impact dents in torso local space
var active_dents: Array[Dictionary] = []
var flush_marks: Array[Dictionary] = []
var impact_tint: float = 0.0

# Anatomical cross-section profile from hips (y=+76) up to shoulders/trapezius (y=-124)
# Each slice: [y, right_x (screen-left, rear side), left_x (screen-right, lead side), segment_t (0=pelvis..1=chest)]
const SLICES: Array = [
	[76.0,  -52.0,  56.0, 0.00], # Upper thigh/shorts hem
	[56.0,  -50.0,  54.0, 0.05], # Lower hip
	[36.0,  -46.0,  50.0, 0.12], # Iliac crest / shorts waistband
	[18.0,  -41.0,  45.0, 0.22], # Lower abdomen curve
	[0.0,   -37.0,  41.0, 0.34], # Navel / natural waist
	[-18.0, -35.0,  39.0, 0.48], # Slender waist / liver & spleen flank hollow
	[-36.0, -39.0,  43.0, 0.62], # Lower ribcage / solar plexus
	[-54.0, -44.0,  48.0, 0.76], # Under-bust / sports top band
	[-74.0, -48.0,  52.0, 0.88], # Mid chest / bust contour
	[-96.0, -47.0,  51.0, 0.95], # Upper chest / armpit taper
	[-114.0,-42.0,  44.0, 1.00], # Shoulder slope / collarbone
	[-124.0,-15.0,  15.0, 1.00], # Neck base
]

func clear_dents() -> void:
	active_dents.clear()
	flush_marks.clear()
	impact_tint = 0.0
	queue_redraw()

func apply_dent(global_hit_pos: Vector2, is_heavy: bool, punch_dir_global: Vector2 = Vector2.ZERO, softness: float = 1.2) -> void:
	var local_pos := to_local(global_hit_pos)
	local_pos.x = clampf(local_pos.x, -48.0, 52.0)
	local_pos.y = clampf(local_pos.y, -110.0, 65.0)

	var inward_dir := (Vector2(2.0, -18.0) - local_pos)
	if inward_dir.length_squared() < 4.0:
		inward_dir = Vector2(0.0, -1.0)
	else:
		inward_dir = inward_dir.normalized()

	if punch_dir_global.length_squared() > 0.01:
		var ldir := (to_local(global_hit_pos + punch_dir_global * 20.0) - to_local(global_hit_pos)).normalized()
		inward_dir = (inward_dir * 0.55 + ldir * 0.45).normalized()

	var radius := (32.0 if is_heavy else 22.0) * lerpf(0.75, 1.15, clampf(softness, 0.2, 1.3))
	var depth := (17.5 if is_heavy else 10.5) * softness
	var dur := 0.60 if is_heavy else 0.40

	active_dents.append({
		"pos": local_pos,
		"dir": inward_dir,
		"radius": radius,
		"depth": depth,
		"time": 0.0,
		"duration": dur,
	})
	if active_dents.size() > 6:
		active_dents.pop_front()

	flush_marks.append({
		"pos": local_pos,
		"radius": radius * 0.90,
		"alpha": 0.58 if is_heavy else 0.36,
	})
	if flush_marks.size() > 7:
		flush_marks.pop_front()

	impact_tint = 0.75 if is_heavy else 0.42
	queue_redraw()

func get_max_dent_depth() -> float:
	var best := 0.0
	for d in active_dents:
		best = maxf(best, absf(_dent_envelope(d)) * float(d["depth"]))
	return best

func _dent_envelope(d: Dictionary) -> float:
	var t := float(d["time"])
	var dur := float(d["duration"])
	if t >= dur:
		return 0.0
	if t < 0.055:
		return sin((t / 0.055) * PI * 0.5)
	var u := (t - 0.055) / maxf(dur - 0.055, 0.01)
	var decay := exp(-u * 3.2) * (1.0 - u)
	var wobble := 1.0 + sin(u * PI * 2.5) * 0.16 * (1.0 - u)
	return clampf(decay * wobble, -0.15, 1.0)

func _skin_point(base_pt: Vector2) -> Vector2:
	# Smooth linear-blend spine skinning from hips (y=+76) to shoulders (y=-124)
	var t := clampf((76.0 - base_pt.y) / 200.0, 0.0, 1.0)
	var y := base_pt.y
	var x := base_pt.x

	# Apply abdominal vertical squash (jackknife fold / lower gut cave)
	if y < 30.0 and y > -55.0:
		var ab_u := clampf((30.0 - y) / 85.0, 0.0, 1.0)
		var sq := lerpf(lower_squash, upper_squash, ab_u)
		y = 30.0 - (30.0 - y) * sq
	elif y <= -55.0:
		var ab_loss := 85.0 * (1.0 - (lower_squash + upper_squash) * 0.5)
		y += ab_loss + chest_y_off

	# Ribcage breathing expansion (subtle natural chest/rib movement)
	if y < -18.0 and y > -106.0:
		var b_w := sin(clampf((-18.0 - y) / 88.0, 0.0, 1.0) * PI)
		x *= (1.0 + (breath_exp - 0.5) * 0.065 * b_w)
		y -= breath_exp * 3.8 * b_w

	# Flank crunch on Liver (screen-left, x < 0) or Spleen (screen-right, x > 0)
	if y > -52.0 and y < 22.0:
		var f_w := sin(clampf((22.0 - y) / 74.0, 0.0, 1.0) * PI)
		if x < 0.0 and flank_r_crunch > 0.0:
			x += flank_r_crunch * 15.0 * f_w
			y += flank_r_crunch * 8.0 * f_w
		elif x > 0.0 and flank_l_crunch > 0.0:
			x -= flank_l_crunch * 15.0 * f_w
			y += flank_l_crunch * 8.0 * f_w

	# Cumulative spine bend rotation around pelvis pivot (0, 36)
	var rot := spine_pelvis_rot + spine_lower_rot * smoothstep(0.05, 0.45, t) \
		+ spine_upper_rot * smoothstep(0.30, 0.78, t) \
		+ spine_chest_rot * smoothstep(0.60, 1.0, t)
	var pivot := Vector2(0.0, 36.0)
	var rel := Vector2(x, y) - pivot
	var p := pivot + rel.rotated(rot)

	# Apply active soft-body impact indentations + volume-preserving rim bulge!
	if not active_dents.is_empty():
		var off := Vector2.ZERO
		for d in active_dents:
			var env := _dent_envelope(d)
			if absf(env) < 0.005:
				continue
			var c: Vector2 = d["pos"]
			var dir: Vector2 = d["dir"]
			var r: float = float(d["radius"])
			var depth: float = float(d["depth"]) * env
			var to_p := p - c
			var dist := to_p.length()
			if dist < r:
				var w := pow(cos((dist / r) * PI * 0.5), 1.55)
				var radial := -to_p.normalized() * (depth * 0.34 * w) if dist > 0.5 else Vector2.ZERO
				off += dir * (depth * w) + radial
			elif dist < r * 1.85:
				var rim_u := (dist - r) / (r * 0.85)
				var bulge := sin(rim_u * PI) * 0.28 * depth
				off += to_p.normalized() * bulge
		p += off
	return p

func get_skinned_anchor(base_pt: Vector2) -> Vector2:
	return _skin_point(base_pt)

func _build_perimeter() -> PackedVector2Array:
	var pts := PackedVector2Array()
	# Left edge going up (opponent's right side = screen left)
	for i in range(SLICES.size()):
		var s: Array = SLICES[i]
		pts.append(_skin_point(Vector2(float(s[1]), float(s[0]))))
	# Right edge going down (opponent's left side = screen right)
	for i in range(SLICES.size() - 1, -1, -1):
		var s: Array = SLICES[i]
		pts.append(_skin_point(Vector2(float(s[2]), float(s[0]))))
	return pts

func _skin_poly(raw: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for pt in raw:
		out.append(_skin_point(pt))
	return out

func _process(delta: float) -> void:
	var dirty := false
	if impact_tint > 0.0:
		impact_tint = maxf(0.0, impact_tint - delta * 4.0)
		dirty = true
	for i in range(active_dents.size() - 1, -1, -1):
		active_dents[i]["time"] = float(active_dents[i]["time"]) + delta
		dirty = true
		if float(active_dents[i]["time"]) >= float(active_dents[i]["duration"]):
			active_dents.remove_at(i)
	for i in range(flush_marks.size() - 1, -1, -1):
		flush_marks[i]["alpha"] = float(flush_marks[i]["alpha"]) - delta * 0.10
		dirty = true
		if float(flush_marks[i]["alpha"]) <= 0.01:
			flush_marks.remove_at(i)
	if dirty:
		queue_redraw()

func _draw() -> void:
	var body_poly := _build_perimeter()
	if body_poly.size() < 4:
		return

	# 1. Seamless Continuous Skin Base
	var base_skin := SKIN.lerp(Color(1.0, 0.56, 0.56), impact_tint * 0.28)
	draw_colored_polygon(body_poly, base_skin)

	# 2. 3/4 Bladed Stance Directional Cel-Shading (rear/right side in soft warm shadow)
	var shadow_strip := _skin_poly([
		Vector2(-52, 76), Vector2(-24, 76), Vector2(-20, 36), Vector2(-17, 0),
		Vector2(-16, -18), Vector2(-20, -45), Vector2(-24, -74), Vector2(-22, -114),
		Vector2(-42, -114), Vector2(-47, -96), Vector2(-48, -74), Vector2(-44, -54),
		Vector2(-39, -36), Vector2(-35, -18), Vector2(-37, 0), Vector2(-41, 18),
		Vector2(-46, 36), Vector2(-50, 56)
	])
	draw_colored_polygon(shadow_strip, SKIN_SHADOW)

	# Under-bust & lower-rib soft shadow
	var under_bust := _skin_poly([
		Vector2(-42, -52), Vector2(-12, -46), Vector2(18, -46), Vector2(46, -52),
		Vector2(43, -40), Vector2(16, -37), Vector2(-12, -37), Vector2(-38, -41)
	])
	draw_colored_polygon(under_bust, Color(0.88, 0.67, 0.61, 0.45))

	# 3. Persistent Warm Skin Flush Marks
	for fm in flush_marks:
		var fpos := _skin_point(fm["pos"])
		var frad: float = float(fm["radius"])
		var fa: float = float(fm["alpha"])
		draw_circle(fpos, frad, Color(0.95, 0.34, 0.42, fa * 0.35))
		draw_circle(fpos, frad * 0.56, Color(0.92, 0.25, 0.35, fa * 0.40))

	# 4. Subtle Sculpted Anime Abdominal Anatomy (shifted slightly right for 3/4 stance!)
	var mid_x := 6.0 # 3/4 perspective centerline offset
	# Linea alba (upper abdomen midline)
	draw_polyline(_skin_poly([
		Vector2(mid_x, -44), Vector2(mid_x - 0.5, -24), Vector2(mid_x - 1.0, -6)
	]), Color(0.82, 0.60, 0.55, 0.52), 1.6, true)
	# Costal rib arch
	draw_polyline(_skin_poly([
		Vector2(-24, -34), Vector2(-10, -41), Vector2(mid_x, -38), Vector2(22, -41), Vector2(34, -33)
	]), Color(0.82, 0.60, 0.55, 0.55), 1.5, true)
	# Sculpted vertical oblique lines (ab definition)
	draw_polyline(_skin_poly([
		Vector2(-21, -28), Vector2(-19, -8), Vector2(-16, 12)
	]), Color(0.84, 0.63, 0.58, 0.46), 1.5, true)
	draw_polyline(_skin_poly([
		Vector2(27, -28), Vector2(25, -8), Vector2(22, 12)
	]), Color(0.84, 0.63, 0.58, 0.42), 1.4, true)
	# Cute recessed navel (warps right into lower-gut dent!)
	draw_polyline(_skin_poly([
		Vector2(mid_x - 3.0, 2.0), Vector2(mid_x - 0.5, 7.5), Vector2(mid_x + 2.5, 2.0)
	]), SKIN_LINE, 2.0, true)
	# Collarbones
	draw_polyline(_skin_poly([Vector2(-32, -104), Vector2(-7, -99)]), SKIN_LINE, 1.6, true)
	draw_polyline(_skin_poly([Vector2(34, -104), Vector2(11, -99)]), SKIN_LINE, 1.6, true)

	# 5. Z-Depth Concave Crater Shading & Anime Stress Wrinkles (for Abdomen & Flank hits!)
	for d in active_dents:
		var env := _dent_envelope(d)
		if env <= 0.04:
			continue
		var cpos: Vector2 = d["pos"]
		var r: float = float(d["radius"]) * lerpf(0.85, 1.10, env)
		draw_circle(cpos, r * 0.96, Color(0.68, 0.39, 0.37, 0.30 * env))
		draw_circle(cpos + Vector2(0, -r * 0.14), r * 0.64, Color(0.45, 0.21, 0.23, 0.48 * env))
		draw_circle(cpos + Vector2(0, -r * 0.20), r * 0.36, Color(0.30, 0.12, 0.16, 0.56 * env))
		# Overhead spotlight top-wall shadow + lower-lip catchlight
		draw_arc(cpos, r * 0.78, PI * 1.12, PI * 1.88, 14, Color(0.38, 0.16, 0.20, 0.65 * env), 3.6 * env, true)
		draw_arc(cpos + Vector2(0, r * 0.08), r * 0.84, PI * 0.15, PI * 0.85, 14, Color(1.0, 0.95, 0.90, 0.68 * env), 2.8 * env, true)
		var ink_w := Color(OUTLINE.r, OUTLINE.g, OUTLINE.b, 0.72 * env)
		for k in range(5):
			var ang := float(k) * (TAU / 5.0) + 0.35
			draw_line(cpos + Vector2(cos(ang), sin(ang)) * (r * 0.54), cpos + Vector2(cos(ang), sin(ang)) * (r * 1.06), ink_w, 1.6, true)

	# 6. Fitted Sports Boxing Crop Top (skinned right over the same continuous torso!)
	var top_poly := _skin_poly([
		Vector2(-45, -96), Vector2(-34, -113), Vector2(-21, -114), Vector2(-13, -88),
		Vector2(mid_x, -84), Vector2(21, -88), Vector2(27, -114), Vector2(39, -113),
		Vector2(49, -96), Vector2(52, -74), Vector2(48, -52), Vector2(mid_x, -48),
		Vector2(-44, -52), Vector2(-48, -74)
	])
	draw_colored_polygon(top_poly, TOP_MAIN)
	var top_band := _skin_poly([
		Vector2(-45, -59), Vector2(mid_x, -55), Vector2(49, -59),
		Vector2(48, -51), Vector2(mid_x, -47), Vector2(-44, -51)
	])
	draw_colored_polygon(top_band, TOP_TRIM)
	var top_outline := top_poly.duplicate()
	top_outline.append(top_poly[0])
	draw_polyline(top_outline, OUTLINE, 2.2, true)

	# 7. Boxing Shorts & Gold Waistband (at bottom of close-up frame, skinned seamlessly!)
	var shorts_poly := _skin_poly([
		Vector2(-46, 26), Vector2(mid_x, 31), Vector2(50, 26),
		Vector2(54, 56), Vector2(56, 78), Vector2(-52, 78), Vector2(-50, 56)
	])
	draw_colored_polygon(shorts_poly, SHORTS_MAIN)
	var waist_band := _skin_poly([
		Vector2(-46, 26), Vector2(mid_x, 31), Vector2(50, 26),
		Vector2(51, 39), Vector2(mid_x, 44), Vector2(-47, 39)
	])
	draw_colored_polygon(waist_band, TOP_TRIM)
	draw_polyline(_skin_poly([Vector2(-46, 26), Vector2(mid_x, 31), Vector2(50, 26)]), OUTLINE, 2.2, true)

	# 8. Crisp Continuous Outer Ink Silhouette (NO seams between upper/lower/side abdomen!)
	var closed := body_poly.duplicate()
	closed.append(body_poly[0])
	draw_polyline(closed, OUTLINE, 2.5, true)
