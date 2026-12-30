class_name OpponentBoxer
extends Node2D

signal opponent_telegraph(attack_type: String)
signal opponent_strike(attack_type: String, damage: float)
signal callout_requested(text: String, world_pos: Vector2, color: Color, big: bool)

enum AIState {
	IDLE,
	TELEGRAPH,
	STRIKE,
	RECOVER,
	HITSTUN,
	LIVER_AGONY,
	STUNNED,
	KO,
}

@onready var rig: BishoujoRig = $BishoujoRig
@onready var physiology: PhysiologyState = $PhysiologyState

var state: AIState = AIState.IDLE
var state_timer: float = 0.0
var attack_cooldown: float = 1.6
var current_attack: String = ""
var current_guard_pose: String = "idle_balanced"
var guard_shift_timer: float = 0.0
var snes_hit_streak: float = 0.0
var snes_guard_hits: int = 0
var is_snes_retaliation: bool = false

func _ready() -> void:
	if rig == null:
		rig = BishoujoRig.new()
		rig.name = "BishoujoRig"
		add_child(rig)
	if physiology == null:
		physiology = PhysiologyState.new()
		physiology.name = "PhysiologyState"
		add_child(physiology)

	physiology.liver_pain_erupted.connect(_on_liver_pain_erupted)
	physiology.stomach_cramp_erupted.connect(_on_stomach_cramp_erupted)
	physiology.winded_triggered.connect(_on_winded_triggered)
	physiology.stagger_triggered.connect(_on_stagger_triggered)
	physiology.dizzy_triggered.connect(_on_dizzy_triggered)
	physiology.guard_broken.connect(_on_guard_broken)
	physiology.knocked_down.connect(_on_knocked_down)

func reset_opponent() -> void:
	physiology.reset()
	state = AIState.IDLE
	state_timer = 0.0
	attack_cooldown = 1.5
	current_attack = ""
	current_guard_pose = "idle_balanced"
	guard_shift_timer = 0.0
	snes_hit_streak = 0.0
	snes_guard_hits = 0
	is_snes_retaliation = false
	rig.clear_all_dents()
	rig.set_shiver(0.0)
	rig.set_pose("idle_balanced", 18.0)
	rig.set_expression(BishoujoFace.Mood.CONFIDENT)

func is_counter_window() -> bool:
	return state == AIState.TELEGRAPH or state == AIState.RECOVER

func is_inhaling_attack() -> bool:
	return state == AIState.TELEGRAPH and current_attack == "uppercut"

func _process(delta: float) -> void:
	physiology.step(delta)
	_update_ai(delta)
	if rig.torso != null and rig.torso.phys != null:
		rig.torso.phys.core_tension = physiology.get_core_tension(is_counter_window())
		rig.torso.phys.diaphragm_spasm = clampf(physiology.diaphragm_spasm_timer, 0.0, 1.0)
		rig.torso.phys.nausea_spasm = clampf(physiology.nausea_timer * 0.5, 0.0, 1.0)
		var fp := physiology.get_face_physiology()
		var tr_amp := float(fp["eye_tremor"]) * 0.008
		var tr_vec := Vector2(sin(Time.get_ticks_msec() * 0.055), cos(Time.get_ticks_msec() * 0.071)) * tr_amp
		rig.torso.set_face_physiology(float(fp["pallor"]), float(fp["flush"]), tr_vec)
	rig.update_rig(
		delta,
		physiology.get_breath_expansion(),
		physiology.winded_timer > 0.0 or physiology.breath < 35.0,
		physiology.is_ko,
		physiology.lucidity
	)

func _on_stomach_cramp_erupted(intensity: float, _hp_dmg: float) -> void:
	state = AIState.STUNNED
	state_timer = 1.25
	rig.set_pose("stomach_cramp", 15.0)
	rig.set_expression(BishoujoFace.Mood.AB_GAG_HEAVE)
	if rig.shadow_ragdoll != null:
		rig.shadow_ragdoll.trigger_visceral_shock(intensity * 0.65)
	rig.set_shiver(0.65)
	if rig.torso != null:
		rig.torso.queue_abdominal_contraction(0.65, 0.0, 0.65, 0.68, 0.32, 0.0, 1.15)
	callout_requested.emit("STOMACH CRAMP! 胃部反胃絞痛!", global_position + Vector2(36, 40), Color(0.62, 0.95, 0.25), true)

