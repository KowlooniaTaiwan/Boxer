class_name BishoujoFace
extends Node2D

## Expressive anime face renderer supporting 8 distinct physiological & arcade expressions.

enum Mood {
	CONFIDENT,
	FOCUSED,
	GRIMACE,
	WINDED,
	TEARY,
	LIVER_AGONY,
	DIZZY,
	KO,
	AB_GRIT,
	AB_GASP,
	AB_NAUSEA,
	AB_SHOCK,
	AB_EXHALE_BURST,
	AB_WHEEZE_LOCK,
	AB_HOLLOW_GASP,
	AB_GAG_HEAVE,
}

var mood: Mood = Mood.CONFIDENT:
	set(value):
		if mood != value:
			mood = value
			queue_redraw()

var blink_amount: float = 0.0
var dizzy_phase: float = 0.0
var blush_strength: float = 0.35
var sweat_amount: float = 0.0

const SKIN_INK := Color(0.22, 0.12, 0.16)
const EYE_IRIS := Color(0.20, 0.48, 0.92)
const EYE_DEEP := Color(0.10, 0.22, 0.55)
const BLUSH_COLOR := Color(1.0, 0.50, 0.58, 0.45)

func _process(delta: float) -> void:
	dizzy_phase = fmod(dizzy_phase + delta * 6.5, TAU)
	if mood == Mood.DIZZY or mood == Mood.WINDED or sweat_amount > 0.05:
		queue_redraw()

func _draw() -> void:
	# Cheek blush
	var b_alpha := clampf(blush_strength, 0.15, 0.75)
	draw_circle(Vector2(-22, 6), 8.5, Color(BLUSH_COLOR.r, BLUSH_COLOR.g, BLUSH_COLOR.b, b_alpha))
	draw_circle(Vector2(22, 6), 8.5, Color(BLUSH_COLOR.r, BLUSH_COLOR.g, BLUSH_COLOR.b, b_alpha))

	# Small anime nose
	draw_line(Vector2(-1.5, 1), Vector2(1.5, 5), Color(0.75, 0.52, 0.48), 2.0, true)

	# Eyes & Eyebrows
	_draw_eye(Vector2(-16, -6), -1.0)
	_draw_eye(Vector2(16, -6), 1.0)
	_draw_brows()
	_draw_mouth()

	# Sweat drops when winded / low breath / liver pain
	if sweat_amount > 0.15 or mood in [Mood.WINDED, Mood.LIVER_AGONY, Mood.GRIMACE]:
		var drop_y := -18.0 + sin(dizzy_phase * 0.7) * 2.0
		_draw_sweat_drop(Vector2(28, drop_y))
		if mood == Mood.LIVER_AGONY or mood == Mood.WINDED:
			_draw_sweat_drop(Vector2(-27, drop_y + 8.0))

	# Spinning arcade dizzy stars
	if mood == Mood.DIZZY:
		for i in range(3):
			var a := dizzy_phase + float(i) * (TAU / 3.0)
			var sx := cos(a) * 34.0
			var sy := -48.0 + sin(a) * 10.0
			_draw_star(Vector2(sx, sy), 6.5, Color(1.0, 0.90, 0.25))

func _draw_eye(center: Vector2, side: float) -> void:
	match mood:
		Mood.GRIMACE, Mood.LIVER_AGONY:
			# Tightly squeezed > < eyes
			var s := side
			draw_line(center + Vector2(-7 * s, -5), center + Vector2(5 * s, 0), SKIN_INK, 3.0, true)
			draw_line(center + Vector2(5 * s, 0), center + Vector2(-7 * s, 5), SKIN_INK, 3.0, true)
			if mood == Mood.LIVER_AGONY:
				draw_circle(center + Vector2(4 * s, 5), 3.0, Color(0.60, 0.85, 1.0, 0.9))
		Mood.KO:
			# X_X arcade KO eyes
			draw_line(center + Vector2(-6, -6), center + Vector2(6, 6), SKIN_INK, 3.0, true)
			draw_line(center + Vector2(6, -6), center + Vector2(-6, 6), SKIN_INK, 3.0, true)
		Mood.DIZZY:
			# Spiral / unfocused rings
			draw_circle(center, 8.5, Color.WHITE)
			draw_arc(center, 8.5, 0.0, TAU, 18, SKIN_INK, 2.2)
			var off := Vector2(cos(dizzy_phase * side), sin(dizzy_phase * side)) * 2.5
			draw_arc(center + off, 4.5, 0.0, TAU, 14, EYE_IRIS, 2.2)
			draw_circle(center + off, 1.8, SKIN_INK)
		_:
			# Open anime eye (with blink squash)
			var h := lerpf(9.5, 1.5, blink_amount)
			if mood == Mood.WINDED:
				h *= 0.82
			# Sclera
			var pts := PackedVector2Array([
				center + Vector2(-9, 0),
				center + Vector2(-5, -h),
				center + Vector2(5, -h),
				center + Vector2(9, 0),
				center + Vector2(5, h * 0.72),
				center + Vector2(-5, h * 0.72),
			])
			draw_colored_polygon(pts, Color.WHITE)
			if h > 3.5:
				var iris_r := 6.0 if mood != Mood.WINDED else 4.2
				draw_circle(center + Vector2(0, 0.5), iris_r, EYE_IRIS)
				draw_circle(center + Vector2(0, -1.0), iris_r * 0.58, EYE_DEEP)
				# Crisp anime catchlights
				draw_circle(center + Vector2(-2.2, -2.5), 2.1, Color.WHITE)
				draw_circle(center + Vector2(2.2, 2.2), 1.1, Color(0.85, 0.95, 1.0))
			# Upper eyelash
			draw_polyline(PackedVector2Array([
				center + Vector2(-9.5, -1.0),
				center + Vector2(-4.5, -h - 0.5),
				center + Vector2(4.5, -h - 0.5),
				center + Vector2(9.5, -1.0),
			]), SKIN_INK, 3.2, true)
			# Tears for TEARY mood (Nose hit!)
			if mood == Mood.TEARY:
				draw_circle(center + Vector2(5 * side, 6.5), 3.6, Color(0.60, 0.86, 1.0, 0.92))
				draw_circle(center + Vector2(-3 * side, 7.5), 2.5, Color(0.75, 0.93, 1.0, 0.85))

