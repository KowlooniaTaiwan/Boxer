class_name CombatSpecs
extends RefCounted

## Parametric Boxing Equipment, Body-Size Profiles, and Tap/Drag Gesture Classifier.
## Drives real physical momentum (p = m * v), contact footprint, penetration pressure,
## ribcage Newtonian inertia, and directional punch trajectories (Jab / Uppercut / Hook).

const GLOVE_SPECS: Dictionary = {
	"8oz": {
		"label": "8oz 小巧銳利",
		"visual_r": 50.0,
		"foot_mult": 0.76,
		"pressure_mult": 1.32,
		"mass": 0.78,
		"speed_mult": 1.24,
		"guard_dmg_mult": 0.80,
		"hitstop_mult": 0.88,
	},
	"12oz": {
		"label": "12oz 標準",
		"visual_r": 66.0,
		"foot_mult": 1.00,
		"pressure_mult": 1.00,
		"mass": 1.00,
		"speed_mult": 1.00,
		"guard_dmg_mult": 1.00,
		"hitstop_mult": 1.00,
	},
	"16oz": {
		"label": "16oz 重磅巨拳",
		"visual_r": 84.0,
		"foot_mult": 1.30,
		"pressure_mult": 0.84,
		"mass": 1.35,
		"speed_mult": 0.82,
		"guard_dmg_mult": 1.42,
		"hitstop_mult": 1.22,
	},
}

const FIGHTER_PROFILES: Dictionary = {
	"petite": {
		"label": "嬌小 (0.88x)",
		"scale": 0.88,
		"rib_mass_mult": 0.76,
		"softness_mult": 1.15,
	},
	"standard": {
		"label": "標準 (1.00x)",
		"scale": 1.00,
		"rib_mass_mult": 1.00,
		"softness_mult": 1.00,
	},
	"tall": {
		"label": "高大 (1.14x)",
		"scale": 1.14,
		"rib_mass_mult": 1.32,
		"softness_mult": 0.88,
	},
}

const DRAG_THRESHOLD_PX := 36.0

static func get_glove(key: String) -> Dictionary:
	return GLOVE_SPECS.get(key, GLOVE_SPECS["12oz"])

static func get_fighter(key: String) -> Dictionary:
	return FIGHTER_PROFILES.get(key, FIGHTER_PROFILES["standard"])

static func classify_gesture(start_pos: Vector2, end_pos: Vector2, duration_s: float) -> Dictionary:
	var delta := end_pos - start_pos
	var dist := delta.length()
	if dist < DRAG_THRESHOLD_PX:
		if duration_s >= 0.20:
			var charge_t := clampf((duration_s - 0.20) / 0.55, 0.0, 1.0)
			var use_left := start_pos.x < 640.0
			return {
				"punch_type": "uppercut",
				"is_heavy": true,
				"charge_t": charge_t,
				"dir": Vector2(0.14 if use_left else -0.14, -0.99).normalized(),
				"power": 1.08 + charge_t * 0.57,
				"speed": 0.92 + charge_t * 0.22,
				"target": start_pos,
				"use_left": use_left,
			}
		var jab_t := clampf(duration_s / 0.20, 0.0, 1.0)
		return {
			"punch_type": "jab",
			"is_heavy": false,
			"charge_t": 0.0,
			"dir": Vector2(0.0, -0.25).normalized(),
			"power": 0.72 + jab_t * 0.18,
			"speed": 1.28,
			"target": start_pos,
			"use_left": start_pos.x < 640.0,
		}

	var dir := delta / dist
	var drag_speed := clampf(dist / maxf(duration_s, 0.06) / 950.0, 0.75, 1.50)
	var charge_bonus := minf(0.35, (duration_s - 0.20) * 0.55) if duration_s >= 0.20 else 0.0
	var is_heavy := dist >= 105.0 or duration_s >= 0.20
	var power := clampf(0.85 + (dist / 220.0) * 0.65 + charge_bonus, 0.85, 1.65) * (0.85 + 0.15 * drag_speed)

	var p_type: String
	var use_left: bool
	if delta.y < 0.0 and absf(delta.y) >= absf(delta.x) * 0.75:
		p_type = "uppercut"
		use_left = end_pos.x < 640.0
	elif delta.x >= 0.0:
		p_type = "hook_left"   # Left-to-right swipe = Left Hook!
		use_left = true
	else:
		p_type = "hook_right"  # Right-to-left swipe = Right Hook!
		use_left = false

	return {
		"punch_type": p_type,
		"is_heavy": is_heavy,
		"charge_t": clampf(charge_bonus / 0.35, 0.0, 1.0),
		"dir": dir,
		"power": power,
		"speed": drag_speed,
		"target": end_pos,
		"use_left": use_left,
	}