func _update_ai(delta: float) -> void:
	if state == AIState.KO:
		return

	if guard_shift_timer > 0.0:
		guard_shift_timer -= delta
		if guard_shift_timer <= 0.0 and physiology.guard_broken_timer <= 0.0:
			current_guard_pose = "idle_balanced"

	match state:
		AIState.IDLE:
			var desired_pose := "guard_open" if physiology.guard_broken_timer > 0.0 else current_guard_pose
			rig.set_pose(desired_pose, 10.0)
			if physiology.dizzy_timer > 0.0:
				rig.set_expression(BishoujoFace.Mood.DIZZY)
			elif physiology.winded_timer > 0.0:
				rig.set_expression(BishoujoFace.Mood.WINDED)
			elif physiology.vision_blur_timer > 0.0:
				rig.set_expression(BishoujoFace.Mood.TEARY)
			else:
				rig.set_expression(BishoujoFace.Mood.CONFIDENT if physiology.hp > 50.0 else BishoujoFace.Mood.FOCUSED)

			var speed_mult := 0.55 if (physiology.winded_timer > 0.0 or physiology.stagger_timer > 0.0) else 1.0
			attack_cooldown -= delta * speed_mult
			if attack_cooldown <= 0.0 and physiology.guard_broken_timer <= 0.0:
				_begin_telegraph()

		AIState.TELEGRAPH:
			state_timer -= delta
			if state_timer <= 0.0:
				_execute_strike()

		AIState.STRIKE:
			state_timer -= delta
			if state_timer <= 0.0:
				state = AIState.RECOVER
				state_timer = 0.42
				rig.set_pose("idle_balanced", 8.0)

		AIState.RECOVER, AIState.HITSTUN:
			state_timer -= delta
			if state_timer <= 0.0:
				rig.set_shiver(0.0)
				state = AIState.IDLE

		AIState.LIVER_AGONY, AIState.STUNNED:
			state_timer -= delta
			if state_timer <= 0.0:
				rig.set_shiver(0.0)
				state = AIState.IDLE
				attack_cooldown = 1.2

func _begin_telegraph() -> void:
	var roll := randf()
	if roll < 0.36:
		current_attack = "jab"
		state_timer = 0.54
		rig.set_pose("telegraph_jab", 16.0)
		rig.trigger_telegraph_flash(Vector2(68, -110), Color(1.0, 0.90, 0.25))
	elif roll < 0.70:
		current_attack = "hook"
		state_timer = 0.72
		rig.set_pose("telegraph_hook", 14.0)
		rig.trigger_telegraph_flash(Vector2(-86, -108), Color(1.0, 0.65, 0.15))
	else:
		current_attack = "uppercut"
		state_timer = 0.84
		rig.set_pose("telegraph_uppercut", 12.0)
		rig.trigger_telegraph_flash(Vector2(0, -82), Color(1.0, 0.30, 0.35))

	state = AIState.TELEGRAPH
	rig.set_expression(BishoujoFace.Mood.FOCUSED)
	opponent_telegraph.emit(current_attack)

func _execute_strike() -> void:
	state = AIState.STRIKE
	state_timer = 0.24
	var dmg := 12.0
	match current_attack:
		"jab":
			rig.set_pose("strike_jab", 28.0)
			dmg = 10.0
		"hook":
			rig.set_pose("strike_hook", 26.0)
			dmg = 16.0
		"uppercut":
			rig.set_pose("strike_uppercut", 26.0)
			dmg = 20.0

	# Spleen/left-flank hit weakens her right-side heavy punches!
	if physiology.right_power_debuff_timer > 0.0 and current_attack in ["hook", "uppercut"]:
		dmg *= 0.62
	# Vision blur from nose hit slightly softens strikes
	if physiology.vision_blur_timer > 0.0:
		dmg *= 0.82

	attack_cooldown = randf_range(1.35, 2.25)
	opponent_strike.emit(current_attack, dmg)

