class_name PhysiologyState
extends Node

signal hit_processed(result: Dictionary)
signal liver_pain_erupted(intensity: float, hp_damage: float)
signal winded_triggered()
signal stagger_triggered()
signal dizzy_triggered()
signal guard_broken()
signal knocked_down(reason: String)

const MAX_HP: float = 100.0
const MAX_BREATH: float = 100.0
const MAX_BALANCE: float = 100.0
const MAX_STUN: float = 100.0
const MAX_GUARD: float = 100.0

var hp: float = MAX_HP
var breath: float = MAX_BREATH
var balance: float = MAX_BALANCE
var stun: float = 0.0
var guard_integrity: float = MAX_GUARD

# Continuous respiratory cycle (0..TAU). sin(breath_phase) > 0.35 = deep inhale peak.
var breath_phase: float = 0.0
var breath_rate: float = 2.6
var breath_freeze_timer: float = 0.0

# Status debuff timers
var winded_timer: float = 0.0
var stagger_timer: float = 0.0
var dizzy_timer: float = 0.0
var guard_broken_timer: float = 0.0
var right_power_debuff_timer: float = 0.0
var vision_blur_timer: float = 0.0

# Delayed liver shot agony (realistic ~0.38s neurological delay)
var liver_pain_pending: bool = false
var liver_pain_timer: float = 0.0
var liver_pain_intensity: float = 0.0

var is_ko: bool = false

func reset() -> void:
	hp = MAX_HP
	breath = MAX_BREATH
	balance = MAX_BALANCE
	stun = 0.0
	guard_integrity = MAX_GUARD
	breath_phase = 0.0
	breath_freeze_timer = 0.0
	winded_timer = 0.0
	stagger_timer = 0.0
	dizzy_timer = 0.0
	guard_broken_timer = 0.0
	right_power_debuff_timer = 0.0
	vision_blur_timer = 0.0
	liver_pain_pending = false
	liver_pain_timer = 0.0
	liver_pain_intensity = 0.0
	is_ko = false

func is_inhaling() -> bool:
	return sin(breath_phase) > 0.35

func get_breath_expansion() -> float:
	# 0.0 (exhaled) to 1.0 (inhaled), suppressed when winded
	var amp := 0.35 if winded_timer > 0.0 else 1.0
	return (sin(breath_phase) * 0.5 + 0.5) * amp

func step(delta: float) -> void:
	if is_ko:
		return

	# Breathing oscillation speeds up when low on breath (panting)
	var rate := breath_rate * (1.75 if breath < 35.0 else 1.0)
	breath_phase = fmod(breath_phase + delta * rate, TAU)

	# Tick timers
	if breath_freeze_timer > 0.0:
		breath_freeze_timer = maxf(0.0, breath_freeze_timer - delta)
	else:
		breath = minf(MAX_BREATH, breath + delta * 11.5)

	if winded_timer > 0.0:
		winded_timer = maxf(0.0, winded_timer - delta)
	if stagger_timer > 0.0:
		stagger_timer = maxf(0.0, stagger_timer - delta)
	else:
		balance = minf(MAX_BALANCE, balance + delta * 13.0)

	if dizzy_timer > 0.0:
		dizzy_timer = maxf(0.0, dizzy_timer - delta)
	else:
		stun = maxf(0.0, stun - delta * 9.5)

	if guard_broken_timer > 0.0:
		guard_broken_timer = maxf(0.0, guard_broken_timer - delta)
		if guard_broken_timer == 0.0:
			guard_integrity = 45.0
	else:
		guard_integrity = minf(MAX_GUARD, guard_integrity + delta * 8.0)

	if right_power_debuff_timer > 0.0:
		right_power_debuff_timer = maxf(0.0, right_power_debuff_timer - delta)
	if vision_blur_timer > 0.0:
		vision_blur_timer = maxf(0.0, vision_blur_timer - delta)

	# Process delayed liver agony
	if liver_pain_pending:
		liver_pain_timer -= delta
		if liver_pain_timer <= 0.0:
			_erupt_liver_pain()

func _erupt_liver_pain() -> void:
	liver_pain_pending = false
	var intensity := liver_pain_intensity
	liver_pain_intensity = 0.0
	var burst_hp := 11.0 * intensity
	hp = maxf(0.0, hp - burst_hp)
	breath = maxf(0.0, breath - 28.0 * intensity)
	balance = maxf(0.0, balance - 36.0 * intensity)
	breath_freeze_timer = maxf(breath_freeze_timer, 2.2)
	winded_timer = maxf(winded_timer, 2.0)
	stagger_timer = maxf(stagger_timer, 1.8)
	liver_pain_erupted.emit(intensity, burst_hp)
	if hp <= 0.0 and not is_ko:
		is_ko = true
		knocked_down.emit("LIVER SHOT KO! 肝臟延遲擊倒!")

