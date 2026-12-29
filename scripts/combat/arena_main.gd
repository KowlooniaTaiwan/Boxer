class_name ArenaMain
extends Node2D

## Main arcade boxing arena combining Punch-Out!! presentation, mouse-targeted
## anatomical combat, hitstop freeze frames, impact sparks, and camera shake.

@onready var opponent: OpponentBoxer = $OpponentBoxer
@onready var player: PlayerForeground = $PlayerForeground
@onready var hud: ArcadeHUD = $ArcadeHUD
@onready var sfx: ArcadeAudioSynth = $ArcadeAudioSynth
@onready var camera: Camera2D = $Camera2D

var _hitbox_debug: bool = false
var _combo: int = 0
var _combo_timer: float = 0.0
var _hitstop_timer: float = 0.0
var _shake_strength: float = 0.0

# Left-mouse hold-to-charge heavy punch
var _left_holding: bool = false
var _left_hold_time: float = 0.0
const HEAVY_CHARGE_THRESHOLD := 0.24

# Arcade impact starburst VFX
var _sparks: Array[Dictionary] = []

func _ready() -> void:
	opponent.opponent_telegraph.connect(_on_opponent_telegraph)
	opponent.opponent_strike.connect(_on_opponent_strike)
	opponent.callout_requested.connect(_on_callout_requested)
	opponent.physiology.liver_pain_erupted.connect(_on_liver_erupted)
	opponent.physiology.knocked_down.connect(_on_opponent_ko)
	_reset_match()

func _reset_match() -> void:
	opponent.reset_opponent()
	player.reset_player()
	hud.hide_overlay()
	_combo = 0
	_combo_timer = 0.0
	_hitstop_timer = 0.0
	_shake_strength = 0.0
	_sparks.clear()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset_match"):
		_reset_match()
		return

	if event.is_action_pressed("toggle_hitbox_debug"):
		_hitbox_debug = not _hitbox_debug
		opponent.rig.set_hitbox_debug(_hitbox_debug)
		return

	if opponent.physiology.is_ko or player.is_ko:
		return

	# Keyboard defense (left hand)
	if event.is_action_pressed("dodge_left"):
		player.trigger_dodge(PlayerForeground.DefenseState.DODGE_LEFT)
		sfx.play_sfx("dodge")
	elif event.is_action_pressed("dodge_right"):
		player.trigger_dodge(PlayerForeground.DefenseState.DODGE_RIGHT)
		sfx.play_sfx("dodge")
	elif event.is_action_pressed("dodge_duck"):
		player.trigger_dodge(PlayerForeground.DefenseState.DUCK)
		sfx.play_sfx("dodge", 0.9)

	# Mouse attacks (right hand)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_left_holding = true
				_left_hold_time = 0.0
			else:
				if _left_holding:
					var is_heavy := _left_hold_time >= HEAVY_CHARGE_THRESHOLD
					_left_holding = false
					_left_hold_time = 0.0
					_attempt_player_punch(get_global_mouse_position(), is_heavy)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			# Right-click = instant heavy punch!
			_attempt_player_punch(get_global_mouse_position(), true)

