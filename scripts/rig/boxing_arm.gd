class_name BoxingArm
extends Node2D

## 2.5D foreshortened boxing arm renderer (Shoulder -> Elbow -> Wrist/Glove).
## Solves the 2D front-view boxing posture problem cleanly: elbows stay tucked tight
## against the ribs while forearms & upright gloves project toward/away from the camera
## with natural Z-foreshortening instead of awkward sideways chicken-wing FK angles.

const SKIN := Color(1.0, 0.87, 0.80)
const SKIN_SHADOW := Color(0.88, 0.68, 0.62, 0.72)
const OUTLINE := Color(0.22, 0.12, 0.16)
const GLOVE_MAIN := Color(0.86, 0.15, 0.23)
const GLOVE_SHADOW := Color(0.55, 0.08, 0.14, 0.75)
const GLOVE_HIGHLIGHT := Color(1.0, 0.62, 0.66, 0.62)
const TAPE_COLOR := Color(0.96, 0.96, 0.98)

@export var is_lead_arm: bool = false # false = rear right arm (screen-left), true = lead left arm (screen-right)

var shoulder_pos: Vector2 = Vector2.ZERO
var elbow_pos: Vector2 = Vector2(0, 62)
var glove_pos: Vector2 = Vector2(12, -10)
var glove_scale: float = 1.0
var impact_tint: float = 0.0

func _process(delta: float) -> void:
	if impact_tint > 0.0:
		impact_tint = maxf(0.0, impact_tint - delta * 4.5)
		queue_redraw()

func trigger_impact() -> void:
	impact_tint = 0.9
	queue_redraw()

func _draw() -> void:
	var side := 1.0 if is_lead_arm else -1.0

	# 1. Upper Arm (Shoulder -> Elbow) with smooth deltoid roundness & foreshortening
	_draw_tapered_limb(shoulder_pos, elbow_pos, 17.5, 13.5, SKIN, SKIN_SHADOW, side)

	# 2. Forearm (Elbow -> Wrist base just under the upright glove)
	var glove_dir := (glove_pos - elbow_pos)
	var wrist_pos := glove_pos - (glove_dir.normalized() * (16.0 * glove_scale) if glove_dir.length() > 4.0 else Vector2(0, -14))
	_draw_tapered_limb(elbow_pos, wrist_pos, 14.0, 11.5 * lerpf(1.0, glove_scale, 0.35), SKIN, SKIN_SHADOW, side)

	# 3. White Boxing Wrist Wrap (aligned cleanly to forearm axis)
	var fa_vec := wrist_pos - elbow_pos
	var fa_ang := fa_vec.angle() if fa_vec.length() > 2.0 else -PI * 0.5
	_draw_wrist_tape(wrist_pos, fa_ang, glove_scale)

	# 4. Upright Sculpted 3D Boxing Glove (thumb tucked inward toward face!)
	_draw_boxing_glove(glove_pos, glove_scale, side)

func _draw_tapered_limb(a: Vector2, b: Vector2, r_start: float, r_end: float, fill: Color, shade: Color, side: float) -> void:
	var v := b - a
	var length := v.length()
	var dir := (v / length) if length > 1.0 else Vector2(0, 1)
	var perp := Vector2(-dir.y, dir.x)

	# Build smooth rounded capsule-taper polygon
	var pts := PackedVector2Array()
	# Start cap (deltoid/elbow curve)
	for i in range(6):
		var ang := dir.angle() + PI * 0.5 + (float(i) / 5.0) * PI
		pts.append(a + Vector2(cos(ang), sin(ang)) * r_start)
	# End cap
	for i in range(6):
		var ang := dir.angle() - PI * 0.5 + (float(i) / 5.0) * PI
		pts.append(b + Vector2(cos(ang), sin(ang)) * r_end)

	draw_colored_polygon(pts, fill)

	# Subtle cel-shade strip along outer/lower side of limb
	var sh_sign := -1.0 if side < 0.0 else 1.0
	var sh_pts := PackedVector2Array([
		a + perp * (r_start * 0.15 * sh_sign),
		a + perp * (r_start * sh_sign),
		b + perp * (r_end * sh_sign),
		b + perp * (r_end * 0.15 * sh_sign),
	])
	draw_colored_polygon(sh_pts, shade)

	var closed := pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, OUTLINE, 2.3, true)