func _draw_brows() -> void:
	match mood:
		Mood.CONFIDENT:
			draw_line(Vector2(-24, -19), Vector2(-9, -16), SKIN_INK, 2.4, true)
			draw_line(Vector2(24, -19), Vector2(9, -16), SKIN_INK, 2.4, true)
		Mood.FOCUSED:
			draw_line(Vector2(-24, -19), Vector2(-8, -14), SKIN_INK, 2.8, true)
			draw_line(Vector2(24, -19), Vector2(8, -14), SKIN_INK, 2.8, true)
		Mood.WINDED, Mood.TEARY, Mood.LIVER_AGONY, Mood.DIZZY:
			# Upturned vulnerable anime pain brows
			draw_line(Vector2(-24, -15), Vector2(-9, -20), SKIN_INK, 2.4, true)
			draw_line(Vector2(24, -15), Vector2(9, -20), SKIN_INK, 2.4, true)
		Mood.GRIMACE, Mood.KO:
			draw_line(Vector2(-23, -17), Vector2(-8, -15), SKIN_INK, 2.6, true)
			draw_line(Vector2(23, -17), Vector2(8, -15), SKIN_INK, 2.6, true)

func _draw_mouth() -> void:
	match mood:
		Mood.CONFIDENT:
			draw_arc(Vector2(0, 12), 7.0, 0.15, PI - 0.15, 10, SKIN_INK, 2.3)
		Mood.FOCUSED:
			draw_line(Vector2(-6, 16), Vector2(6, 15), SKIN_INK, 2.3, true)
		Mood.GRIMACE:
			# Clenched teeth
			var rect := Rect2(Vector2(-9, 13), Vector2(18, 6.5))
			draw_rect(rect, Color.WHITE)
			draw_rect(rect, SKIN_INK, false, 2.0)
			draw_line(Vector2(-9, 16.2), Vector2(9, 16.2), SKIN_INK, 1.4)
		Mood.WINDED:
			# Open gasping mouth (solar plexus winded!)
			var pts := PackedVector2Array([
				Vector2(-7, 15), Vector2(-4, 11), Vector2(4, 11),
				Vector2(7, 15), Vector2(4, 22), Vector2(-4, 22),
			])
			draw_colored_polygon(pts, Color(0.75, 0.25, 0.32))
			draw_polyline(pts, SKIN_INK, 2.2, true)
		Mood.TEARY:
			draw_arc(Vector2(0, 20), 6.0, PI + 0.3, TAU - 0.3, 10, SKIN_INK, 2.3)
		Mood.LIVER_AGONY:
			var pts := PackedVector2Array([
				Vector2(-9, 16), Vector2(-5, 12), Vector2(5, 12),
				Vector2(9, 16), Vector2(6, 22), Vector2(-6, 22),
			])
			draw_colored_polygon(pts, Color(0.65, 0.18, 0.25))
			draw_polyline(pts, SKIN_INK, 2.3, true)
		Mood.DIZZY, Mood.KO:
			draw_polyline(PackedVector2Array([
				Vector2(-8, 17), Vector2(-4, 14), Vector2(0, 18), Vector2(4, 14), Vector2(8, 17),
			]), SKIN_INK, 2.2, true)

func _draw_sweat_drop(pos: Vector2) -> void:
	var pts := PackedVector2Array([
		pos + Vector2(0, -6),
		pos + Vector2(4, 2),
		pos + Vector2(0, 6),
		pos + Vector2(-4, 2),
	])
	draw_colored_polygon(pts, Color(0.65, 0.88, 1.0, 0.9))

func _draw_star(pos: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(10):
		var a := float(i) * (TAU / 10.0) - PI * 0.5
		var rad := r if (i % 2 == 0) else r * 0.45
		pts.append(pos + Vector2(cos(a) * rad, sin(a) * rad))
	draw_colored_polygon(pts, col)
