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
var _turbo: AudioStreamPlayer3D
var _electric := false
var _jet := false
var _load := 0.0
## Pitch class (0 = C) the tires sing in during a song. -1 for ordinary tires.
var song_key := -1

static var _engines := {} ## Engine id -> [pulling loop, coasting loop].


func _ready() -> void:
	car = get_parent()
	var e: Dictionary = CarBuild.ENGINES[car.build.engine]
	_electric = car.build.engine == "electric"
	_jet = car.build.engine == "jet"
	if not _engines.has(car.build.engine):
		_engines[car.build.engine] = [_tones(_harmonics(e, 0.0), 0.4, 1), _tones(_harmonics(e, 0.6), 0.4, 2)]
	_pull = _player(_engines[car.build.engine][0], "Engine")
	_coast = _player(_engines[car.build.engine][1], "Engine")
	if car.spec.turbo > 0.0 or _jet:
		var whistle := {}
		for f: int in [1500, 1510, 1525, 3010]:
			whistle[f] = 1.0 if f < 2000 else 0.3
		_turbo = _player(_tones(whistle, 0.4, 5), "Engine")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var squeal := {}
	for i in 36:
		squeal[int(rng.randfn(880, 70))] = rng.randf_range(0.3, 1)
	squeal[880] = 3.0 # A clear note in the middle, so it can be tuned.
	_squeal = _player(_tones(squeal, 1.0, 3), "Tires")
	var wind := {}
	for i in 60:
		var f := rng.randi_range(60, 900)
		wind[f] = 120.0 / (120.0 + f)
	_wind = _player(_tones(wind, 1.0, 4), "Wind")


## Half orders of the crank: the firing pulse is strongest, unevenness fills in between.
static func _harmonics(e: Dictionary, soft: float) -> Dictionary:
	var out := {}
	var fires: int = e.fires
	for n in range(1, 49):
		var beat: float = 1.0 if n % fires == 0 else e.rough * (0.6 if n % 2 == 0 else 0.35)
		if beat > 0.0:
			out[n * 25] = beat / pow(n, e.bright + soft)
	return out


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


## Moves a pitch (1 = the note A) to the song's nearest root or fifth.
static func in_key(pitch: float, tonic: int) -> float:
	if tonic < 0:
		return pitch
	var at := log(pitch) / log(2.0) * 12.0 + 9.0
	var best := INF
	for octave in range(-1, 3):
		for step: int in [0, 7]:
			var note := tonic + step + octave * 12.0
			if absf(note - at) < absf(best - at):
				best = note
	return pow(2.0, (best - 9.0) / 12.0)


func _physics_process(dt: float) -> void:
	var gas := car.brake if car.gear == -1 else car.throttle
	_load = move_toward(_load, gas, 8 * dt)
	var revs := car.rpm() / car.spec.redline
	var pitch := clampf(car.rpm() / ENGINE_LOOP_RPM, 0.2, 4)
	_pull.pitch_scale = pitch
	_coast.pitch_scale = pitch
	if _turbo:
		_turbo.pitch_scale = 0.3 + 1.4 * (revs if _jet else car.boost)
		_turbo.volume_linear = 0.16 * (revs if _jet else car.boost * car.boost)
	_pull.volume_linear = _load * (0.35 + 0.5 * revs)
	_coast.volume_linear = (1.0 - _load * 0.7) * ((0.3 if not _electric else 0.0) + 0.25 * revs)
	var rub := 0.0
	for w in car.wheels:
		if w.grounded:
			rub += clampf(w.slip - 0.9, 0, 1.5) * clampf(Vector2(w.spin * CarSpec.WHEEL_RADIUS - w.v_forward, w.v_right).length() / 8.0, 0, 1)
	_squeal.volume_linear = lerpf(_squeal.volume_linear, clampf(rub / 4.0, 0, 0.7), 1.0 - exp(-14 * dt))
	_squeal.pitch_scale = in_key(0.85 + clampf(car.speed / 60.0, 0, 0.35), song_key)
	_wind.volume_linear = clampf(car.speed * car.speed / 3600.0, 0, 0.8)
	_wind.pitch_scale = 0.7 + clampf(car.speed / 80.0, 0, 0.7)
