class_name HitstopController
extends Node

## Option B: Smooth Cinematic Penetration Slow-Mo Controller:
## - Continuous slow-motion U-curve (0.26x entry -> 0.11x deep sink climax -> 0.22x..1.0x recoil)
## - Zero camera zoom jump; subtle contact tremor only on first 18% of entry
## - 0.48s Hitstop Input Buffer so rapid combos never eat player clicks

const TIERS: Dictionary = {
	"guard_light": { "freeze": 0.055, "ramp_from": 0.80, "ramp_dur": 0.06, "tremor": 1.8, "flash": 0.000, "col": Color(0.55, 0.85, 1.0) },
	"guard_heavy": { "freeze": 0.135, "ramp_from": 0.36, "ramp_dur": 0.16, "tremor": 2.6, "flash": 0.000, "col": Color(0.55, 0.85, 1.0) },
	"light":       { "freeze": 0.095, "ramp_from": 0.42, "ramp_dur": 0.14, "tremor": 2.0, "flash": 0.000, "col": Color(1.0, 0.92, 0.70) },
	"heavy_head":  { "freeze": 0.250, "ramp_from": 0.24, "ramp_dur": 0.36, "tremor": 2.8, "flash": 0.000, "col": Color(1.0, 0.55, 0.70) },
	"heavy_body":  { "freeze": 0.295, "ramp_from": 0.22, "ramp_dur": 0.42, "tremor": 3.0, "flash": 0.000, "col": Color(1.0, 0.76, 0.28) },
	"uppercut":    { "freeze": 0.330, "ramp_from": 0.20, "ramp_dur": 0.48, "tremor": 3.2, "flash": 0.000, "col": Color(1.0, 0.67, 0.20) },
	"liver_hit":   { "freeze": 0.125, "ramp_from": 0.36, "ramp_dur": 0.18, "tremor": 2.2, "flash": 0.000, "col": Color(1.0, 0.25, 0.28) },
	"liver_erupt": { "freeze": 0.350, "ramp_from": 0.18, "ramp_dur": 0.56, "tremor": 3.5, "flash": 0.000, "col": Color(1.0, 0.18, 0.24) },
	"counter":     { "freeze": 0.340, "ramp_from": 0.20, "ramp_dur": 0.50, "tremor": 3.4, "flash": 0.000, "col": Color(1.0, 0.90, 0.25) },
	"ko":          { "freeze": 0.420, "ramp_from": 0.16, "ramp_dur": 0.65, "tremor": 3.8, "flash": 0.000, "col": Color(1.0, 0.96, 0.85) },
}

var hitstop_scale: float = 1.0
var freeze_timer: float = 0.0
var freeze_duration: float = 0.0
var ramp_timer: float = 0.0
var ramp_duration: float = 0.0
var ramp_from: float = 1.0
var tremor_amp: float = 0.0
var impact_flash_timer: float = 0.0
var impact_flash_dur: float = 0.0
var impact_flash_color: Color = Color(1.0, 0.90, 0.25)
var _tremor_phase: float = 0.0

# 0.48s Hitstop Input Buffer
var _has_buffered_punch: bool = false
var _buffered_pos: Vector2 = Vector2.ZERO
var _buffered_heavy: bool = false
var _buffer_ttl: float = 0.0

func reset() -> void:
	freeze_timer = 0.0
	freeze_duration = 0.0
	ramp_timer = 0.0
	ramp_duration = 0.0
	ramp_from = 1.0
	tremor_amp = 0.0
	impact_flash_timer = 0.0
	impact_flash_dur = 0.0
	_has_buffered_punch = false
	_buffer_ttl = 0.0

func trigger(tier_name: String) -> void:
	var cfg: Dictionary = TIERS.get(tier_name, TIERS["light"])
	var f_dur: float = float(cfg["freeze"]) * hitstop_scale
	var r_dur: float = float(cfg["ramp_dur"]) * hitstop_scale
	if f_dur >= freeze_timer:
		freeze_timer = f_dur
		freeze_duration = f_dur
		ramp_from = float(cfg["ramp_from"])
		ramp_duration = r_dur
		ramp_timer = ramp_duration
		tremor_amp = float(cfg["tremor"])
		var fl: float = float(cfg["flash"])
		if fl > 0.0:
			impact_flash_timer = fl
			impact_flash_dur = fl
			impact_flash_color = cfg["col"]

func buffer_punch(target_pos: Vector2, is_heavy: bool) -> void:
	_has_buffered_punch = true
	_buffered_pos = target_pos
	_buffered_heavy = is_heavy
	_buffer_ttl = 0.48

func has_buffered_punch() -> bool:
	return _has_buffered_punch and _buffer_ttl > 0.0

func consume_buffered_punch() -> Dictionary:
	if not has_buffered_punch():
		return {}
	_has_buffered_punch = false
	_buffer_ttl = 0.0
	return { "pos": _buffered_pos, "is_heavy": _buffered_heavy }

func is_frozen() -> bool:
	return freeze_timer > 0.0

func get_penetration_progress() -> float:
	if freeze_timer <= 0.0 or freeze_duration <= 0.0:
		return -1.0
	return clampf(1.0 - freeze_timer / freeze_duration, 0.0, 1.0)

func get_world_time_scale() -> float:
	if freeze_timer > 0.0 and freeze_duration > 0.0:
		# Smooth cinematic penetration slow-motion U-curve: 0.26x entry -> 0.11x deep sink -> 0.22x exit
		var p := clampf(1.0 - freeze_timer / freeze_duration, 0.0, 1.0)
		var valley := sin(p * PI)
		return 0.26 - 0.15 * valley
	if ramp_timer > 0.0 and ramp_duration > 0.0:
		var u := 1.0 - clampf(ramp_timer / ramp_duration, 0.0, 1.0)
		return lerpf(ramp_from, 1.0, u * u)
	return 1.0

func get_vfx_time_scale() -> float:
	if freeze_timer > 0.0:
		return 0.24
	return lerpf(get_world_time_scale(), 1.0, 0.5)

func get_victim_tremor_offset() -> Vector2:
	if freeze_timer <= 0.0 or freeze_duration <= 0.0 or tremor_amp <= 0.0:
		return Vector2.ZERO
	var p := clampf(1.0 - freeze_timer / freeze_duration, 0.0, 1.0)
	if p >= 0.18:
		return Vector2.ZERO
	var amp := tremor_amp * (1.0 - p / 0.18)
	return Vector2(sin(_tremor_phase * 95.0) * amp, cos(_tremor_phase * 118.0) * amp * 0.55)

func get_impact_frame_alpha() -> float:
	if impact_flash_timer <= 0.0 or impact_flash_dur <= 0.0:
		return 0.0
	return clampf(impact_flash_timer / impact_flash_dur, 0.0, 1.0)

func step(real_delta: float) -> void:
	_tremor_phase += real_delta
	if impact_flash_timer > 0.0:
		impact_flash_timer = maxf(0.0, impact_flash_timer - real_delta)
	if freeze_timer > 0.0:
		freeze_timer = maxf(0.0, freeze_timer - real_delta)
	elif ramp_timer > 0.0:
		ramp_timer = maxf(0.0, ramp_timer - real_delta)
	if _has_buffered_punch:
		_buffer_ttl -= real_delta
		if _buffer_ttl <= 0.0:
			_has_buffered_punch = false