func _attempt_player_punch(target_pos: Vector2, is_heavy: bool) -> void:
	if not player.can_punch(is_heavy):
		return
	player.start_punch(target_pos, is_heavy)
	var res := opponent.receive_click_hit(target_pos, is_heavy)
	if res.is_empty():
		sfx.play_sfx("dodge", 1.25)
		return

	if res["is_guard"]:
		sfx.play_sfx("hit_guard", 0.92 if is_heavy else 1.08)
		_shake_strength = maxf(_shake_strength, 5.0 if is_heavy else 2.5)
		_spawn_spark(target_pos, Color(0.45, 0.78, 1.0), 0.75)
		hud.spawn_callout(res["callout"], target_pos + Vector2(0, -24), Color(0.55, 0.85, 1.0), false)
	else:
		_combo += 1
		_combo_timer = 2.0
		var is_counter: bool = res["is_counter"]
		if is_counter:
			sfx.play_sfx("counter", 1.05)
			sfx.play_sfx("hit_heavy", 1.0)
			_hitstop_timer = 0.085
			_shake_strength = maxf(_shake_strength, 14.0)
			_spawn_spark(target_pos, Color(1.0, 0.92, 0.25), 1.5)
			hud.spawn_callout("COUNTER! " + String(res["callout"]), target_pos + Vector2(0, -34), Color(1.0, 0.92, 0.28), true)
		else:
			sfx.play_sfx("hit_heavy" if is_heavy else "hit_light", randf_range(0.94, 1.08))
			_hitstop_timer = 0.055 if is_heavy else 0.025
			_shake_strength = maxf(_shake_strength, 9.5 if is_heavy else 4.5)
			_spawn_spark(target_pos, res["color"], 1.15 if is_heavy else 0.85)
			hud.spawn_callout(res["callout"], target_pos + Vector2(0, -26), res["color"], is_heavy)

func _on_opponent_telegraph(attack_type: String) -> void:
	sfx.play_sfx("telegraph", 1.15 if attack_type == "jab" else 0.92)
	var cue := "左刺拳!" if attack_type == "jab" else ("右重鉤拳! (側腹空門)" if attack_type == "hook" else "深吸氣上鉤拳! (點上腹反擊!)")
	hud.spawn_callout(cue, opponent.global_position + Vector2(0, -235), Color(1.0, 0.88, 0.25), false)

func _on_opponent_strike(attack_type: String, damage: float) -> void:
	var outcome := player.receive_enemy_strike(attack_type, damage)
	match outcome:
		"dodged":
			sfx.play_sfx("counter", 1.25)
			hud.spawn_callout("NICE DODGE! 反擊機會!", Vector2(640, 490), Color(0.4, 1.0, 0.65), true)
		"blocked":
			sfx.play_sfx("hit_guard", 0.85)
			_shake_strength = maxf(_shake_strength, 6.0)
			hud.spawn_callout("GUARDED", Vector2(640, 500), Color(0.5, 0.8, 1.0), false)
		"hit":
			_combo = 0
			sfx.play_sfx("player_hurt")
			_shake_strength = maxf(_shake_strength, 15.0)
			hud.spawn_callout("HIT! -%d" % int(damage), Vector2(640, 490), Color(1.0, 0.25, 0.35), true)
			if player.is_ko:
				sfx.play_sfx("ko_bell", 0.8)
				hud.show_overlay("DOWN! 你被擊倒了...")

func _on_liver_erupted(_intensity: float, _hp_dmg: float) -> void:
	sfx.play_sfx("liver_boom")
	_hitstop_timer = 0.095
	_shake_strength = maxf(_shake_strength, 16.0)
	_spawn_spark(opponent.global_position + Vector2(-42, -55), Color(1.0, 0.18, 0.22), 1.6)

func _on_opponent_ko(reason: String) -> void:
	sfx.play_sfx("ko_bell")
	_hitstop_timer = 0.14
	_shake_strength = 18.0
	hud.show_overlay("K.O.!! 勝利!\n%s" % reason)

func _on_callout_requested(text: String, world_pos: Vector2, color: Color, big: bool) -> void:
	hud.spawn_callout(text, world_pos, color, big)

func _spawn_spark(pos: Vector2, color: Color, scale_mult: float) -> void:
	_sparks.append({
		"pos": pos,
		"color": color,
		"scale": scale_mult,
		"life": 0.22,
		"max_life": 0.22,
	})

