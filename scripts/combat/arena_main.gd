class_name ArenaMain
extends Node2D

## Main arcade boxing arena combining Punch-Out!! presentation, mouse-targeted
## anatomical combat, Selective Sakuga Hitstop, impact sparks, micro-zoom, and camera shake.

@onready var opponent: OpponentBoxer = $OpponentBoxer
@onready var player: PlayerForeground = $PlayerForeground
@onready var hud: ArcadeHUD = $ArcadeHUD
@onready var sfx: ArcadeAudioSynth = $ArcadeAudioSynth
@onready var camera: Camera2D = $Camera2D

var hitstop: HitstopController
var vfx_layer: ImpactVFXLayer

var _hitbox_debug: bool = false
var _combo: int = 0
var _combo_timer: float = 0.0
var _shake_strength: float = 0.0
var _zoom_pulse: float = 0.0
var _opp_base_pos: Vector2 = Vector2(640, 382)

# Left-mouse hold-to-charge heavy punch
var _left_holding: bool = false
var _left_hold_time: float = 0.0
const HEAVY_CHARGE_THRESHOLD := 0.24

func _ready() -> void:
	_opp_base_pos = opponent.position
	hitstop = HitstopController.new()
	hitstop.name = "HitstopController"
	add_child(hitstop)
	vfx_layer = ImpactVFXLayer.new()
	vfx_layer.name = "ImpactVFXLayer"
	add_child(vfx_layer)

	opponent.opponent_telegraph.connect(_on_opponent_telegraph)
	opponent.opponent_strike.connect(_on_opponent_strike)
	opponent.callout_requested.connect(_on_callout_requested)
	opponent.physiology.liver_pain_erupted.connect(_on_liver_erupted)
	opponent.physiology.knocked_down.connect(_on_opponent_ko)
	_reset_match()

func _reset_match() -> void:
	opponent.reset_opponent()
	opponent.position = _opp_base_pos
	player.reset_player()
	hud.hide_overlay()
	hitstop.reset()
	_combo = 0
	_combo_timer = 0.0
	_shake_strength = 0.0
	_zoom_pulse = 0.0
	if vfx_layer != null:
		vfx_layer.clear_all()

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

	# Mouse / Touch Tap & Drag attacks (release point = impact landing target!)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_left_holding = true
				_left_hold_time = 0.0
				set_meta("drag_start", get_global_mouse_position())
			else:
				if _left_holding:
					var start_p: Vector2 = get_meta("drag_start", get_global_mouse_position())
					var end_p := get_global_mouse_position()
					var gesture := CombatSpecs.classify_gesture(start_p, end_p, _left_hold_time)
					_left_holding = false
					_left_hold_time = 0.0
					_request_player_punch(gesture["target"], bool(gesture["is_heavy"]))
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_request_player_punch(get_global_mouse_position(), true)

func _request_player_punch(target_pos: Vector2, is_heavy: bool) -> void:
	if hitstop.is_frozen():
		hitstop.buffer_punch(target_pos, is_heavy)
		return
	_attempt_player_punch(target_pos, is_heavy)

func _attempt_player_punch(target_pos: Vector2, is_heavy: bool) -> void:
	# Proposal A + B: Empty background NEVER punches or spends stamina — clicking left/right empty space triggers Dodge!
	if opponent.rig.query_hitbox_at(target_pos) == null:
		var dir := PlayerForeground.DefenseState.DODGE_LEFT if target_pos.x < opponent.position.x else PlayerForeground.DefenseState.DODGE_RIGHT
		player.trigger_dodge(dir)
		sfx.play_sfx("dodge", 1.15)
		return
	if not player.can_punch(is_heavy):
		return
	player.start_punch(target_pos, is_heavy)
	var res := opponent.receive_click_hit(target_pos, is_heavy)
	if res.is_empty():
		return

	var zone_id: int = int(res["zone_id"])
	if res["is_guard"]:
		sfx.play_sfx("hit_guard", 0.92 if is_heavy else 1.08)
		hitstop.trigger("guard_heavy" if is_heavy else "guard_light")
		_shake_strength = maxf(_shake_strength, 5.0 if is_heavy else 2.5)
		_spawn_spark(target_pos, Color(0.45, 0.78, 1.0), 0.75)
		hud.spawn_callout(res["callout"], target_pos + Vector2(0, -24), Color(0.55, 0.85, 1.0), false)
	else:
		_combo += 1
		_combo_timer = 2.0
		var is_counter: bool = res["is_counter"]
		var is_body := zone_id in [BodyZone.ZoneId.UPPER_ABDOMEN, BodyZone.ZoneId.LOWER_ABDOMEN, BodyZone.ZoneId.LIVER_FLANK, BodyZone.ZoneId.SPLEEN_FLANK]
		if is_counter:
			sfx.play_sfx("counter", 1.05)
			sfx.play_sfx("hit_heavy", 1.0)
			hitstop.trigger("counter")
			_shake_strength = maxf(_shake_strength, 14.0)
			_zoom_pulse = 1.0
			_spawn_spark(target_pos, Color(1.0, 0.92, 0.25), 1.5)
			_spawn_sweat_burst(target_pos, 14)
			hud.spawn_callout("COUNTER! " + String(res["callout"]), target_pos + Vector2(0, -34), Color(1.0, 0.92, 0.28), true)
		else:
			sfx.play_sfx("hit_heavy" if is_heavy else "hit_light", randf_range(0.94, 1.08))
			if zone_id == BodyZone.ZoneId.LIVER_FLANK:
				# Stage 1 deceptive dry thud before the dramatic 0.38s delayed 130ms liver eruption!
				hitstop.trigger("liver_hit")
			elif is_heavy:
				hitstop.trigger("heavy_body" if is_body else "heavy_head")
				_zoom_pulse = maxf(_zoom_pulse, 0.85)
			else:
				hitstop.trigger("light")
			_shake_strength = maxf(_shake_strength, 9.5 if is_heavy else 4.5)
			_spawn_spark(target_pos, res["color"], 1.15 if is_heavy else 0.85)
			_spawn_sweat_burst(target_pos, 10 if is_heavy else 5)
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
			hitstop.trigger("guard_heavy")
			_shake_strength = maxf(_shake_strength, 6.0)
			hud.spawn_callout("GUARDED", Vector2(640, 500), Color(0.5, 0.8, 1.0), false)
		"hit":
			_combo = 0
			sfx.play_sfx("player_hurt")
			hitstop.trigger("heavy_head")
			_shake_strength = maxf(_shake_strength, 15.0)
			hud.spawn_callout("HIT! -%d" % int(damage), Vector2(640, 490), Color(1.0, 0.25, 0.35), true)
			if player.is_ko:
				sfx.play_sfx("ko_bell", 0.8)
				hitstop.trigger("ko")
				hud.show_overlay("DOWN! 你被擊倒了...")

