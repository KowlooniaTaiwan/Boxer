class_name PhysiologyState
extends Node

signal hit_processed(result: Dictionary)
signal liver_pain_erupted(intensity: float, hp_damage: float)
signal stomach_cramp_erupted(intensity: float, hp_damage: float)
signal winded_triggered()
signal stagger_triggered()
signal dizzy_triggered()
signal guard_broken()
signal knockdown_started(kd_num: int, reason: String)
signal knockdown_recovered(kd_num: int, new_hp: float)
signal knocked_down(reason: String)
signal subsystem_tier_changed(sub_id: String, new_tier: int, value: float)

const SUBSYSTEM_IDS: Array[String] = [
	"head", "chest", "solar_plexus", "liver", "stomach", "lower_gut", "arm_left", "arm_right"
]

const MAX_HP: float = 100.0
const MAX_BREATH: float = 100.0
const MAX_BALANCE: float = 100.0
const MAX_STUN: float = 100.0
const MAX_GUARD: float = 100.0
const MAX_LUCIDITY: float = 100.0
const MAX_KNOCKDOWNS: int = 3

var hp: float = MAX_HP
var breath: float = MAX_BREATH
var balance: float = MAX_BALANCE
var stun: float = 0.0
var guard_integrity: float = MAX_GUARD
var lucidity: float = MAX_LUCIDITY # 神智值 (100=清醒專注, 0=缺氧/迷走神經休克斷片)

# Creed Multi-Knockdown 10-Count & Cumulative Wear (3 KDs = Automatic TKO!)
var knockdown_count: int = 0
var is_down_counting: bool = false
var knockdown_count_sec: float = 0.0  # 0..10 referee count
var knockdown_rise_at: float = 6.0
var knockdown_reason: String = ""
var cumulative_wear: float = 0.0      # Persists across knockdowns (0.0 -> 0.35 -> 0.70)

# Dual-channel pain model: A-delta fast sharp pain (0..1) vs C-fiber slow deep visceral pain (0..1)
var fast_pain: float = 0.0
var visceral_pain: float = 0.0

# Continuous respiratory cycle (0..TAU). sin(breath_phase) > 0.35 = deep inhale peak.
var breath_phase: float = 0.0
var breath_rate: float = 2.6
var breath_freeze_timer: float = 0.0
var diaphragm_spasm_timer: float = 0.0

# Status debuff timers
var winded_timer: float = 0.0
var stagger_timer: float = 0.0
var dizzy_timer: float = 0.0
var guard_broken_timer: float = 0.0
var right_power_debuff_timer: float = 0.0
var vision_blur_timer: float = 0.0
var nausea_timer: float = 0.0

# Delayed liver shot agony (~0.38s C-fiber vagal shock)
var liver_pain_pending: bool = false
var liver_pain_timer: float = 0.0
var liver_pain_intensity: float = 0.0

# Delayed stomach visceral cramp (~0.25s C-fiber nausea & dry-heave)
var stomach_pain_pending: bool = false
var stomach_pain_timer: float = 0.0
var stomach_pain_intensity: float = 0.0

# Dynamic physiological face layer outputs (0..1)
var face_pallor: float = 0.0
var face_flush: float = 0.0
var cold_sweat: float = 0.0
var tear_glint: float = 0.0

# Plan 2C: Persistent Localized Damage per ZoneId (0..100: Stage 1=15+, Stage 2=40+, Stage 3=75+)
var zone_damage: Dictionary = {}
# Persistent 4-Organ Internal Trauma System (0..100, reflected directly in idle baseline expression!)
var organ_trauma: Dictionary = { "diaphragm": 0.0, "stomach": 0.0, "liver": 0.0, "spleen_core": 0.0 }
# 8-Subsystem Anatomical Damage System (0..100; Tier 1=40+ Impaired, Tier 2=75+ Critical)
var subsystem_damage: Dictionary = {
	"head": 0.0, "chest": 0.0, "solar_plexus": 0.0, "liver": 0.0,
	"stomach": 0.0, "lower_gut": 0.0, "arm_left": 0.0, "arm_right": 0.0,
}
var subsystem_flash: Dictionary = {
	"head": 0.0, "chest": 0.0, "solar_plexus": 0.0, "liver": 0.0,
	"stomach": 0.0, "lower_gut": 0.0, "arm_left": 0.0, "arm_right": 0.0,
}
var subsystem_tier: Dictionary = {
	"head": 0, "chest": 0, "solar_plexus": 0, "liver": 0,
	"stomach": 0, "lower_gut": 0, "arm_left": 0, "arm_right": 0,
}
# Physiological Retching ("想吐") Condition System
var retch_meter: float = 0.0
var retch_timer: float = 0.0
var post_rise_vuln: float = 0.0