func apply_hit(zone_id: int, is_heavy: bool, is_counter: bool, opponent_inhaling_attack: bool = false) -> Dictionary:
	var info := BodyZone.get_info(zone_id)
	var base_power := 12.0 if is_heavy else 6.5
	var counter_mult := 1.45 if is_counter else 1.0
	var vulnerable_mult := 1.0
	if winded_timer > 0.0 or stagger_timer > 0.0 or dizzy_timer > 0.0 or guard_broken_timer > 0.0:
		vulnerable_mult = 1.25

	var hp_dmg: float = base_power * float(info["hp_mult"]) * counter_mult * vulnerable_mult
	var breath_dmg: float = float(info["breath_dmg"]) * (1.45 if is_heavy else 1.0) * counter_mult
	var balance_dmg: float = float(info["balance_dmg"]) * (1.45 if is_heavy else 1.0) * counter_mult
	var stun_dmg: float = float(info["stun_dmg"]) * (1.4 if is_heavy else 1.0) * counter_mult
	var guard_dmg: float = float(info["guard_dmg"]) * (1.6 if is_heavy else 1.0)

	var special_callout: String = String(info["callout"])
	var triggered_states: Array[String] = []

	# Unique physiological interactions per anatomical zone
	match zone_id:
		BodyZone.ZoneId.UPPER_ABDOMEN:
			if opponent_inhaling_attack or is_inhaling():
				breath_dmg *= 1.55
				hp_dmg *= 1.2
				special_callout = "INHALE COUNTER! 吸氣心窩岔氣!"
			breath_freeze_timer = maxf(breath_freeze_timer, 2.4 if is_heavy else 1.4)
		BodyZone.ZoneId.LOWER_ABDOMEN:
			if is_counter:
				balance_dmg *= 1.4
				special_callout = "GUT COUNTER! 重心崩潰!"
		BodyZone.ZoneId.LIVER_FLANK:
			liver_pain_pending = true
			liver_pain_timer = 0.38
			var add_int := (1.25 if is_heavy else 0.75) * counter_mult
			liver_pain_intensity = minf(2.0, liver_pain_intensity + add_int)
			triggered_states.append("liver_delayed")
		BodyZone.ZoneId.SPLEEN_FLANK:
			right_power_debuff_timer = maxf(right_power_debuff_timer, 5.0 if is_heavy else 3.0)
			triggered_states.append("right_weakened")
		BodyZone.ZoneId.FACE_CENTER:
			vision_blur_timer = maxf(vision_blur_timer, 3.5 if is_heavy else 2.0)
			triggered_states.append("vision_blur")

	# Apply damage to physiological gauges
	hp = maxf(0.0, hp - hp_dmg)
	breath = maxf(0.0, breath - breath_dmg)
	balance = maxf(0.0, balance - balance_dmg)
	stun = minf(MAX_STUN, stun + stun_dmg)
	if guard_dmg > 0.0:
		guard_integrity = maxf(0.0, guard_integrity - guard_dmg)

	# Check threshold state triggers
	if breath <= 0.0 and winded_timer <= 0.0:
		winded_timer = 2.6
		triggered_states.append("winded")
		winded_triggered.emit()

	if balance <= 0.0 and stagger_timer <= 0.0:
		stagger_timer = 2.2
		balance = 30.0
		triggered_states.append("stagger")
		stagger_triggered.emit()

	if stun >= MAX_STUN and dizzy_timer <= 0.0:
		dizzy_timer = 2.8
		stun = 35.0
		triggered_states.append("dizzy")
		dizzy_triggered.emit()

	if guard_integrity <= 0.0 and guard_broken_timer <= 0.0:
		guard_broken_timer = 2.4
		triggered_states.append("guard_broken")
		guard_broken.emit()

	if hp <= 0.0 and not is_ko:
		is_ko = true
		var ko_reason := "FLASH CHIN KO! 下巴一擊必殺!" if zone_id == BodyZone.ZoneId.CHIN else (
			"SOLAR PLEXUS KO! 窒息擊倒!" if zone_id == BodyZone.ZoneId.UPPER_ABDOMEN else "KNOCKOUT! 擊倒勝利!"
		)
		triggered_states.append("ko")
		knocked_down.emit(ko_reason)

	var result := {
		"zone_id": zone_id,
		"zone_name_zh": info["name_zh"],
		"zone_name_en": info["name_en"],
		"callout": special_callout,
		"color": info["color"],
		"is_guard": info["is_guard"],
		"is_heavy": is_heavy,
		"is_counter": is_counter,
		"hp_dmg": hp_dmg,
		"breath_dmg": breath_dmg,
		"balance_dmg": balance_dmg,
		"stun_dmg": stun_dmg,
		"guard_dmg": guard_dmg,
		"hit_pose": info["hit_pose"],
		"guard_shift": info["guard_shift"],
		"punch_type": info["punch_type"],
		"triggered_states": triggered_states,
	}
	hit_processed.emit(result)
	return result
