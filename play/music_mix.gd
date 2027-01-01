class_name MusicMix
extends RefCounted
## Your driving is the mixing desk: clean drifts open the music up, slips muffle it,
## a perfect corner slams extra bass on the next beat, and combos reveal more of the mix.

enum { LOW_PASS, WIDTH, EQ, REVERB, DUCK }

var _bus := AudioServer.get_bus_index("Music")
var _open := 1.0
var _bass := 0.0
var _bass_waiting := false
var _stumble := 0.0
var _last_beat := -1
## 0 in the open, 1 inside a tunnel.
var echo := 0.0
## Band Mode: how well each of the six bands of the song is being played, 0..1. Empty otherwise.
var parts := PackedFloat32Array()


func _init() -> void:
	if AudioServer.get_bus_effect_count(_bus) == 0:
		var low := AudioEffectLowPassFilter.new()
		low.db = AudioEffectFilter.FILTER_12DB
		AudioServer.add_bus_effect(_bus, low)
		AudioServer.add_bus_effect(_bus, AudioEffectStereoEnhance.new())
		AudioServer.add_bus_effect(_bus, AudioEffectEQ6.new())
		var room := AudioEffectReverb.new()
		room.room_size = 0.7
		room.damping = 0.4
		AudioServer.add_bus_effect(_bus, room)
		AudioServer.add_bus_effect(_bus, AudioEffectAmplify.new())
	reset()


func _effect(i: int) -> AudioEffect:
	return AudioServer.get_bus_effect(_bus, i)


## Plain, untouched music for menus and cruising.
func reset() -> void:
	parts = []
	_apply(1.0, 1.0, 0.0, 0.0)
	(_effect(REVERB) as AudioEffectReverb).wet = 0.0


func perfect() -> void:
	_bass_waiting = true


func stumble() -> void:
	_stumble = 1.0


func update(quality: float, tier: int, beat: float, dt: float) -> void:
	# Opens quickly as a reward, closes a little slower so a wobble isn't punished at once.
	_open = move_toward(_open, smoothstep(0.1, 0.6, quality), dt * (3.5 if quality > _open else 2.2))
	if int(beat) != _last_beat:
		_last_beat = int(beat)
		if _bass_waiting:
			_bass_waiting = false
			_bass = 1.0
	_bass = move_toward(_bass, 0.0, dt * 0.9)
	_stumble = move_toward(_stumble, 0.0, dt * 1.6)
	_apply(_open, 0.55 + 0.15 * tier, _bass, _stumble)
	(_effect(REVERB) as AudioEffectReverb).wet = move_toward((_effect(REVERB) as AudioEffectReverb).wet, echo * 0.22, dt * 0.5)


func _apply(open: float, reveal: float, bass: float, stumble_now: float) -> void:
	open *= 1.0 - stumble_now * 0.95
	(_effect(LOW_PASS) as AudioEffectFilter).cutoff_hz = 420.0 * pow(20500.0 / 420.0, open)
	(_effect(WIDTH) as AudioEffectStereoEnhance).pan_pullout = lerpf(0.15, 1.0, open) + 0.25 * bass
	var eq := _effect(EQ) as AudioEffectEQ
	eq.set_band_gain_db(0, bass * 5.0) # 32 Hz
	eq.set_band_gain_db(1, bass * 5.0) # 100 Hz
	eq.set_band_gain_db(4, lerpf(-5.0, 0.0, reveal)) # 3.2 kHz
	eq.set_band_gain_db(5, lerpf(-8.0, 0.5, reveal)) # 10 kHz
	if not parts.is_empty():
		(_effect(LOW_PASS) as AudioEffectFilter).cutoff_hz = 20500.0 * (1.0 - stumble_now * 0.95)
		for i in 6:
			eq.set_band_gain_db(i, lerpf(-32.0, 0.0, sqrt(parts[i])))
		open = 1.0
	else:
		eq.set_band_gain_db(2, 0.0)
		eq.set_band_gain_db(3, 0.0)
	(_effect(DUCK) as AudioEffectAmplify).volume_db = lerpf(-5.0, 0.0, open) - stumble_now * 9.0 - bass * 1.5