var is_ko: bool = false

func reset() -> void:
	hp = MAX_HP
	breath = MAX_BREATH
	balance = MAX_BALANCE
	stun = 0.0
	guard_integrity = MAX_GUARD
	lucidity = MAX_LUCIDITY
	knockdown_count = 0
	is_down_counting = false
	knockdown_count_sec = 0.0
	knockdown_rise_at = 6.0
	knockdown_reason = ""
	cumulative_wear = 0.0
	fast_pain = 0.0
	visceral_pain = 0.0
	breath_phase = 0.0
	breath_freeze_timer = 0.0
	diaphragm_spasm_timer = 0.0
	winded_timer = 0.0
	stagger_timer = 0.0
	dizzy_timer = 0.0
	guard_broken_timer = 0.0
	right_power_debuff_timer = 0.0
	vision_blur_timer = 0.0
	nausea_timer = 0.0
	liver_pain_pending = false
	liver_pain_timer = 0.0
	liver_pain_intensity = 0.0
	stomach_pain_pending = false
	stomach_pain_timer = 0.0
	stomach_pain_intensity = 0.0
	face_pallor = 0.0
	face_flush = 0.0
	cold_sweat = 0.0
	tear_glint = 0.0
	zone_damage.clear()
	organ_trauma = { "diaphragm": 0.0, "stomach": 0.0, "liver": 0.0, "spleen_core": 0.0 }
	for sub_id in SUBSYSTEM_IDS:
		subsystem_damage[sub_id] = 0.0
		subsystem_flash[sub_id] = 0.0
		subsystem_tier[sub_id] = 0
	retch_meter = 0.0
	retch_timer = 0.0
	post_rise_vuln = 0.0
	is_ko = false

func add_retch_pressure(amount: float) -> bool:
	if is_ko or is_down_counting or retch_timer > 0.0:
		return false
	retch_meter = minf(100.0, retch_meter + amount)
	if retch_meter >= 100.0:
		retch_meter = 38.0
		retch_timer = 1.48
		nausea_timer = maxf(nausea_timer, 2.2)
		face_pallor = maxf(face_pallor, 0.92)
		cold_sweat = maxf(cold_sweat, 0.85)
		return true
	return false

func apply_organ_trauma(zone_id: int, power: float = 1.0, is_counter: bool = false) -> void:
	var base := 18.5 * clampf(power, 0.5, 1.5) * (1.3 if is_counter else 1.0)
	match zone_id:
		BodyZone.ZoneId.UPPER_ABDOMEN:
			organ_trauma["diaphragm"] = minf(100.0, float(organ_trauma["diaphragm"]) + base * 1.15)
			organ_trauma["stomach"] = minf(100.0, float(organ_trauma["stomach"]) + base * 0.25)
		BodyZone.ZoneId.NAVEL_CENTER:
			organ_trauma["diaphragm"] = minf(100.0, float(organ_trauma["diaphragm"]) + base * 0.55)
			organ_trauma["stomach"] = minf(100.0, float(organ_trauma["stomach"]) + base * 0.55)
			organ_trauma["spleen_core"] = minf(100.0, float(organ_trauma["spleen_core"]) + base * 0.45)
		BodyZone.ZoneId.STOMACH:
			organ_trauma["stomach"] = minf(100.0, float(organ_trauma["stomach"]) + base * 1.22)
			organ_trauma["diaphragm"] = minf(100.0, float(organ_trauma["diaphragm"]) + base * 0.24)
		BodyZone.ZoneId.LIVER_FLANK:
			organ_trauma["liver"] = minf(100.0, float(organ_trauma["liver"]) + base * 1.28)
			organ_trauma["diaphragm"] = minf(100.0, float(organ_trauma["diaphragm"]) + base * 0.20)
		BodyZone.ZoneId.SPLEEN_FLANK:
			organ_trauma["spleen_core"] = minf(100.0, float(organ_trauma["spleen_core"]) + base * 1.12)
			organ_trauma["stomach"] = minf(100.0, float(organ_trauma["stomach"]) + base * 0.25)
		BodyZone.ZoneId.LOWER_ABDOMEN, BodyZone.ZoneId.OBLIQUE_LOW:
			organ_trauma["spleen_core"] = minf(100.0, float(organ_trauma["spleen_core"]) + base * 0.96)
			organ_trauma["liver"] = minf(100.0, float(organ_trauma["liver"]) + base * 0.18)
		BodyZone.ZoneId.CHEST_STERNUM:
			organ_trauma["diaphragm"] = minf(100.0, float(organ_trauma["diaphragm"]) + base * 0.52)

