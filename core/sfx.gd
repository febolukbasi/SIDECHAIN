class_name Sfx
extends Node
## Short interface and event sounds, generated once at startup.

const RATE := 22050

var _sounds := {}
var _players: Array[AudioStreamPlayer] = []


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	for i in 6:
		var p := AudioStreamPlayer.new()
		p.bus = "Effects"
		add_child(p)
		_players.append(p)
	_make("tick", 0.05, func(t: float, _n: float) -> float: return sin(TAU * 1400 * t) * exp(-t * 90) * 0.5)
	_make("select", 0.16, func(t: float, _n: float) -> float: return (sin(TAU * 660 * t) + sin(TAU * 990 * t) * minf(t * 20, 1)) * exp(-t * 22) * 0.35)
	_make("perfect", 0.6, func(t: float, _n: float) -> float: return (sin(TAU * 1318.5 * t) + 0.6 * sin(TAU * 1975.5 * t) * minf(t * 12, 1)) * exp(-t * 7) * 0.22)
	_make("clip", 0.25, func(t: float, _n: float) -> float: return sin(TAU * (900 + 2400 * t) * t) * exp(-t * 16) * 0.35)
	# A hand dragging a record: noise and tone whose pitch swings down, up, then stops.
	_make("scratch", 0.55, func(t: float, n: float) -> float:
		var swing := sin(t * 17.0) * exp(-t * 2.0)
		return (sin(TAU * 260 * (t + swing * 0.12)) * 0.35 + n * 0.3 * absf(cos(t * 17.0))) * (1.0 - t / 0.55))
	_make("crash", 0.7, func(t: float, n: float) -> float: return (n * exp(-t * 11) + sin(TAU * 70 * t) * exp(-t * 8)) * 0.6)
	_make("count", 0.12, func(t: float, _n: float) -> float: return sin(TAU * 880 * t) * exp(-t * 30) * 0.5)
	_make("horn", 0.5, func(t: float, _n: float) -> float: return (signf(sin(TAU * 392 * t)) + signf(sin(TAU * 494 * t))) * 0.14 * minf(t * 60, 1) * minf((0.5 - t) * 30, 1))
	_make("honk", 0.4, func(t: float, n: float) -> float:
		var f := 300.0 + 90.0 * sin(t * 9.0)
		return clampf(sin(TAU * f * t) * 3.0 + sin(TAU * f * 2.02 * t) * 2.0 + n * 0.4, -1, 1) * 0.35 * minf(t * 50, 1) * minf((0.4 - t) * 14, 1))


func _make(named: String, seconds: float, wave: Callable) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = named.hash()
	var bytes := PackedByteArray()
	bytes.resize(int(seconds * RATE) * 2)
	for i in bytes.size() / 2:
		bytes.encode_s16(i * 2, int(clampf(wave.call(i / float(RATE), rng.randf_range(-1, 1)), -1, 1) * 32000))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	_sounds[named] = wav


func play(named: String, pitch := 1.0) -> void:
	for p in _players:
		if not p.playing:
			p.stream = _sounds[named]
			p.pitch_scale = pitch
			p.play()
			return
