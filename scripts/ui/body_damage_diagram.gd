class_name BodyDamageDiagram
extends Control

## Retro-arcade female human body subsystem damage diagram widget
## (displayed in bottom-left for Sakura and bottom-right for Challenger).

const SUB_LABELS: Dictionary = {
	"head": "頭部",
	"chest": "胸廓",
	"solar_plexus": "心窩",
	"liver": "肝臟",
	"stomach": "胃部",
	"lower_gut": "下腹",
	"arm_left": "左臂",
	"arm_right": "右臂",
}

var title_text: String = "SAKURA 櫻 · 部位損傷"
var accent_color: Color = Color(1.0, 0.48, 0.66)
var hair_style: String = "twintails" # "twintails" or "ponytail"
var subsystem_damage: Dictionary = {}
var subsystem_flash: Dictionary = {}
var hovered_sub_id: String = ""
var _time_sec: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(224, 232)
	size = Vector2(224, 232)

func set_data(dmg_dict: Dictionary, flash_dict: Dictionary, hov_id: String = "") -> void:
	subsystem_damage = dmg_dict
	subsystem_flash = flash_dict
	hovered_sub_id = hov_id
	queue_redraw()

func _process(delta: float) -> void:
	_time_sec += delta
	queue_redraw()

func _subsystem_color(dmg: float, fl: float) -> Color:
	var c: Color
	if dmg < 15.0:
		var t := dmg / 15.0
		c = Color(0.20, 0.73, 0.62).lerp(Color(0.73, 0.75, 0.27), t * 0.35)
	elif dmg < 40.0:
		var t := (dmg - 15.0) / 25.0
		c = Color(0.73, 0.75, 0.27).lerp(Color(0.96, 0.63, 0.13), t)
	elif dmg < 75.0:
		var t := (dmg - 40.0) / 35.0
		c = Color(0.96, 0.60, 0.13).lerp(Color(0.93, 0.21, 0.21), t)
	else:
		var pulse := 0.5 + 0.5 * sin(_time_sec * 9.5)
		c = Color(0.84 + 0.16 * pulse, 0.09 + 0.12 * pulse, 0.24 + 0.18 * pulse)
	if fl > 0.01:
		c = c.lerp(Color(1.0, 0.96, 0.86), clampf(fl * 0.85, 0.0, 1.0))
	return c

func _draw_part(sub_id: String, pts: PackedVector2Array, center_pt: Vector2) -> void:
	var dmg := float(subsystem_damage.get(sub_id, 0.0))
	var fl := float(subsystem_flash.get(sub_id, 0.0))
	var is_hov := hovered_sub_id == sub_id
	var fill_col := _subsystem_color(dmg, fl)
	draw_colored_polygon(pts, fill_col)
	var closed := PackedVector2Array(pts)
	closed.append(pts[0])
	var stroke_col := Color(1.0, 0.96, 0.61) if is_hov else (Color.WHITE if fl > 0.15 else (Color(1.0, 0.54, 0.66) if dmg >= 75.0 else Color(0.05, 0.06, 0.12, 0.85)))
	draw_polyline(closed, stroke_col, 2.2 if is_hov else (2.0 if fl > 0.15 else 1.3), true)
	if fl > 0.05:
		var rad := 5.0 + (1.0 - fl) * 18.0
		draw_arc(center_pt, rad, 0.0, TAU, 24, Color(1.0, 0.94, 0.70, fl * 0.9), 1.6, true)

