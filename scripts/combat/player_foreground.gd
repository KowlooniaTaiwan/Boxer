class_name PlayerForeground
extends Node2D

## Punch-Out!! style translucent bishoujo protagonist in the foreground +
## animated punching gloves arcing to the exact clicked anatomical point + targeting reticle.

const MAX_HP := 100.0
const MAX_STAMINA := 100.0

var hp: float = MAX_HP
var stamina: float = MAX_STAMINA

enum DefenseState { NEUTRAL, DODGE_LEFT, DODGE_RIGHT, DUCK, BLOCK }
var defense_state: DefenseState = DefenseState.NEUTRAL
var defense_timer: float = 0.0

# Visual punch animation + Creed-style Phantom Melee fatigue & flesh-lodged dwell
var _punch_active: bool = false
var _punch_is_left: bool = true
var _punch_is_heavy: bool = false
var _punch_target: Vector2 = Vector2.ZERO
var _punch_progress: float = 0.0
var _punch_duration: float = 0.22
var _punch_lodge_timer: float = 0.0
var _punch_lodge_max: float = 0.0
var _punch_in_flesh: bool = false
var _punch_fatigue_snap: float = 0.0

# Creed Phantom Melee Stamina Desync
var exhausted_timer: float = 0.0

# Creed Out-of-Body / Stagger Focus Re-Align Recovery
var realign_active: bool = false
var realign_is_kd: bool = false
var realign_target: Vector2 = Vector2(640, 360)
var realign_progress: float = 0.0
var realign_count: float = 0.0
var player_knockdowns: int = 0

# Foreground silhouette offset
var _body_offset: Vector2 = Vector2.ZERO
var _hurt_flash: float = 0.0

# Mouse reticle state
var mouse_pos: Vector2 = Vector2(640, 360)
var hovered_zone_name: String = ""
var hovered_is_guard: bool = false
var charge_ratio: float = 0.0
var is_ko: bool = false
var hitstop_frozen: bool = false
var _jitter_phase: float = 0.0

var subsystem_damage: Dictionary = {
	"head": 0.0, "chest": 0.0, "solar_plexus": 0.0, "liver": 0.0,
	"stomach": 0.0, "lower_gut": 0.0, "arm_left": 0.0, "arm_right": 0.0,
}
var subsystem_flash: Dictionary = {
	"head": 0.0, "chest": 0.0, "solar_plexus": 0.0, "liver": 0.0,
	"stomach": 0.0, "lower_gut": 0.0, "arm_left": 0.0, "arm_right": 0.0,
}

func reset_player() -> void:
	hp = MAX_HP
	stamina = MAX_STAMINA
	exhausted_timer = 0.0
	defense_state = DefenseState.NEUTRAL
	defense_timer = 0.0
	_punch_active = false
	_punch_lodge_timer = 0.0
	_punch_lodge_max = 0.0
	_punch_in_flesh = false
	realign_active = false
	realign_is_kd = false
	realign_progress = 0.0
	realign_count = 0.0
	player_knockdowns = 0
	_hurt_flash = 0.0
	is_ko = false
	hitstop_frozen = false
	for sub_id in PhysiologyState.SUBSYSTEM_IDS:
		subsystem_damage[sub_id] = 0.0
		subsystem_flash[sub_id] = 0.0
	queue_redraw()

func apply_subsystem_damage(sub_id: String, amount: float) -> float:
	if not subsystem_damage.has(sub_id) or amount <= 0.0:
		return 0.0
	var next_val := clampf(float(subsystem_damage[sub_id]) + amount, 0.0, 100.0)
	subsystem_damage[sub_id] = next_val
	subsystem_flash[sub_id] = 1.0
	return next_val

func get_stamina_regen_mult() -> float:
	var ch := float(subsystem_damage.get("chest", 0.0)) / 100.0
	var sp := float(subsystem_damage.get("solar_plexus", 0.0)) / 100.0
	return maxf(0.48, 1.0 - ch * 0.26 - sp * 0.26)