func get_idle_organ_mood() -> int:
	var best_key := ""
	var best_val := 27.9
	for k in organ_trauma.keys():
		var v := float(organ_trauma[k])
		if v > best_val:
			best_val = v
			best_key = k
	if best_key == "":
		return BishoujoFace.Mood.CONFIDENT
	if best_key == "stomach":
		return BishoujoFace.Mood.AB_GAG_HEAVE if best_val >= 65.0 else BishoujoFace.Mood.AB_NAUSEA
	if best_key == "diaphragm":
		return BishoujoFace.Mood.AB_WHEEZE_LOCK if best_val >= 65.0 else BishoujoFace.Mood.AB_GASP
	if best_key == "liver":
		return BishoujoFace.Mood.AB_SHOCK if best_val >= 65.0 else BishoujoFace.Mood.AB_GRIT
	return BishoujoFace.Mood.AB_HOLLOW_GASP if best_val >= 65.0 else BishoujoFace.Mood.AB_GRIT

static func get_knockdown_style(zone_id: int) -> String:
	# 5 Abdominal Slow-Motion Knockdowns + 2 Head Slow-Motion Knockdowns
	match zone_id:
		BodyZone.ZoneId.UPPER_ABDOMEN, BodyZone.ZoneId.CHEST_STERNUM:
			return "kd_solar_collapse"
		BodyZone.ZoneId.LIVER_FLANK:
			return "kd_liver_delay_drop"
		BodyZone.ZoneId.STOMACH:
			return "kd_stomach_heave_fold"
		BodyZone.ZoneId.NAVEL_CENTER:
			return "kd_navel_blowback"
		BodyZone.ZoneId.LOWER_ABDOMEN, BodyZone.ZoneId.SPLEEN_FLANK, BodyZone.ZoneId.OBLIQUE_LOW:
			return "kd_lower_buckle"
		BodyZone.ZoneId.TEMPLE_LEFT, BodyZone.ZoneId.TEMPLE_RIGHT:
			return "kd_head_temple_spin"
		_:
			return "kd_head_chin_lift"

func record_zone_damage(zone_id: int, amount: float) -> float:
	var prev := float(zone_damage.get(zone_id, 0.0))
	var next_val := clampf(prev + amount, 0.0, 100.0)
	zone_damage[zone_id] = next_val
	return next_val

func get_zone_damage_stage(zone_id: int) -> int:
	var val := float(zone_damage.get(zone_id, 0.0))
	if val >= 75.0:
		return 3
	elif val >= 40.0:
		return 2
	elif val >= 15.0:
		return 1
	return 0

