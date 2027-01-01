class_name Radio
extends Node
## The car radio: stations made of your music, plus pirate stations you find around the city.
## Also drives the city's light from the beat. In a room the host's station plays for everyone.

signal changed(text: String)

## One per antenna, in CityMap order: an included song, bent by whoever runs the mast.
const PIRATES := [["undertow", 0.82, "Slow Tide 88.1"], ["redline_ritual", 1.18, "Redline After Dark"], ["slow_weather", 0.75, "Radio Fog"],
	["loose_bolts", 1.12, "Loose Connection"], ["concrete_bloom", 0.85, "Basement Bloom"], ["last_train_to_halcyon", 0.8, "Night Train 104"]]

var clock: SongClock
var station := 1
var key := ""
var rate := 1.0
var energy := 0.3
var beat := 0.0
var car: Car
var echo := 0.0
var drift_only := false ## The old radio in the story: it only comes through while you drift.
var _list: Array = []
var _beats := PackedFloat32Array()
var _energy: Array = []
var _began := 0.0 ## Shared time when the song started.
var _steer := 0.0
var _open := 1.0


static func stations() -> Array:
	var all := [{name = "Radio off", keys = []}, {name = "Halcyon FM", keys = Library.INCLUDED.keys()}]
	var mine: Array = Library.songs.keys().filter(func(k: String) -> bool: return not Library.songs[k].included)
	if not mine.is_empty():
		all.append({name = "Your songs", keys = mine})
	if not Library.favorites.is_empty():
		all.append({name = "Favorites", keys = Library.favorites.duplicate()})
	for p: String in Library.playlists:
		if not Library.playlists[p].is_empty():
			all.append({name = p, keys = Library.playlists[p].duplicate()})
	for i: float in Progress.read("antennas", []):
		if int(i) >= 0 and int(i) < PIRATES.size():
			all.append({name = PIRATES[int(i)][2], keys = [PIRATES[int(i)][0]], rate = PIRATES[int(i)][1]})
	return all


func tune(to: int) -> void:
	var all := stations()
	station = posmod(to, all.size())
	_list = all[station].keys.duplicate()
	_list.shuffle()
	rate = all[station].get("rate", 1.0)
	if _list.is_empty():
		key = ""
		_silence()
		changed.emit(all[station].name)
		if Net.hosting():
			share()
		return
	_next(all[station].name)


## Plays one song, or `stream` with a steady beat, until told otherwise.
func play_only(song: String, stream: AudioStream = null, bpm := 120.0) -> void:
	_list = [song] if stream == null else []
	station = -1
	if stream == null:
		_next()
		return
	key = song
	_silence()
	clock = SongClock.new()
	clock.free_running = true # Loops, so the playing position says nothing about song time.
	add_child(clock)
	clock.start(stream, 3600.0, 0.0)
	clock.player.play()
	for i in int(3600.0 * bpm / 60.0):
		_beats.append(i * 60.0 / bpm)
	_energy = []


func _silence() -> void:
	if clock:
		clock.queue_free()
		clock = null
	_beats.clear()
	energy = 0.25


func _next(prefix := "") -> void:
	if _list.is_empty():
		return
	key = _list.pop_front()
	_list.append(key)
	_play(key, rate, 0.0)
	if Net.hosting():
		_began = Net.now()
		share()
	changed.emit("%s%s" % [prefix + "\n" if prefix else "", Library.songs[key].title])


func _play(song: String, speed: float, from: float) -> void:
	_silence()
	var audio := Library.stream(song)
	if audio == null:
		return
	clock = SongClock.new()
	clock.rate = speed
	clock.free_running = DisplayServer.get_name() == "headless"
	add_child(clock)
	clock.start(audio, audio.get_length() / speed, 0.4)
	if from > 0.0:
		clock.seek(from)
	clock.finished.connect(func() -> void:
		if not Net.online() or Net.hosting():
			_next())
	Library.request(song)
	var info := Library.analysis(song)
	_beats = PackedFloat32Array(info.get("beats", []))
	_energy = info.get("energy", [])


## Host: tells everyone what's on. Called again when someone joins.
func share() -> void:
	Net.tell("radio", [key, rate, _began, Library.songs[key].title if key else ""])


## Guest: play the same song at the same moment if it's here; otherwise an included one.
func follow(data: Array) -> void:
	if data.size() != 4 or data[0] is not String or data[1] is not float or data[2] is not float or not is_finite(data[2]):
		return
	if data[0] == "":
		key = ""
		_silence()
		changed.emit("Radio off")
		return
	var have: bool = Library.songs.has(data[0])
	key = data[0] if have else Library.INCLUDED.keys()[absi(data[0].hash()) % Library.INCLUDED.size()]
	rate = clampf(data[1], 0.5, 1.5)
	_began = data[2]
	_play(key, rate, maxf(Net.now() - _began, 0.0))
	changed.emit(Library.songs[key].title if have else "%s\n(the host is playing %s, which you don't have)" % [Library.songs[key].title, str(data[3]).left(80)])


func _process(dt: float) -> void:
	var pulse := 0.0
	beat = 0.0
	if clock and clock.running and _beats.size() > 1:
		var t := clock.time * clock.rate
		var i := clampi(_beats.bsearch(t) - 1, 0, _beats.size() - 2)
		beat = i + clampf((t - _beats[i]) / maxf(_beats[i + 1] - _beats[i], 0.05), 0, 1)
		energy = lerpf(energy, _energy[i] if i < _energy.size() else 0.3, dt * 2.0)
		pulse = exp(-3.2 * fposmod(beat, 1.0)) * (0.3 + 0.5 * energy) * Settings.flashes
		_steer -= dt
		if Net.online() and not Net.hosting() and _steer <= 0.0:
			_steer = 0.5
			clock.steer_toward(Net.now() - _began)
	RenderingServer.global_shader_parameter_set("song_beat", beat)
	RenderingServer.global_shader_parameter_set("song_pulse", pulse)
	Game.set_song_look(Game.song_color(key) if key else Color("ffb36b"), energy)
	# Softer when parked, echoing in tunnels.
	if car:
		if drift_only:
			_open = move_toward(_open, 1.0 if absf(car.drift_angle) > 0.2 and car.speed > 6.0 else 0.0, dt * 3.0)
		else:
			_open = move_toward(_open, 1.0 if car.speed > 2.0 else 0.72, dt * 0.5)
	Game.mix.echo = echo
	Game.mix.update(_open, 3, beat, dt)