func _draw_wrist_tape(pos: Vector2, angle: float, sc: float) -> void:
	var dir := Vector2(cos(angle), sin(angle))
	var perp := Vector2(-dir.y, dir.x)
	var w := 13.5 * sc
	var h := 10.0 * sc
	var pts := PackedVector2Array([
		pos - dir * h - perp * w,
		pos - dir * h + perp * w,
		pos + dir * h + perp * (w * 1.08),
		pos + dir * h - perp * (w * 1.08),
	])
	draw_colored_polygon(pts, TAPE_COLOR)
	var closed := pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, OUTLINE, 2.1, true)
	# Tape wrap crease line
	draw_line(pos - perp * w, pos + perp * w, Color(0.75, 0.78, 0.85), 1.4, true)

func _draw_boxing_glove(center: Vector2, sc: float, side: float) -> void:
	# Upright clenched boxing glove facing forward-inward (classic Punch-Out!! silhouette)
	# side = -1 (rear right glove, screen-left -> thumb on right/inner side)
	# side = +1 (lead left glove, screen-right -> thumb on left/inner side)
	var s := sc
	var in_x := -side # direction toward center of face (where thumb sits!)
	var base_col := GLOVE_MAIN.lerp(Color(1.0, 0.65, 0.68), impact_tint * 0.45)

	# Main knuckle dome
	var main_pts := PackedVector2Array([
		center + Vector2(-24 * s, -16 * s),
		center + Vector2(-14 * s, -29 * s),
		center + Vector2(14 * s, -29 * s),
		center + Vector2(24 * s, -16 * s),
		center + Vector2(26 * s, 8 * s),
		center + Vector2(16 * s, 23 * s),
		center + Vector2(-16 * s, 23 * s),
		center + Vector2(-26 * s, 8 * s),
	])
	draw_colored_polygon(main_pts, base_col)

	# Lower-outer shadow crescent
	var sh_pts := PackedVector2Array([
		center + Vector2(side * 6 * s, -12 * s),
		center + Vector2(side * 24 * s, -14 * s),
		center + Vector2(side * 26 * s, 8 * s),
		center + Vector2(side * 16 * s, 23 * s),
		center + Vector2(-side * 14 * s, 23 * s),
		center + Vector2(-side * 10 * s, 12 * s),
		center + Vector2(side * 8 * s, 8 * s),
	])
	draw_colored_polygon(sh_pts, GLOVE_SHADOW)

	# Specular leather highlight on upper knuckle ridge
	var hi_pts := PackedVector2Array([
		center + Vector2(-14 * s, -22 * s),
		center + Vector2(10 * s, -22 * s),
		center + Vector2(14 * s, -11 * s),
		center + Vector2(-12 * s, -11 * s),
	])
	draw_colored_polygon(hi_pts, GLOVE_HIGHLIGHT)

	var closed := main_pts.duplicate()
	closed.append(main_pts[0])
	draw_polyline(closed, OUTLINE, 2.5, true)

	# Tucked thumb pad on the inner side of the glove
	var thumb_pts := PackedVector2Array([
		center + Vector2(in_x * 16 * s, -12 * s),
		center + Vector2(in_x * 30 * s, -4 * s),
		center + Vector2(in_x * 29 * s, 13 * s),
		center + Vector2(in_x * 14 * s, 18 * s),
		center + Vector2(in_x * 10 * s, 4 * s),
	])
	draw_colored_polygon(thumb_pts, base_col.darkened(0.08))
	var t_closed := thumb_pts.duplicate()
	t_closed.append(thumb_pts[0])
	draw_polyline(t_closed, OUTLINE, 2.2, true)