static func map_zone_to_subsystem(zone_id: int) -> Dictionary:
	match zone_id:
		BodyZone.ZoneId.CHIN:
			return { "primary": "head", "mult": 1.25 }
		BodyZone.ZoneId.FACE_CENTER:
			return { "primary": "head", "mult": 0.95 }
		BodyZone.ZoneId.TEMPLE_LEFT, BodyZone.ZoneId.TEMPLE_RIGHT:
			return { "primary": "head", "mult": 1.15 }
		BodyZone.ZoneId.CHEST_STERNUM:
			return { "primary": "chest", "mult": 1.05, "splash": "solar_plexus", "splash_mult": 0.30 }
		BodyZone.ZoneId.CHEST_SOFT_R, BodyZone.ZoneId.CHEST_SOFT_L:
			return { "primary": "chest", "mult": 0.95 }
		BodyZone.ZoneId.UPPER_ABDOMEN:
			return { "primary": "solar_plexus", "mult": 1.18, "splash": "chest", "splash_mult": 0.22 }
		BodyZone.ZoneId.NAVEL_CENTER:
			return { "primary": "solar_plexus", "mult": 0.85, "splash": "lower_gut", "splash_mult": 0.45 }
		BodyZone.ZoneId.LIVER_FLANK:
			return { "primary": "liver", "mult": 1.22, "splash": "solar_plexus", "splash_mult": 0.18 }
		BodyZone.ZoneId.STOMACH:
			return { "primary": "stomach", "mult": 1.20, "splash": "solar_plexus", "splash_mult": 0.20 }
		BodyZone.ZoneId.SPLEEN_FLANK:
			return { "primary": "stomach", "mult": 1.05, "splash": "lower_gut", "splash_mult": 0.22 }
		BodyZone.ZoneId.LOWER_ABDOMEN:
			return { "primary": "lower_gut", "mult": 1.15 }
		BodyZone.ZoneId.OBLIQUE_LOW:
			return { "primary": "lower_gut", "mult": 1.00, "splash": "stomach", "splash_mult": 0.25 }
		BodyZone.ZoneId.GUARD_LEFT:
			return { "primary": "arm_left", "mult": 0.82 }
		BodyZone.ZoneId.SHOULDER_LEFT:
			return { "primary": "arm_left", "mult": 0.92 }
		BodyZone.ZoneId.GUARD_RIGHT:
			return { "primary": "arm_right", "mult": 0.82 }
		BodyZone.ZoneId.SHOULDER_RIGHT:
			return { "primary": "arm_right", "mult": 0.92 }
		_:
			return { "primary": "solar_plexus", "mult": 1.0 }

func apply_subsystem_damage(sub_id: String, amount: float) -> float:
	if not subsystem_damage.has(sub_id) or amount <= 0.0:
		return 0.0
	var next_val := clampf(float(subsystem_damage[sub_id]) + amount, 0.0, 100.0)
	subsystem_damage[sub_id] = next_val
	subsystem_flash[sub_id] = 1.0
	var prev_tier: int = int(subsystem_tier.get(sub_id, 0))
	var next_tier: int = 2 if next_val >= 75.0 else (1 if next_val >= 40.0 else 0)
	if next_tier > prev_tier:
		subsystem_tier[sub_id] = next_tier
		subsystem_tier_changed.emit(sub_id, next_tier, next_val)
	return next_val

func apply_zone_to_subsystems(zone_id: int, base_amount: float) -> void:
	var mapping := map_zone_to_subsystem(zone_id)
	apply_subsystem_damage(String(mapping["primary"]), base_amount * float(mapping["mult"]))
	if mapping.has("splash"):
		apply_subsystem_damage(String(mapping["splash"]), base_amount * float(mapping.get("splash_mult", 0.25)))