func get_fatigue_factor() -> float:
	# 0.0 = fresh snappy hands, 1.0 = Phantom Melee exhausted heavy lagging gloves!
	if exhausted_timer > 0.0:
		return 1.0
	if stamina >= 40.0:
		return 0.0
	return clampf((40.0 - stamina) / 34.0, 0.0, 1.0)

func get_effective_power_mult() -> float:
	return lerpf(1.0, 0.42, get_fatigue_factor())

func get_effective_speed_mult() -> float:
	return lerpf(1.0, 0.48, get_fatigue_factor())

func is_glove_lodged() -> bool:
	return _punch_active and _punch_in_flesh and _punch_lodge_timer > 0.0

func can_punch(is_heavy: bool) -> bool:
	if is_ko or realign_active or _punch_active:
		return false
	# Creed Phantom Melee: you CAN still swing when low on stamina, but exhausted hands lag & lose power!
	var min_cost := 6.0 if is_heavy else 3.0
	return stamina >= min_cost

func start_punch(target_global: Vector2, is_heavy: bool, landed_in_flesh: bool = true, glove_mass: float = 1.0) -> void:
	var fatigue := get_fatigue_factor()
	var cost := (20.0 if is_heavy else 10.0) * (0.85 + 0.15 * glove_mass)
	stamina = maxf(0.0, stamina - cost)
	if stamina <= 4.0 and exhausted_timer <= 0.0:
		exhausted_timer = 1.55
	_punch_active = true
	_punch_is_heavy = is_heavy
	_punch_target = target_global
	_punch_is_left = target_global.x < 640.0
	_punch_progress = 0.0
	_punch_fatigue_snap = fatigue
	var spd := get_effective_speed_mult()
	_punch_duration = (0.26 if is_heavy else 0.17) / spd
	_punch_in_flesh = landed_in_flesh
	_punch_lodge_max = (0.20 if is_heavy else 0.11) if landed_in_flesh else 0.04
	_punch_lodge_timer = _punch_lodge_max
	queue_redraw()

func trigger_dodge(dir: DefenseState) -> void:
	if is_ko or realign_active:
		return
	defense_state = dir
	defense_timer = 0.36
	stamina = maxf(0.0, stamina - 6.0)
	queue_redraw()

func set_blocking(blocking: bool) -> void:
	if is_ko or realign_active:
		return
	if blocking and defense_timer <= 0.0:
		defense_state = DefenseState.BLOCK
	elif not blocking and defense_state == DefenseState.BLOCK:
		defense_state = DefenseState.NEUTRAL

func start_realign(is_knockdown: bool) -> void:
	realign_active = true
	realign_is_kd = is_knockdown
	realign_progress = 0.0
	realign_count = 0.0
	realign_target = Vector2(640.0 + randf_range(-190.0, 190.0), 340.0 + randf_range(-110.0, 110.0))

func step_realign(delta: float, cursor_pos: Vector2) -> String:
	if not realign_active:
		return ""
	# Drift the focus ring gently like Creed's consciousness alignment
	_jitter_phase += delta
	realign_target.x = clampf(realign_target.x + sin(_jitter_phase * 2.4) * 55.0 * delta, 360.0, 920.0)
	realign_target.y = clampf(realign_target.y + cos(_jitter_phase * 1.9) * 42.0 * delta, 200.0, 520.0)
	var dist := cursor_pos.distance_to(realign_target)
	if dist <= 68.0:
		realign_progress = minf(1.0, realign_progress + delta / 0.72)
	else:
		realign_progress = maxf(0.0, realign_progress - delta * 0.25)

	if realign_progress >= 1.0:
		realign_active = false
		if realign_is_kd:
			hp = 48.0
		stamina = minf(MAX_STAMINA, stamina + 35.0)
		exhausted_timer = 0.0
		return "recovered"

	realign_count += delta * (1.35 if realign_is_kd else 2.2)
	if realign_is_kd and realign_count >= 10.0:
		realign_active = false
		is_ko = true
		return "ko"
	elif not realign_is_kd and realign_count >= 6.5:
		realign_active = false
		return "recovered"
	return "active"