func receive_click_hit(global_click_pos: Vector2, is_heavy: bool) -> Dictionary:
	if state == AIState.KO:
		return {}
	var hb := rig.query_hitbox_at(global_click_pos)
	if hb == null:
		return {}

	var is_counter: bool = is_counter_window() and not bool(BodyZone.get_info(hb.zone_id)["is_guard"])
	var res := physiology.apply_hit(hb.zone_id, is_heavy, is_counter, is_inhaling_attack())
	var punch_origin := Vector2(490.0 if global_click_pos.x < 640.0 else 790.0, 560.0)
	var punch_dir := (global_click_pos - punch_origin).normalized()
	rig.trigger_zone_impact(hb.zone_id, global_click_pos, is_heavy, punch_dir)

	if not res["is_guard"]:
		snes_guard_hits = 0
		var was_snes_retal: bool = (state == AIState.TELEGRAPH and is_snes_retaliation)
		is_snes_retaliation = false
		if was_snes_retal:
			snes_hit_streak = 0.0
			if rig.shadow_ragdoll != null:
				rig.shadow_ragdoll.willpower = maxf(0.0, rig.shadow_ragdoll.willpower - 22.0)
			res["callout"] = "CROSS-COUNTER!! 雙重反擊截斷!"
			res["is_counter"] = true

		# Cancel enemy attack if countered or hit heavily!
		if state == AIState.TELEGRAPH or is_heavy or res["zone_id"] == BodyZone.ZoneId.UPPER_ABDOMEN:
			state = AIState.HITSTUN
			state_timer = 0.48 if is_heavy else 0.30
			rig.set_pose(res["hit_pose"], 24.0)
			_apply_hit_expression(res["zone_id"])
			_apply_reflexive_guard_shift(res["guard_shift"])

		# SNES Super Punch-Out!! Hit-Reaction Counterattack (Combo Cap Snap-Back!)
		var will_ok: bool = (rig.shadow_ragdoll == null) or (rig.shadow_ragdoll.willpower >= 28.0)
		if not was_snes_retal and not physiology.is_ko and not physiology.liver_pain_pending and physiology.winded_timer <= 0.0 and physiology.dizzy_timer <= 0.0 and physiology.guard_broken_timer <= 0.0 and will_ok:
			snes_hit_streak += 1.5 if is_heavy else 1.0
			if snes_hit_streak >= 2.8:
				snes_hit_streak = 0.0
				is_snes_retaliation = true
				var is_body: bool = res["zone_id"] in [BodyZone.ZoneId.UPPER_ABDOMEN, BodyZone.ZoneId.STOMACH, BodyZone.ZoneId.LOWER_ABDOMEN, BodyZone.ZoneId.LIVER_FLANK, BodyZone.ZoneId.SPLEEN_FLANK]
				state = AIState.TELEGRAPH
				if is_body:
					current_attack = "uppercut"
					state_timer = 0.48
					rig.set_pose("telegraph_uppercut", 18.0)
					rig.trigger_telegraph_flash(Vector2(-75, 40), Color(1.0, 0.32, 0.40))
					callout_requested.emit("SNES 咬牙反擊! 上鉤拳!", global_position + Vector2(0, -230), Color(1.0, 0.42, 0.47), true)
				else:
					current_attack = "hook"
					state_timer = 0.46
					rig.set_pose("telegraph_hook", 18.0)
					rig.trigger_telegraph_flash(Vector2(-95, -20), Color(1.0, 0.68, 0.20))
					callout_requested.emit("SNES 閃身反擊! 右鉤拳!", global_position + Vector2(0, -230), Color(1.0, 0.72, 0.22), true)
				opponent_telegraph.emit(current_attack)
	else:
		# Guard recoil + SNES Guard-Punish Counter Jab after 2 blocked punches!
		rig.set_pose(res["hit_pose"], 22.0)
		if state == AIState.IDLE:
			state = AIState.HITSTUN
			state_timer = 0.16
		var will_ok_g: bool = (rig.shadow_ragdoll == null) or (rig.shadow_ragdoll.willpower >= 28.0)
		if physiology.guard_broken_timer <= 0.0 and physiology.dizzy_timer <= 0.0 and will_ok_g:
			snes_guard_hits += 1
			if snes_guard_hits >= 2 and state != AIState.TELEGRAPH and state != AIState.STRIKE:
				snes_guard_hits = 0
				snes_hit_streak = 0.0
				is_snes_retaliation = true
				current_attack = "jab"
				state = AIState.TELEGRAPH
				state_timer = 0.42
				rig.set_pose("telegraph_jab", 20.0)
				rig.trigger_telegraph_flash(Vector2(105, -20), Color(1.0, 0.87, 0.22))
				callout_requested.emit("SNES 防反! 快速刺拳!", global_position + Vector2(0, -230), Color(1.0, 0.87, 0.22), true)
				opponent_telegraph.emit("jab")

	return res

