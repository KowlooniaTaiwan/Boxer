class_name HitstopController
extends Node

## Selective Sakuga Hitstop Controller:
## - Tiered freeze durations + post-hitstop slow-motion time-scale ramps
## - High-frequency kinetic victim tremor during freeze (keeps freeze alive!)
## - Slow-mo VFX time scale (0.18x) so sparks & sweat drift cinematically during hitstop
## - Sakuga Impact Frame flash + background dim for Counter / Liver Eruption / KO
## - 0.14s Hitstop Input Buffer so rapid combos never eat player clicks

const TIERS: Dictionary = {
	"guard_light": { "freeze": 0.032, "ramp_from": 1.00, "ramp_dur": 0.00, "tremor": 3.0, "flash": 0.000, "col": Color(0.55, 0.85, 1.0) },
	"guard_heavy": { "freeze": 0.062, "ramp_from": 0.55, "ramp_dur": 0.08, "tremor": 5.2, "flash": 0.000, "col": Color(0.55, 0.85, 1.0) },
	"light":       { "freeze": 0.044, "ramp_from": 0.72, "ramp_dur": 0.06, "tremor": 4.2, "flash": 0.000, "col": Color(1.0, 0.92, 0.70) },
	"heavy_head":  { "freeze": 0.105, "ramp_from": 0.28, "ramp_dur": 0.15, "tremor": 8.2, "flash": 0.020, "col": Color(1.0, 0.55, 0.70) },
	"heavy_body":  { "freeze": 0.135, "ramp_from": 0.20, "ramp_dur": 0.20, "tremor": 9.6, "flash": 0.024, "col": Color(1.0, 0.76, 0.28) },
	"liver_hit":   { "freeze": 0.058, "ramp_from": 0.65, "ramp_dur": 0.08, "tremor": 5.0, "flash": 0.000, "col": Color(1.0, 0.25, 0.28) },
	"liver_erupt": { "freeze": 0.185, "ramp_from": 0.14, "ramp_dur": 0.30, "tremor": 11.5, "flash": 0.044, "col": Color(1.0, 0.18, 0.24) },
	"counter":     { "freeze": 0.165, "ramp_from": 0.16, "ramp_dur": 0.26, "tremor": 10.5, "flash": 0.038, "col": Color(1.0, 0.90, 0.25) },
	"ko":          { "freeze": 0.240, "ramp_from": 0.10, "ramp_dur": 0.45, "tremor": 12.0, "flash": 0.052, "col": Color(1.0, 0.96, 0.85) },
}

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

# 0.14s Hitstop Input Buffer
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
	var f_dur: float = float(cfg["freeze"])
	if f_dur >= freeze_timer:
		freeze_timer = f_dur
		freeze_duration = f_dur
		ramp_from = float(cfg["ramp_from"])
		ramp_duration = float(cfg["ramp_dur"])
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
	_buffer_ttl = 0.22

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

func get_world_time_scale() -> float:
	if freeze_timer > 0.0:
		return 0.0
	if ramp_timer > 0.0 and ramp_duration > 0.0:
		var u := 1.0 - clampf(ramp_timer / ramp_duration, 0.0, 1.0)
		return lerpf(ramp_from, 1.0, u * u)
	return 1.0

func get_vfx_time_scale() -> float:
	if freeze_timer > 0.0:
		return 0.18
	return lerpf(get_world_time_scale(), 1.0, 0.5)

func get_victim_tremor_offset() -> Vector2:
	if freeze_timer <= 0.0 or freeze_duration <= 0.0 or tremor_amp <= 0.0:
		return Vector2.ZERO
	var ratio := clampf(freeze_timer / freeze_duration, 0.0, 1.0)
	var amp := tremor_amp * ratio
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