func get_subsystem_modifiers() -> Dictionary:
	var h := float(subsystem_damage.get("head", 0.0)) / 100.0
	var ch := float(subsystem_damage.get("chest", 0.0)) / 100.0
	var sp := float(subsystem_damage.get("solar_plexus", 0.0)) / 100.0
	var lv := float(subsystem_damage.get("liver", 0.0)) / 100.0
	var st := float(subsystem_damage.get("stomach", 0.0)) / 100.0
	var lg := float(subsystem_damage.get("lower_gut", 0.0)) / 100.0
	var al := float(subsystem_damage.get("arm_left", 0.0)) / 100.0
	var ar := float(subsystem_damage.get("arm_right", 0.0)) / 100.0
	var avg_dmg := (h + ch + sp + lv + st + lg + al + ar) / 8.0
	return {
		"focus_regen_mult": maxf(0.45, 1.0 - h * 0.45),
		"stun_taken_mult": 1.0 + h * 0.40,
		"brace_cap_mult": maxf(0.45, 1.0 - h * 0.22 - sp * 0.28),
		"breath_regen_mult": maxf(0.38, 1.0 - ch * 0.30 - sp * 0.32),
		"balance_regen_mult": maxf(0.40, 1.0 - lg * 0.55),
		"guard_regen_mult": maxf(0.45, 1.0 - (al + ar) * 0.26),
		"left_arm_mult": maxf(0.62, 1.0 - al * 0.34),
		"right_arm_mult": maxf(0.62, 1.0 - ar * 0.34),
		"liver_shock_mult": 1.0 + lv * 0.35,
		"retch_mult": 1.0 + st * 0.45,
		"cadence_mult": maxf(0.65, 1.0 - lg * 0.28),
		"overall_integrity": roundi((1.0 - avg_dmg) * 100.0),
	}

func is_inhaling() -> bool:
	return sin(breath_phase) > 0.35

func get_breath_expansion() -> float:
	# 0.0 (exhaled) to 1.0 (inhaled), locked inward when diaphragm is in spasm!
	if diaphragm_spasm_timer > 0.0:
		return 0.08
	var amp := 0.35 if winded_timer > 0.0 else 1.0
	return (sin(breath_phase) * 0.5 + 0.5) * amp

func get_core_tension(is_attacking_or_recovering: bool = false) -> float:
	# Dynamic Rectus Abdominis muscle tension (1.0 = braced athlete abs, 0.0 = relaxed/compromised soft belly!)
	if is_ko or is_down_counting or winded_timer > 0.0 or diaphragm_spasm_timer > 0.0 or stagger_timer > 0.0 or nausea_timer > 0.0 or dizzy_timer > 0.0:
		return 0.08
	if is_attacking_or_recovering or is_inhaling():
		return 0.20
	var luc_factor := clampf(lucidity / 100.0, 0.15, 1.0)
	var wear_pen := 1.0 - cumulative_wear * 0.42
	return clampf(0.86 * luc_factor * wear_pen * (1.0 - visceral_pain * 0.75), 0.10, 0.92)

func get_face_physiology() -> Dictionary:
	var eye_tremor := clampf((1.0 - lucidity / 100.0) * 0.8 + visceral_pain * 0.65 + fast_pain * 0.35 + cumulative_wear * 0.25, 0.0, 1.0)
	return {
		"pallor": face_pallor,
		"flush": face_flush,
		"cold_sweat": maxf(cold_sweat, cumulative_wear * 0.65),
		"tear_glint": tear_glint,
		"eye_tremor": eye_tremor,
		"lucidity": lucidity,
	}