func _apply_hit_expression(zone_id: int) -> void:
	var high_will: bool = (rig.shadow_ragdoll == null or rig.shadow_ragdoll.willpower >= 55.0) and physiology.lucidity >= 55.0
	match zone_id:
		BodyZone.ZoneId.UPPER_ABDOMEN:
			if physiology.diaphragm_spasm_timer > 0.7:
				rig.set_expression(BishoujoFace.Mood.AB_WHEEZE_LOCK)
			elif physiology.breath < 32.0 or not high_will:
				rig.set_expression(BishoujoFace.Mood.AB_HOLLOW_GASP)
			elif physiology.breath < 68.0:
				rig.set_expression(BishoujoFace.Mood.AB_EXHALE_BURST)
			else:
				rig.set_expression(BishoujoFace.Mood.AB_GRIT)
		BodyZone.ZoneId.STOMACH:
			rig.set_expression(BishoujoFace.Mood.AB_GAG_HEAVE if (physiology.nausea_timer > 0.0 or not high_will) else BishoujoFace.Mood.AB_NAUSEA)
		BodyZone.ZoneId.LOWER_ABDOMEN:
			rig.set_expression(BishoujoFace.Mood.AB_NAUSEA if physiology.balance < 50.0 else BishoujoFace.Mood.AB_EXHALE_BURST)
		BodyZone.ZoneId.LIVER_FLANK, BodyZone.ZoneId.SPLEEN_FLANK:
			rig.set_expression(BishoujoFace.Mood.AB_GRIT if high_will else BishoujoFace.Mood.AB_SHOCK)
		BodyZone.ZoneId.FACE_CENTER:
			rig.set_expression(BishoujoFace.Mood.TEARY)
		BodyZone.ZoneId.CHIN, BodyZone.ZoneId.TEMPLE_LEFT, BodyZone.ZoneId.TEMPLE_RIGHT:
			rig.set_expression(BishoujoFace.Mood.DIZZY)
		_:
			rig.set_expression(BishoujoFace.Mood.AB_GRIT)

func _apply_reflexive_guard_shift(shift: String) -> void:
	match shift:
		"hands_to_face":
			current_guard_pose = "guard_high"
			guard_shift_timer = 2.0
		"hands_to_chest":
			current_guard_pose = "guard_chest"
			guard_shift_timer = 2.0
		"clamp_liver":
			current_guard_pose = "guard_liver"
			guard_shift_timer = 2.2
		"expose_liver", "expose_spleen", "drop_right":
			current_guard_pose = "idle_balanced"
			guard_shift_timer = 0.0

func _on_liver_pain_erupted(intensity: float, _hp_dmg: float) -> void:
	if state == AIState.KO:
		return
	state = AIState.LIVER_AGONY
	state_timer = 1.65
	rig.set_pose("liver_agony", 18.0)
	rig.set_expression(BishoujoFace.Mood.LIVER_AGONY)
	rig.set_shiver(1.0)
	rig.torso.queue_abdominal_contraction(0.45, 1.0, 0.0, 0.55, 0.40, 0.0, 1.45)
	if rig.shadow_ragdoll != null:
		rig.shadow_ragdoll.trigger_visceral_shock(intensity)
	callout_requested.emit("LIVER SHOT!! 延遲劇痛爆發!", global_position + Vector2(-90, -80), Color(1.0, 0.2, 0.25), true)

func _on_winded_triggered() -> void:
	if state == AIState.KO:
		return
	state = AIState.STUNNED
	state_timer = 1.4
	rig.set_pose("solar_plexus", 16.0)
	rig.set_expression(BishoujoFace.Mood.WINDED)
	callout_requested.emit("WINDED! 呼吸中斷!", global_position + Vector2(0, -110), Color(1.0, 0.65, 0.15), true)

func _on_stagger_triggered() -> void:
	if state == AIState.KO:
		return
	state = AIState.STUNNED
	state_timer = 1.35
	rig.set_pose("lower_gut", 18.0)
	rig.set_expression(BishoujoFace.Mood.GRIMACE)
	callout_requested.emit("STAGGER! 膝軟失衡!", global_position + Vector2(0, -40), Color(1.0, 0.85, 0.2), true)

func _on_dizzy_triggered() -> void:
	if state == AIState.KO:
		return
	state = AIState.STUNNED
	state_timer = 1.8
	rig.set_pose("chin_whip", 14.0)
	rig.set_expression(BishoujoFace.Mood.DIZZY)
	callout_requested.emit("DIZZY!! 腦震盪暈眩!", global_position + Vector2(0, -185), Color(1.0, 0.35, 0.85), true)

func _on_guard_broken() -> void:
	if state == AIState.KO:
		return
	current_guard_pose = "guard_open"
	state = AIState.STUNNED
	state_timer = 1.25
	rig.set_pose("guard_open", 20.0)
	rig.set_expression(BishoujoFace.Mood.GRIMACE)
	callout_requested.emit("GUARD BREAK!! 護架崩解!", global_position + Vector2(0, -140), Color(0.35, 0.8, 1.0), true)

func _on_knocked_down(reason: String) -> void:
	state = AIState.KO
	rig.set_shiver(0.0)
	rig.set_pose("ko_down", 8.0)
	rig.set_expression(BishoujoFace.Mood.KO)
	callout_requested.emit(reason, global_position + Vector2(0, -160), Color(1.0, 0.90, 0.25), true)
