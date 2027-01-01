class_name CarSound
extends Node3D
## Engine, tire and wind sounds, generated at startup and pitched live.

const RATE := 22050
const ENGINE_LOOP_RPM := 3000.0

var car: Car
var _pull: AudioStreamPlayer3D
var _coast: AudioStreamPlayer3D
var _squeal: AudioStreamPlayer3D
var _wind: AudioStreamPlayer3D
var _load := 0.0


func _ready() -> void:
	car = get_parent()
	# Half-order harmonics of the crank; every fourth is a firing pulse of a four-cylinder.
	var pull := {}
	var coast := {}
	for n in range(1, 33):
		var beat := 1.0 if n % 4 == 0 else 0.35 if n % 2 == 0 else 0.16
		pull[n * 25] = beat / pow(n, 0.55)
		coast[n * 25] = beat / pow(n, 1.15)
	_pull = _player(_tones(pull, 0.4, 1), "Engine")
	_coast = _player(_tones(coast, 0.4, 2), "Engine")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var squeal := {}
	for i in 36:
		squeal[int(rng.randfn(880, 70))] = rng.randf_range(0.3, 1)
	_squeal = _player(_tones(squeal, 1.0, 3), "Tires")
	var wind := {}
	for i in 60:
		var f := rng.randi_range(60, 900)
		wind[f] = 120.0 / (120.0 + f)
	_wind = _player(_tones(wind, 1.0, 4), "Wind")


func _player(stream: AudioStreamWAV, bus: String) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.bus = bus
	p.unit_size = 12.0
	p.volume_linear = 0.0
	add_child(p)
	p.play()
	return p


## Sums sines ({hertz: loudness}) into a loop. Hertz times seconds must be whole so it loops cleanly.
static func _tones(parts: Dictionary, seconds: float, noise_seed: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = noise_seed
	var mix := PackedFloat32Array()
	mix.resize(int(RATE * seconds))
	for hertz: int in parts:
		var phase := rng.randf() * TAU
		var step := TAU * hertz / RATE
		var loud: float = parts[hertz]
		for i in mix.size():
			mix[i] += sin(phase + step * i) * loud
	var peak := 0.001
	for v in mix:
		peak = maxf(peak, absf(v))
	var bytes := PackedByteArray()
	bytes.resize(mix.size() * 2)
	for i in mix.size():
		bytes.encode_s16(i * 2, int(mix[i] / peak * 30000))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = mix.size()
	return wav


func _physics_process(dt: float) -> void:
	var gas := car.brake if car.gear == -1 else car.throttle
	_load = move_toward(_load, gas, 8 * dt)
	var revs := car.rpm() / car.spec.redline
	var pitch := clampf(car.rpm() / ENGINE_LOOP_RPM, 0.2, 4)
	_pull.pitch_scale = pitch
	_coast.pitch_scale = pitch
	_pull.volume_linear = _load * (0.35 + 0.5 * revs)
	_coast.volume_linear = (1.0 - _load * 0.7) * (0.3 + 0.25 * revs)
	var rub := 0.0
	for w in car.wheels:
		if w.grounded:
			rub += clampf(w.slip - 0.9, 0, 1.5) * clampf(Vector2(w.spin * CarSpec.WHEEL_RADIUS - w.v_forward, w.v_right).length() / 8.0, 0, 1)
	_squeal.volume_linear = lerpf(_squeal.volume_linear, clampf(rub / 4.0, 0, 0.7), 1.0 - exp(-14 * dt))
	_squeal.pitch_scale = 0.85 + clampf(car.speed / 60.0, 0, 0.35)
	_wind.volume_linear = clampf(car.speed * car.speed / 3600.0, 0, 0.8)
	_wind.pitch_scale = 0.7 + clampf(car.speed / 80.0, 0, 0.7)