func receive_enemy_strike(attack_type: String, damage: float) -> String:
	if is_ko:
		return "ko"
	# Check dodge success!
	match attack_type:
		"jab":
			if defense_state in [DefenseState.DODGE_LEFT, DefenseState.DODGE_RIGHT, DefenseState.DUCK]:
				stamina = minf(MAX_STAMINA, stamina + 14.0)
				return "dodged"
		"hook":
			if defense_state in [DefenseState.DUCK, DefenseState.DODGE_LEFT]:
				stamina = minf(MAX_STAMINA, stamina + 18.0)
				return "dodged"
		"uppercut":
			if defense_state in [DefenseState.DODGE_LEFT, DefenseState.DODGE_RIGHT]:
				stamina = minf(MAX_STAMINA, stamina + 20.0)
				return "dodged"

	if defense_state == DefenseState.BLOCK:
		hp = maxf(0.0, hp - damage * 0.25)
		stamina = maxf(0.0, stamina - 10.0)
		apply_subsystem_damage("arm_left", damage * 0.65)
		apply_subsystem_damage("arm_right", damage * 0.65)
		apply_subsystem_damage("chest", damage * 0.22)
		_hurt_flash = 0.35
		return "blocked"

	hp = maxf(0.0, hp - damage)
	_hurt_flash = 0.85
	match attack_type:
		"jab":
			apply_subsystem_damage("head", damage * 1.45)
			apply_subsystem_damage("chest", damage * 0.45)
		"hook":
			var hr := randf()
			if hr < 0.42:
				apply_subsystem_damage("liver", damage * 1.45)
			elif hr < 0.72:
				apply_subsystem_damage("head", damage * 1.35)
			else:
				apply_subsystem_damage("stomach", damage * 1.40)
			apply_subsystem_damage("chest", damage * 0.35)
		_:
			var ur := randf()
			if ur < 0.48:
				apply_subsystem_damage("solar_plexus", damage * 1.45)
			elif ur < 0.78:
				apply_subsystem_damage("lower_gut", damage * 1.35)
			else:
				apply_subsystem_damage("head", damage * 1.40)
	if hp <= 0.0:
		player_knockdowns += 1
		if player_knockdowns >= 3:
			is_ko = true
		else:
			start_realign(true)
	elif damage >= 18.0 and not realign_active:
		start_realign(false)
	return "hit"