func _draw() -> void:
	var w := size.x
	var h := size.y
	var font := ThemeDB.fallback_font

	# Diagnostic panel background & border
	draw_rect(Rect2(0, 0, w, h), Color(0.04, 0.05, 0.10, 0.86), true)
	draw_rect(Rect2(0, 0, w, 22), Color(1, 1, 1, 0.06), true)
	draw_rect(Rect2(0, 0, w, h), accent_color, false, 1.8)
	draw_rect(Rect2(2.5, 2.5, w - 5.0, h - 5.0), Color(1, 1, 1, 0.14), false, 1.0)

	# Compute overall integrity
	var total_dmg := 0.0
	for sub_id in PhysiologyState.SUBSYSTEM_IDS:
		total_dmg += float(subsystem_damage.get(sub_id, 0.0))
	var integrity := roundi(100.0 - total_dmg / 8.0)

	draw_string(font, Vector2(8, 15), title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, accent_color)
	var int_col := Color(0.36, 0.91, 0.77) if integrity >= 75 else (Color(0.98, 0.75, 0.14) if integrity >= 45 else Color(1.0, 0.30, 0.43))
	draw_string(font, Vector2(w - 58, 15), "INT %d%%" % integrity, HORIZONTAL_ALIGNMENT_RIGHT, 50, 11, int_col)

	# Female anatomical silhouette (left half of panel)
	var bx := 62.0
	var by := 28.0

	# Hair silhouette behind head (twintails for Sakura, ponytail for Challenger)
	var hair_fill := Color(1.0, 0.43, 0.59, 0.25) if hair_style == "twintails" else Color(0.43, 0.76, 1.0, 0.25)
	if hair_style == "twintails":
		for dir in [-1.0, 1.0]:
			draw_colored_polygon(PackedVector2Array([
				Vector2(bx + dir * 9, by + 10),
				Vector2(bx + dir * 24, by + 14),
				Vector2(bx + dir * 29, by + 36),
				Vector2(bx + dir * 25, by + 56),
				Vector2(bx + dir * 18, by + 36),
				Vector2(bx + dir * 11, by + 21),
			]), hair_fill)
	else:
		draw_colored_polygon(PackedVector2Array([
			Vector2(bx + 6, by + 6),
			Vector2(bx + 24, by + 10),
			Vector2(bx + 29, by + 32),
			Vector2(bx + 23, by + 52),
			Vector2(bx + 15, by + 30),
			Vector2(bx + 9, by + 18),
		]), hair_fill)

	# Legs / upper thighs (softly tinted by lower_gut)
	var leg_col := _subsystem_color(float(subsystem_damage.get("lower_gut", 0.0)) * 0.65, 0.0)
	leg_col.a = 0.72
	draw_colored_polygon(PackedVector2Array([
		Vector2(bx - 19, by + 117), Vector2(bx - 20, by + 148), Vector2(bx - 15, by + 173),
		Vector2(bx - 5, by + 173), Vector2(bx - 3, by + 145), Vector2(bx - 2, by + 123),
	]), leg_col)
	draw_colored_polygon(PackedVector2Array([
		Vector2(bx + 19, by + 117), Vector2(bx + 20, by + 148), Vector2(bx + 15, by + 173),
		Vector2(bx + 5, by + 173), Vector2(bx + 3, by + 145), Vector2(bx + 2, by + 123),
	]), leg_col)

	# Right arm (viewer's left)
	_draw_part("arm_right", PackedVector2Array([
		Vector2(bx - 21, by + 40), Vector2(bx - 32, by + 54), Vector2(bx - 38, by + 84),
		Vector2(bx - 42, by + 112), Vector2(bx - 39, by + 126), Vector2(bx - 30, by + 127),
		Vector2(bx - 26, by + 115), Vector2(bx - 28, by + 90), Vector2(bx - 22, by + 61),
		Vector2(bx - 19, by + 47),
	]), Vector2(bx - 33, by + 84))

	# Left arm (viewer's right)
	_draw_part("arm_left", PackedVector2Array([
		Vector2(bx + 21, by + 40), Vector2(bx + 32, by + 54), Vector2(bx + 38, by + 84),
		Vector2(bx + 42, by + 112), Vector2(bx + 39, by + 126), Vector2(bx + 30, by + 127),
		Vector2(bx + 26, by + 115), Vector2(bx + 28, by + 90), Vector2(bx + 22, by + 61),
		Vector2(bx + 19, by + 47),
	]), Vector2(bx + 33, by + 84))

	# Lower gut / feminine hips
	_draw_part("lower_gut", PackedVector2Array([
		Vector2(bx - 14, by + 91), Vector2(bx, by + 93), Vector2(bx + 14, by + 91),
		Vector2(bx + 22, by + 108), Vector2(bx + 20, by + 121), Vector2(bx, by + 127),
		Vector2(bx - 20, by + 121), Vector2(bx - 22, by + 108),
	]), Vector2(bx, by + 109))

	# Liver (viewer's left flank)
	_draw_part("liver", PackedVector2Array([
		Vector2(bx - 18, by + 68), Vector2(bx - 7, by + 72),
		Vector2(bx - 7, by + 92), Vector2(bx - 14, by + 91),
	]), Vector2(bx - 13, by + 80))

	# Stomach (viewer's right flank)
	_draw_part("stomach", PackedVector2Array([
		Vector2(bx + 18, by + 68), Vector2(bx + 7, by + 72),
		Vector2(bx + 7, by + 92), Vector2(bx + 14, by + 91),
	]), Vector2(bx + 13, by + 80))

	# Solar plexus (center core)
	_draw_part("solar_plexus", PackedVector2Array([
		Vector2(bx - 8, by + 68), Vector2(bx, by + 66), Vector2(bx + 8, by + 68),
		Vector2(bx + 7, by + 92), Vector2(bx, by + 94), Vector2(bx - 7, by + 92),
	]), Vector2(bx, by + 80))

	# Chest / bust & ribcage
	_draw_part("chest", PackedVector2Array([
		Vector2(bx - 6, by + 35), Vector2(bx - 21, by + 40), Vector2(bx - 22, by + 56),
		Vector2(bx - 18, by + 68), Vector2(bx, by + 67), Vector2(bx + 18, by + 68),
		Vector2(bx + 22, by + 56), Vector2(bx + 21, by + 40), Vector2(bx + 6, by + 35),
	]), Vector2(bx, by + 53))

	# Head & neck
	var head_pts := PackedVector2Array()
	for i in range(16):
		var a := (float(i) / 16.0) * TAU
		head_pts.append(Vector2(bx + cos(a) * 11.0, by + 16.0 + sin(a) * 13.5))
	_draw_part("head", head_pts, Vector2(bx, by + 16))

	# 8-Row compact telemetry bars (right half)
	var list_x := 116.0
	var list_w := w - 124.0
	var row_y := 34.0
	for sub_id in PhysiologyState.SUBSYSTEM_IDS:
		var dmg := float(subsystem_damage.get(sub_id, 0.0))
		var fl := float(subsystem_flash.get(sub_id, 0.0))
		var col := _subsystem_color(dmg, fl)
		draw_string(font, Vector2(list_x, row_y + 2), String(SUB_LABELS.get(sub_id, sub_id)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.88, 0.92, 0.98))
		var bar_x := list_x + 28.0
		var bar_w := list_w - 56.0
		draw_rect(Rect2(bar_x, row_y - 6, bar_w, 8), Color(1, 1, 1, 0.12), true)
		if dmg > 0.0:
			draw_rect(Rect2(bar_x, row_y - 6, maxf(2.0, bar_w * dmg / 100.0), 8), col, true)
		draw_string(font, Vector2(list_x + list_w - 28, row_y + 2), "%d%%" % roundi(dmg), HORIZONTAL_ALIGNMENT_RIGHT, 28, 10, col)
		row_y += 20.5