func step(delta: float) -> void:
	if is_ko:
		return

	if is_down_counting:
		knockdown_count_sec += delta * 1.45 # Arcade-paced 10-count (~6.9s full 10 count)
		if knockdown_rise_at < 10.0 and knockdown_count_sec >= knockdown_rise_at:
			# Struggles back up before the 10-count with cumulative wear & lower recovery HP!
			is_down_counting = false
			cumulative_wear = minf(0.85, cumulative_wear + 0.35)
			hp = 58.0 if knockdown_count == 1 else 38.0
			breath = 65.0 if knockdown_count == 1 else 52.0
			balance = 72.0
			stun = 15.0
			guard_integrity = 70.0 if knockdown_count == 1 else 55.0
			lucidity = maxf(lucidity, 55.0 if knockdown_count == 1 else 38.0)
			visceral_pain = minf(visceral_pain, 0.35)
			cold_sweat = maxf(cold_sweat, 0.45 * float(knockdown_count))
			knockdown_recovered.emit(knockdown_count, hp)
		elif knockdown_count_sec >= 10.0:
			is_down_counting = false
			is_ko = true
			knocked_down.emit("10-COUNT K.O.!! " + knockdown_reason)
		return

	# Breathing oscillation speeds up when low on breath or heavily worn (panting), stalls during diaphragm spasm
	if diaphragm_spasm_timer > 0.0:
		diaphragm_spasm_timer = maxf(0.0, diaphragm_spasm_timer - delta)
	else:
		var rate := breath_rate * (1.75 if breath < 35.0 else (1.0 + cumulative_wear * 0.55))
		breath_phase = fmod(breath_phase + delta * rate, TAU)

	# Decay dual-channel pain (fast A-delta fades quickly; slow C-fiber visceral pain lingers!)
	fast_pain = maxf(0.0, fast_pain - delta * 2.2)
	visceral_pain = maxf(0.0, visceral_pain - delta * 0.32)

	# Decay subsystem hit flashes and apply subsystem regen modifiers
	for sub_id in SUBSYSTEM_IDS:
		var fl := float(subsystem_flash.get(sub_id, 0.0))
		if fl > 0.0:
			subsystem_flash[sub_id] = maxf(0.0, fl - delta * 2.8)
	var sub_mod := get_subsystem_modifiers()

	# Tick timers
	if breath_freeze_timer > 0.0:
		breath_freeze_timer = maxf(0.0, breath_freeze_timer - delta)
	else:
		breath = minf(MAX_BREATH, breath + delta * 11.5 * float(sub_mod["breath_regen_mult"]))

	if winded_timer > 0.0:
		winded_timer = maxf(0.0, winded_timer - delta)
	if stagger_timer > 0.0:
		stagger_timer = maxf(0.0, stagger_timer - delta)
	else:
		balance = minf(MAX_BALANCE, balance + delta * 13.0 * float(sub_mod["balance_regen_mult"]))

	if dizzy_timer > 0.0:
		dizzy_timer = maxf(0.0, dizzy_timer - delta)
	else:
		stun = maxf(0.0, stun - delta * 9.5)

	if guard_broken_timer > 0.0:
		guard_broken_timer = maxf(0.0, guard_broken_timer - delta)
		if guard_broken_timer == 0.0:
			guard_integrity = 45.0
	else:
		guard_integrity = minf(MAX_GUARD, guard_integrity + delta * 8.0 * float(sub_mod["guard_regen_mult"]))

	if right_power_debuff_timer > 0.0:
		right_power_debuff_timer = maxf(0.0, right_power_debuff_timer - delta)
	if vision_blur_timer > 0.0:
		vision_blur_timer = maxf(0.0, vision_blur_timer - delta)
	if nausea_timer > 0.0:
		nausea_timer = maxf(0.0, nausea_timer - delta)

	# Hypoxia & visceral shock drain Lucidity (神智), otherwise recover slowly
	if breath < 22.0 or diaphragm_spasm_timer > 0.0:
		lucidity = maxf(0.0, lucidity - delta * 9.0)
	elif visceral_pain > 0.45:
		lucidity = maxf(0.0, lucidity - delta * 6.0)
	elif dizzy_timer <= 0.0:
		lucidity = minf(MAX_LUCIDITY, lucidity + delta * 6.5)

	# Process delayed liver agony (0.38s C-fiber vagal shock)
	if liver_pain_pending:
		liver_pain_timer -= delta
		# Pre-eruption autonomic dread: face turns pale right before shock erupts!
		if liver_pain_timer < 0.18:
			face_pallor = maxf(face_pallor, 0.55)
		if liver_pain_timer <= 0.0:
			_erupt_liver_pain()

	# Process delayed stomach nausea cramp (0.25s C-fiber visceral pain)
	if stomach_pain_pending:
		stomach_pain_timer -= delta
		if stomach_pain_timer <= 0.0:
			_erupt_stomach_cramp()

	# Smoothly update dynamic facial physiology layers
	var target_pallor := clampf(visceral_pain * 0.85 + (0.45 if nausea_timer > 0.0 else 0.0) + cumulative_wear * 0.22, 0.0, 1.0)
	var target_flush := clampf((1.0 - breath / 100.0) * 0.78 + (0.35 if winded_timer > 0.0 else 0.0) + cumulative_wear * 0.25, 0.0, 1.0) * (1.0 - target_pallor * 0.65)
	var target_sweat := clampf(visceral_pain * 0.90 + (1.0 - lucidity / 100.0) * 0.65 + (0.45 if nausea_timer > 0.0 else 0.0) + cumulative_wear * 0.55, 0.0, 1.0)
	var target_tear := clampf((0.92 if vision_blur_timer > 0.0 else 0.0) + (0.55 if diaphragm_spasm_timer > 0.0 else 0.0) + visceral_pain * 0.50, 0.0, 1.0)
	face_pallor = lerpf(face_pallor, target_pallor, clampf(delta * 5.0, 0.0, 1.0))
	face_flush = lerpf(face_flush, target_flush, clampf(delta * 4.0, 0.0, 1.0))
	cold_sweat = lerpf(cold_sweat, target_sweat, clampf(delta * 3.5, 0.0, 1.0))
	tear_glint = lerpf(tear_glint, target_tear, clampf(delta * 6.0, 0.0, 1.0))

