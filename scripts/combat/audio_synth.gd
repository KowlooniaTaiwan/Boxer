class_name ArcadeAudioSynth
extends Node

## Pure procedural arcade SFX synthesizer using AudioStreamWAV (no external audio assets required).

const SAMPLE_RATE := 22050
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0

func _ready() -> void:
	for i in range(6):
		var p := AudioStreamPlayer.new()
		p.volume_db = -6.0
		add_child(p)
		_players.append(p)
	_build_all_sfx()

func play_sfx(sfx_name: String, pitch_scale: float = 1.0) -> void:
	if not _streams.has(sfx_name) or _players.is_empty():
		return
	var p := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = _streams[sfx_name]
	p.pitch_scale = pitch_scale
	p.play()

func _build_all_sfx() -> void:
	_streams["hit_light"] = _gen_punch(0.11, 210.0, 65.0, 0.45)
	_streams["hit_heavy"] = _gen_punch(0.20, 155.0, 38.0, 0.72)
	_streams["hit_guard"] = _gen_punch(0.10, 120.0, 80.0, 0.25)
	_streams["counter"] = _gen_chime(0.22, 880.0, 1320.0)
	_streams["telegraph"] = _gen_chime(0.15, 1046.5, 1568.0)
	_streams["liver_boom"] = _gen_punch(0.38, 110.0, 26.0, 0.85)
	_streams["dodge"] = _gen_whoosh(0.14)
	_streams["player_hurt"] = _gen_punch(0.22, 130.0, 42.0, 0.65)
	_streams["ko_bell"] = _gen_chime(0.55, 659.25, 987.77)

func _make_wav(samples: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = samples
	return wav

func _gen_punch(duration: float, f_start: float, f_end: float, noise_mix: float) -> AudioStreamWAV:
	var count := int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(count)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var env := pow(1.0 - t, 2.2)
		var freq := lerpf(f_start, f_end, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var tone := sin(phase)
		var noise := randf_range(-1.0, 1.0) * (1.0 - t)
		var s := (tone * (1.0 - noise_mix) + noise * noise_mix) * env
		data[i] = int(clampf(s * 120.0, -127.0, 127.0)) & 0xFF
	return _make_wav(data)

func _gen_chime(duration: float, f1: float, f2: float) -> AudioStreamWAV:
	var count := int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(count)
	for i in range(count):
		var t := float(i) / float(count)
		var env := pow(1.0 - t, 1.6)
		var sec := float(i) / float(SAMPLE_RATE)
		var s := (sin(TAU * f1 * sec) * 0.55 + sin(TAU * f2 * sec) * 0.45) * env
		data[i] = int(clampf(s * 110.0, -127.0, 127.0)) & 0xFF
	return _make_wav(data)

func _gen_whoosh(duration: float) -> AudioStreamWAV:
	var count := int(duration * SAMPLE_RATE)
	var data := PackedByteArray()
	data.resize(count)
	var prev := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var env := sin(t * PI)
		var raw := randf_range(-1.0, 1.0)
		prev = lerpf(prev, raw, 0.25)
		var s := prev * env * 0.65
		data[i] = int(clampf(s * 120.0, -127.0, 127.0)) & 0xFF
	return _make_wav(data)