func _on_liver_erupted(_intensity: float, _hp_dmg: float) -> void:
	sfx.play_sfx("liver_boom")
	hitstop.trigger("liver_erupt")
	_shake_strength = maxf(_shake_strength, 16.0)
	_zoom_pulse = 1.0
	_spawn_spark(opponent.global_position + Vector2(-42, -55), Color(1.0, 0.18, 0.22), 1.6)
	_spawn_sweat_burst(opponent.global_position + Vector2(-42, -55), 16)

func _on_opponent_ko(reason: String) -> void:
	sfx.play_sfx("ko_bell")
	hitstop.trigger("ko")
	_shake_strength = 18.0
	_zoom_pulse = 1.0
	hud.show_overlay("K.O.!! 勝利!\n%s" % reason)

func _on_callout_requested(text: String, world_pos: Vector2, color: Color, big: bool) -> void:
	hud.spawn_callout(text, world_pos, color, big)

func _spawn_spark(pos: Vector2, color: Color, scale_mult: float) -> void:
	if vfx_layer != null:
		vfx_layer.spawn_spark(pos, color, scale_mult)

func _spawn_sweat_burst(pos: Vector2, count: int) -> void:
	if vfx_layer != null:
		vfx_layer.spawn_sweat_burst(pos, count)

func _process(delta: float) -> void:
	var was_frozen := hitstop.is_frozen()
	hitstop.step(delta)
	var frozen := hitstop.is_frozen()

	player.hitstop_frozen = false
	opponent.set_process(true)
	opponent.position = _opp_base_pos + hitstop.get_victim_tremor_offset()

	# Consume buffered combo punch on the exact frame penetration slow-mo completes!
	if was_frozen and not frozen and hitstop.has_buffered_punch():
		var bp := hitstop.consume_buffered_punch()
		_attempt_player_punch(bp["pos"], bool(bp["is_heavy"]))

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

	player.set_blocking(Input.is_action_pressed("block"))

	if _combo_timer > 0.0:
		_combo_timer -= delta
		if _combo_timer <= 0.0:
			_combo = 0

	hud.update_gauges(opponent.physiology, player, _combo)
	_update_camera_shake(delta)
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
	var target_z := 1.0 + _zoom_pulse * 0.075
	camera.zoom = camera.zoom.lerp(Vector2(target_z, target_z), clampf(delta * 16.0, 0.0, 1.0))
	_zoom_pulse = maxf(0.0, _zoom_pulse - delta * 4.2)

func _draw() -> void:
	# 1. Dramatic Arcade Arena Backdrop
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.08, 0.07, 0.14))

	var cone := PackedVector2Array([
		Vector2(420, 0), Vector2(860, 0), Vector2(1060, 560), Vector2(220, 560)
	])
	draw_colored_polygon(cone, Color(0.95, 0.88, 1.0, 0.06))

	draw_rect(Rect2(0, 340, 1280, 175), Color(0.05, 0.05, 0.10))
	draw_rect(Rect2(130, 260, 28, 290), Color(0.85, 0.22, 0.30))
	draw_rect(Rect2(1122, 260, 28, 290), Color(0.22, 0.48, 0.90))
	for ry in [315.0, 380.0, 445.0]:
		draw_line(Vector2(144, ry), Vector2(1136, ry), Color(0.92, 0.92, 0.96, 0.65), 6.0)

	var mat := PackedVector2Array([
		Vector2(110, 515), Vector2(1170, 515), Vector2(1280, 720), Vector2(0, 720)
	])
	draw_colored_polygon(mat, Color(0.18, 0.24, 0.38))
	draw_line(Vector2(110, 515), Vector2(1170, 515), Color(0.96, 0.82, 0.30), 4.0)

	# 2. Sakuga Impact Frame backdrop dim & flash on Counter / Liver Eruption / KO!
	if hitstop != null:
		var flash_a := hitstop.get_impact_frame_alpha()
		if flash_a > 0.01:
			draw_rect(Rect2(0, 0, 1280, 720), Color(0.02, 0.01, 0.05, 0.45 * flash_a))
			var fc := hitstop.impact_flash_color
			draw_rect(Rect2(0, 0, 1280, 720), Color(fc.r, fc.g, fc.b, 0.24 * flash_a))