func _trigger_knockdown(reason: String) -> void:
	if is_ko or is_down_counting:
		return
	knockdown_count += 1
	knockdown_reason = reason
	if knockdown_count >= MAX_KNOCKDOWNS:
		is_ko = true
		knocked_down.emit("3-KNOCKDOWN T.K.O.!! " + reason)
		return
	is_down_counting = true
	knockdown_count_sec = 0.0
	# If lucidity & visceral pain are completely shattered, she cannot beat the 10-count!
	if lucidity < 12.0 and visceral_pain > 0.72:
		knockdown_rise_at = 11.0
	else:
		knockdown_rise_at = (5.4 if knockdown_count == 1 else 7.6) + visceral_pain * 1.1
	knockdown_started.emit(knockdown_count, reason)

func _erupt_liver_pain() -> void:
	liver_pain_pending = false
	var sub_mod := get_subsystem_modifiers()
	var intensity := liver_pain_intensity * float(sub_mod["liver_shock_mult"])
	liver_pain_intensity = 0.0
	apply_subsystem_damage("liver", 10.0 * intensity)
	var burst_hp := 11.0 * intensity
	hp = maxf(0.0, hp - burst_hp)
	breath = maxf(0.0, breath - 28.0 * intensity)
	balance = maxf(0.0, balance - 36.0 * intensity)
	lucidity = maxf(0.0, lucidity - 28.0 * intensity)
	visceral_pain = minf(1.0, visceral_pain + 0.85 * intensity)
	face_pallor = 1.0
	cold_sweat = 1.0
	breath_freeze_timer = maxf(breath_freeze_timer, 2.2)
	diaphragm_spasm_timer = maxf(diaphragm_spasm_timer, 1.4)
	winded_timer = maxf(winded_timer, 2.0)
	stagger_timer = maxf(stagger_timer, 1.8)
	liver_pain_erupted.emit(intensity, burst_hp)
	if hp <= 0.0:
		_trigger_knockdown("LIVER SHOT DOWN! 肝臟延遲擊倒!")

func _erupt_stomach_cramp() -> void:
	stomach_pain_pending = false
	var intensity := stomach_pain_intensity
	stomach_pain_intensity = 0.0
	apply_subsystem_damage("stomach", 8.0 * intensity)
	var burst_hp := 6.5 * intensity
	hp = maxf(0.0, hp - burst_hp)
	breath = maxf(0.0, breath - 18.0 * intensity)
	lucidity = maxf(0.0, lucidity - 16.0 * intensity)
	visceral_pain = minf(1.0, visceral_pain + 0.62 * intensity)
	nausea_timer = maxf(nausea_timer, 2.6 * intensity)
	breath_freeze_timer = maxf(breath_freeze_timer, 1.3)
	stomach_cramp_erupted.emit(intensity, burst_hp)
	if hp <= 0.0:
		_trigger_knockdown("STOMACH DOWN! 胃部絞痛擊倒!")