static func compute_synergy(punch_type: String, zone_id: int) -> Dictionary:
	# Biomechanical punch-type x anatomical-zone synergy multipliers!
	var res := { "dmg_mult": 1.0, "breath_mult": 1.0, "stun_mult": 1.0, "visceral_mult": 1.0, "tag": "" }
	match punch_type:
		"uppercut":
			if zone_id == BodyZone.ZoneId.UPPER_ABDOMEN:
				res["dmg_mult"] = 1.28; res["breath_mult"] = 1.48; res["visceral_mult"] = 1.38
				res["tag"] = "SOLAR UPPERCUT!! 肋下掘穿橫膈膜!"
			elif zone_id == BodyZone.ZoneId.STOMACH:
				res["dmg_mult"] = 1.24; res["breath_mult"] = 1.28; res["visceral_mult"] = 1.46
				res["tag"] = "STOMACH UPPERCUT!! 胃部上頂劇烈乾嘔!"
			elif zone_id == BodyZone.ZoneId.LOWER_ABDOMEN:
				res["dmg_mult"] = 1.22; res["breath_mult"] = 1.25; res["visceral_mult"] = 1.28
				res["tag"] = "GUT UPPERCUT!! 下腹上掘重心崩潰!"
			elif zone_id == BodyZone.ZoneId.LIVER_FLANK:
				res["dmg_mult"] = 1.26; res["breath_mult"] = 1.20; res["visceral_mult"] = 1.45
				res["tag"] = "LIVER UPPERCUT!! 肋下掘入肝臟!"
			elif zone_id == BodyZone.ZoneId.CHIN:
				res["dmg_mult"] = 1.34; res["stun_mult"] = 1.72
				res["tag"] = "CHIN UPPERCUT!! 下巴猛掀腦震盪!"
			elif zone_id == BodyZone.ZoneId.FACE_CENTER:
				res["dmg_mult"] = 1.22; res["stun_mult"] = 1.45
				res["tag"] = "NOSE UPPERCUT!! 鼻樑猛掀淚目!"
			elif zone_id in [BodyZone.ZoneId.TEMPLE_RIGHT, BodyZone.ZoneId.TEMPLE_LEFT]:
				res["dmg_mult"] = 1.20; res["stun_mult"] = 1.48
				res["tag"] = "SIDE UPPERCUT!! 側臉斜掀失衡!"
		"hook_left":
			if zone_id == BodyZone.ZoneId.LIVER_FLANK:
				res["dmg_mult"] = 1.28; res["visceral_mult"] = 1.45
				res["tag"] = "LIVER HOOK! 切入右肋肝臟!"
			elif zone_id in [BodyZone.ZoneId.TEMPLE_RIGHT, BodyZone.ZoneId.CHIN]:
				res["dmg_mult"] = 1.18; res["stun_mult"] = 1.35
				res["tag"] = "LEFT HOOK! 橫掃側臉!"
		"hook_right":
			if zone_id in [BodyZone.ZoneId.SPLEEN_FLANK, BodyZone.ZoneId.STOMACH]:
				res["dmg_mult"] = 1.24; res["visceral_mult"] = 1.35
				res["tag"] = "RIGHT HOOK! 切入左腹胃脾!"
			elif zone_id in [BodyZone.ZoneId.TEMPLE_LEFT, BodyZone.ZoneId.CHIN]:
				res["dmg_mult"] = 1.18; res["stun_mult"] = 1.35
				res["tag"] = "RIGHT HOOK! 橫掃側臉!"
	return res