func _process(delta: float) -> void:
	# Hitstop freeze frame for juicy arcade impact
	if _hitstop_timer > 0.0:
		_hitstop_timer -= delta
		opponent.set_process(false)
		_update_camera_shake(delta)
		return
	opponent.set_process(true)

	# Update mouse targeting & charge ring
	var mpos := get_global_mouse_position()
	player.mouse_pos = mpos
	var hovered := opponent.rig.update_hover(mpos)
	if hovered != null:
		var info := BodyZone.get_info(hovered.zone_id)
		player.hovered_zone_name = String(info["name_zh"])
		player.hovered_is_guard = bool(info["is_guard"])
		hud.set_hovered_target(player.hovered_zone_name, player.hovered_is_guard)
	else:
		player.hovered_zone_name = ""
		player.hovered_is_guard = false
		hud.set_hovered_target("", false)

	if _left_holding:
		_left_hold_time += delta
		player.charge_ratio = clampf(_left_hold_time / HEAVY_CHARGE_THRESHOLD, 0.0, 1.0)
	else:
		player.charge_ratio = 0.0

	# Hold Space to block
	player.set_blocking(Input.is_action_pressed("block"))

	if _combo_timer > 0.0:
		_combo_timer -= delta
		if _combo_timer <= 0.0:
			_combo = 0

	# Update HUD & sparks
	hud.update_gauges(opponent.physiology, player, _combo)
	_update_camera_shake(delta)
	_update_sparks(delta)
	queue_redraw()

func _update_camera_shake(delta: float) -> void:
	if _shake_strength > 0.1:
		camera.offset = Vector2(
			randf_range(-_shake_strength, _shake_strength),
			randf_range(-_shake_strength, _shake_strength)
		)
		_shake_strength = lerpf(_shake_strength, 0.0, clampf(delta * 14.0, 0.0, 1.0))
	else:
		camera.offset = Vector2.ZERO

func _update_sparks(delta: float) -> void:
	for i in range(_sparks.size() - 1, -1, -1):
		_sparks[i]["life"] -= delta
		if float(_sparks[i]["life"]) <= 0.0:
			_sparks.remove_at(i)

func _draw() -> void:
	# 1. Dramatic Arcade Arena Backdrop
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.08, 0.07, 0.14))

	# Overhead arena spotlight cone
	var cone := PackedVector2Array([
		Vector2(420, 0), Vector2(860, 0), Vector2(1060, 560), Vector2(220, 560)
	])
	draw_colored_polygon(cone, Color(0.95, 0.88, 1.0, 0.06))

	# Crowd silhouette horizon
	draw_rect(Rect2(0, 340, 1280, 175), Color(0.05, 0.05, 0.10))

	# Ring corner posts & ropes
	draw_rect(Rect2(130, 260, 28, 290), Color(0.85, 0.22, 0.30))
	draw_rect(Rect2(1122, 260, 28, 290), Color(0.22, 0.48, 0.90))
	for ry in [315.0, 380.0, 445.0]:
		draw_line(Vector2(144, ry), Vector2(1136, ry), Color(0.92, 0.92, 0.96, 0.65), 6.0)

	# Ring Canvas Mat
	var mat := PackedVector2Array([
		Vector2(110, 515), Vector2(1170, 515), Vector2(1280, 720), Vector2(0, 720)
	])
	draw_colored_polygon(mat, Color(0.18, 0.24, 0.38))
	draw_line(Vector2(110, 515), Vector2(1170, 515), Color(0.96, 0.82, 0.30), 4.0)

	# Impact Starburst Sparks (drawn on top via z_index? Drawn in arena; sparks also clear over opponent)
	for sp in _sparks:
		var ratio := clampf(float(sp["life"]) / float(sp["max_life"]), 0.0, 1.0)
		var r := (28.0 + (1.0 - ratio) * 46.0) * float(sp["scale"])
		var col: Color = sp["color"]
		var draw_col := Color(col.r, col.g, col.b, ratio)
		var pts := PackedVector2Array()
		for i in range(12):
			var a := float(i) * (TAU / 12.0)
			var rad := r if (i % 2 == 0) else r * 0.35
			pts.append(Vector2(sp["pos"]) + Vector2(cos(a) * rad, sin(a) * rad))
		draw_colored_polygon(pts, draw_col)