func _process(delta: float) -> void:
	for sub_id in PhysiologyState.SUBSYSTEM_IDS:
		var fl := float(subsystem_flash.get(sub_id, 0.0))
		if fl > 0.0:
			subsystem_flash[sub_id] = maxf(0.0, fl - delta * 2.8)

	if exhausted_timer > 0.0:
		exhausted_timer = maxf(0.0, exhausted_timer - delta)

	# Stamina recovery (slower while blocking, exhausted, or chest/solar plexus damaged)
	var rec_rate := (12.0 if defense_state == DefenseState.BLOCK else (16.0 if exhausted_timer > 0.0 else 28.0)) * get_stamina_regen_mult()
	if not _punch_active:
		stamina = minf(MAX_STAMINA, stamina + delta * rec_rate)

	if realign_active:
		step_realign(delta, mouse_pos)

	if defense_timer > 0.0:
		defense_timer -= delta
		if defense_timer <= 0.0 and defense_state != DefenseState.BLOCK:
			defense_state = DefenseState.NEUTRAL

	if _punch_active:
		if hitstop_frozen:
			_jitter_phase += delta
			_punch_progress = 0.32
		elif _punch_progress >= 0.30 and _punch_lodge_timer > 0.0:
			# Creed Flesh-Lodge Dwell: glove stays physically lodged in the abdomen until pullback!
			_punch_lodge_timer = maxf(0.0, _punch_lodge_timer - delta)
			_punch_progress = 0.36
		else:
			_punch_progress += delta / _punch_duration
			if _punch_progress >= 1.0:
				_punch_active = false
				_punch_progress = 0.0
				_punch_in_flesh = false

	if _hurt_flash > 0.0:
		_hurt_flash = maxf(0.0, _hurt_flash - delta * 3.0)

	# Smoothly move foreground silhouette for dodge / duck
	var desired_off := Vector2.ZERO
	match defense_state:
		DefenseState.DODGE_LEFT:
			desired_off = Vector2(-135, 18)
		DefenseState.DODGE_RIGHT:
			desired_off = Vector2(135, 18)
		DefenseState.DUCK:
			desired_off = Vector2(0, 95)
		DefenseState.BLOCK:
			desired_off = Vector2(0, 12)
	_body_offset = _body_offset.lerp(desired_off, clampf(delta * 16.0, 0.0, 1.0))
	queue_redraw()

func _draw() -> void:
	var base := Vector2(640, 675) + _body_offset
	var sil_col := Color(0.18, 0.34, 0.62, 0.42)
	var edge_col := Color(0.55, 0.82, 1.0, 0.65)
	if _hurt_flash > 0.0:
		sil_col = sil_col.lerp(Color(1.0, 0.2, 0.25, 0.65), _hurt_flash)

	# Translucent Bishoujo Protagonist Back Silhouette (Head + Ponytail + Shoulders)
	var torso := PackedVector2Array([
		base + Vector2(-98, 60), base + Vector2(-78, -90), base + Vector2(-32, -120),
		base + Vector2(32, -120), base + Vector2(78, -90), base + Vector2(98, 60)
	])
	draw_colored_polygon(torso, sil_col)
	draw_polyline(torso, edge_col, 2.2, true)

	# Protagonist Head & High Ponytail Silhouette
	draw_circle(base + Vector2(0, -162), 40.0, sil_col)
	draw_arc(base + Vector2(0, -162), 40.0, 0.0, TAU, 24, edge_col, 2.2)
	var ponytail := PackedVector2Array([
		base + Vector2(0, -196), base + Vector2(26, -228), base + Vector2(56, -182),
		base + Vector2(34, -140), base + Vector2(12, -172)
	])
	draw_colored_polygon(ponytail, sil_col)
	draw_polyline(ponytail, edge_col, 2.0, true)

	# Protagonist Foreground Gloves (Blue/Cyan Arcade Gloves; Phantom Ghost when fatigued!)
	var left_rest := base + Vector2(-148, -110)
	var right_rest := base + Vector2(148, -110)
	if defense_state == DefenseState.BLOCK:
		left_rest = base + Vector2(-62, -175)
		right_rest = base + Vector2(62, -175)

	var left_pos := left_rest
	var right_pos := right_rest
	var left_scale := 1.0
	var right_scale := 1.0

	if _punch_active:
		# Fast punch out (0..0.30), Creed flesh-lodge dwell (0.30..0.46), and elastic pullback (0.46..1.0)
		var ext: float
		var contact_squash := 0.0
		if _punch_progress < 0.30:
			ext = sin((_punch_progress / 0.30) * PI * 0.5)
		elif _punch_progress < 0.46:
			ext = 1.04
			contact_squash = 1.0
		else:
			ext = 1.0 - (_punch_progress - 0.46) / 0.54
		var sc := lerpf(1.25, 0.92 if _punch_is_heavy else 0.78, minf(ext, 1.0))
		if _punch_fatigue_snap > 0.25 and _punch_progress < 0.35:
			# Phantom Melee Ghost Glove showing desynced intent ahead of sluggish physical glove!
			var ghost_ext := minf(1.0, ext * 1.45)
			var g_pos := (left_rest if _punch_is_left else right_rest).lerp(_punch_target, ghost_ext)
			draw_arc(g_pos, 58.0 * sc, 0.0, TAU, 24, Color(0.55, 0.90, 1.0, 0.45 * _punch_fatigue_snap), 3.0)
		if _punch_is_left:
			left_pos = left_rest.lerp(_punch_target, ext)
			left_scale = sc * (1.0 + contact_squash * 0.12)
		else:
			right_pos = right_rest.lerp(_punch_target, ext)
			right_scale = sc * (1.0 + contact_squash * 0.12)

	_draw_player_glove(left_pos, left_scale, _punch_active and _punch_is_left and _punch_is_heavy, true)
	_draw_player_glove(right_pos, right_scale, _punch_active and not _punch_is_left and _punch_is_heavy, false)

	# Creed Focus Re-Align Ring when stunned/knocked down
	if realign_active:
		draw_circle(realign_target, 62.0, Color(0.25, 0.78, 1.0, 0.16))
		draw_arc(realign_target, 62.0, 0.0, TAU, 32, Color(0.45, 0.92, 1.0, 0.85), 3.2)
		if realign_progress > 0.01:
			draw_arc(realign_target, 52.0, -PI * 0.5, -PI * 0.5 + TAU * realign_progress, 32, Color(1.0, 0.92, 0.35, 0.95), 5.5)

	# Precision Mouse Targeting Reticle
	_draw_reticle()