func apply_hit(zone_id: int, is_heavy: bool, is_counter: bool, opponent_inhaling_attack: bool = false) -> Dictionary:
	var info := BodyZone.get_info(zone_id)
	var sub_mod := get_subsystem_modifiers()
	var base_power := 12.0 if is_heavy else 6.5
	var counter_mult := 1.45 if is_counter else 1.0
	var vulnerable_mult := 1.0
	if winded_timer > 0.0 or stagger_timer > 0.0 or dizzy_timer > 0.0 or guard_broken_timer > 0.0 or nausea_timer > 0.0:
		vulnerable_mult = 1.25

	var sub_base := (21.0 if is_heavy else 12.0) * counter_mult
	apply_zone_to_subsystems(zone_id, sub_base)

	var hp_dmg: float = base_power * float(info["hp_mult"]) * counter_mult * vulnerable_mult
	var breath_dmg: float = float(info["breath_dmg"]) * (1.45 if is_heavy else 1.0) * counter_mult
	var balance_dmg: float = float(info["balance_dmg"]) * (1.45 if is_heavy else 1.0) * counter_mult
	var stun_dmg: float = float(info["stun_dmg"]) * (1.4 if is_heavy else 1.0) * counter_mult * float(sub_mod["stun_taken_mult"])
	var guard_dmg: float = float(info["guard_dmg"]) * (1.6 if is_heavy else 1.0)

	var special_callout: String = String(info["callout"])
	var triggered_states: Array[String] = []

	if not bool(info["is_guard"]):
		fast_pain = minf(1.0, fast_pain + (0.72 if is_heavy else 0.42))

	# Unique physiological interactions per anatomical zone
	match zone_id:
		BodyZone.ZoneId.UPPER_ABDOMEN:
			if opponent_inhaling_attack or is_inhaling():
				breath_dmg *= 1.55
				hp_dmg *= 1.2
				special_callout = "INHALE COUNTER! 吸氣心窩岔氣!"
				diaphragm_spasm_timer = maxf(diaphragm_spasm_timer, 1.85)
			else:
				diaphragm_spasm_timer = maxf(diaphragm_spasm_timer, 1.2 if is_heavy else 0.55)
			breath_freeze_timer = maxf(breath_freeze_timer, 2.4 if is_heavy else 1.4)
			lucidity = maxf(0.0, lucidity - (14.0 if is_heavy else 7.0))
		BodyZone.ZoneId.STOMACH:
			stomach_pain_pending = true
			stomach_pain_timer = 0.25
			var add_st := (1.15 if is_heavy else 0.70) * counter_mult
			stomach_pain_intensity = minf(1.8, stomach_pain_intensity + add_st)
			triggered_states.append("stomach_delayed")
		BodyZone.ZoneId.LOWER_ABDOMEN:
			if is_counter:
				balance_dmg *= 1.4
				special_callout = "GUT COUNTER! 重心崩潰!"
			visceral_pain = minf(1.0, visceral_pain + (0.28 if is_heavy else 0.14))
			lucidity = maxf(0.0, lucidity - (9.0 if is_heavy else 4.0))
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
			tear_glint = 1.0
			triggered_states.append("vision_blur")
		BodyZone.ZoneId.CHIN, BodyZone.ZoneId.TEMPLE_LEFT, BodyZone.ZoneId.TEMPLE_RIGHT:
			lucidity = maxf(0.0, lucidity - (20.0 if is_heavy else 10.0) * counter_mult)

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
		lucidity = maxf(0.0, lucidity - 22.0)
		triggered_states.append("dizzy")
		dizzy_triggered.emit()

	if guard_integrity <= 0.0 and guard_broken_timer <= 0.0:
		guard_broken_timer = 2.4
		triggered_states.append("guard_broken")
		guard_broken.emit()

	if hp <= 0.0 and not is_ko and not is_down_counting:
		var kd_reason := "FLASH CHIN DOWN! 下巴重擊倒地!" if zone_id == BodyZone.ZoneId.CHIN else (
			"SOLAR PLEXUS DOWN! 窒息倒地!" if zone_id == BodyZone.ZoneId.UPPER_ABDOMEN else "KNOCKDOWN! 擊倒!"
		)
		triggered_states.append("knockdown")
		_trigger_knockdown(kd_reason)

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