func _draw_player_glove(pos: Vector2, sc: float, glowing: bool, is_left: bool) -> void:
	var r := 66.0 * sc
	var col := Color(0.18, 0.58, 0.96, 0.90) if not glowing else Color(0.34, 0.84, 1.0, 0.96)
	var side := 1.0 if is_left else -1.0
	# Inner thumb padding
	draw_circle(pos + Vector2(side * r * 0.62, r * 0.18), r * 0.44, col.darkened(0.12))
	draw_arc(pos + Vector2(side * r * 0.62, r * 0.18), r * 0.44, 0.0, TAU, 18, Color(0.85, 0.95, 1.0, 0.85), 2.5)
	# Main 12oz boxing glove fist dome
	draw_circle(pos, r, col)
	draw_arc(pos, r, 0.0, TAU, 28, Color(0.88, 0.96, 1.0, 0.92), 3.4)
	draw_circle(pos + Vector2(-r * 0.26, -r * 0.26), r * 0.30, Color(1.0, 1.0, 1.0, 0.36))

func _draw_reticle() -> void:
	var r := 16.0 if not hovered_zone_name.is_empty() else 12.0
	var col := Color(0.4, 0.72, 1.0, 0.9) if hovered_is_guard else (
		Color(1.0, 0.35, 0.45, 0.95) if not hovered_zone_name.is_empty() else Color(1.0, 1.0, 1.0, 0.65)
	)
	draw_arc(mouse_pos, r, 0.0, TAU, 24, col, 2.2)
	draw_line(mouse_pos + Vector2(-r - 6, 0), mouse_pos + Vector2(-r + 4, 0), col, 2.0)
	draw_line(mouse_pos + Vector2(r - 4, 0), mouse_pos + Vector2(r + 6, 0), col, 2.0)
	draw_line(mouse_pos + Vector2(0, -r - 6), mouse_pos + Vector2(0, -r + 4), col, 2.0)
	draw_line(mouse_pos + Vector2(0, r - 4), mouse_pos + Vector2(0, r + 6), col, 2.0)

	# Heavy punch charge ring
	if charge_ratio > 0.05:
		draw_arc(mouse_pos, r + 7.0, -PI * 0.5, -PI * 0.5 + TAU * charge_ratio, 24, Color(1.0, 0.85, 0.2), 3.5)
