extends Node
## Plays whole songs through the real game screen with the simulated driver:
## scoring, results, ghosts, replay, crashes, Infinite, importing and tags.

var failures: Array[String] = []
var verbose := "-v" in OS.get_cmdline_user_args()
const DIR := "user://play_test"


func check(label: String, value: float, low: float, high: float) -> void:
	if verbose:
		print("%-44s %8.2f  (%s to %s)" % [label, value, low, high])
	if not (value >= low and value <= high):
		failures.append("%s: %.2f, expected %s to %s" % [label, value, low, high])


func run(song: String, level: int, mode := RhythmRun.Mode.SONG) -> RhythmRun:
	var r := RhythmRun.new()
	r.song_key = song
	r.level = level
	r.mode = mode
	r.autopilot = true
	return r


func wait_for(test: Callable, seconds: float) -> bool:
	var i := 0
	while i < seconds * 120:
		if test.call():
			return true
		await get_tree().process_frame
		i += 1
	return false


func wipe(path: String) -> void:
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)


func _ready() -> void:
	Settings.path = "user://test_settings.json"
	Library.folder = DIR
	Scores.folder = DIR
	DirAccess.make_dir_recursive_absolute(DIR)
	Tunables.from_dict(Settings.spec, Tunables.to_dict(CarSpec.new()))

	# A whole song, start to results.
	var r := run("last_train_to_halcyon", 2)
	add_child(r)
	var got := {}
	r.finished.connect(func(s: Dictionary) -> void: got.merge(s))
	await wait_for(func() -> bool: return not got.is_empty(), 170)
	check("song reaches results", float(not got.is_empty()), 1, 1)
	if got.is_empty():
		_end()
		return
	check("driver accuracy", got.accuracy, 0.7, 1)
	check("driver score", got.score, 20000, 500000)
	check("corners rated", got.counts.Perfect + got.counts.Smooth + got.counts.Clean, 12, 60)
	check("crashes", got.counts.crashes, 0, 1)
	if verbose:
		print(got)
	await wait_for(func() -> bool: return r.layer.get_children().any(func(c: Node) -> bool: return c is Results), 3)
	check("results appear", float(r.layer.get_children().any(func(c: Node) -> bool: return c is Results)), 1, 1)
	var bytes := r.tape.to_bytes()
	var tape := Recording.from_bytes(bytes)
	check("recording survives saving", float(tape != null and tape.data == r.tape.data), 1, 1)
	check("recording size (kB per minute)", bytes.size() / 1000.0 / 2.35, 10, 200)
	var board := Scores.board_key("x", 1, 0)
	check("first score ranks first", Scores.add(board, got, r.tape), 1, 1)
	check("lower score ranks second", Scores.add(board, {score = 5, accuracy = 0.1, grade = "D"}, null), 2, 2)
	check("ghost is kept", float(Scores.ghost(board) != null), 1, 1)
	r.queue_free()

	# Replay follows the recording.
	var replay := run("last_train_to_halcyon", 2, RhythmRun.Mode.REPLAY)
	replay.autopilot = false
	replay.recording = tape
	add_child(replay)
	await wait_for(func() -> bool: return replay.clock != null and replay.clock.running, 20)
	await wait_for(func() -> bool: return false, 2)
	var t := replay.clock.time
	check("replay starts at best moment (s off)", absf(t - 2.0 - maxf(tape.best_moment - 2.0, 0)), 0, 0.3)
	check("replay car is on the road (m off)", absf(replay.here.y), 0, Track.ROAD_HALF)
	replay.queue_free()

	# Driving into nothing must put you back, in time, by itself.
	var lost := run("undertow", 2)
	add_child(lost)
	await wait_for(func() -> bool: return lost.clock != null and lost.clock.time > 20, 40)
	lost.autopilot = false
	lost.car.player_controlled = false
	lost.car.throttle = 0
	lost.car.steer = 1
	await wait_for(func() -> bool: return lost.judge.counts.crashes > 0, 8)
	check("lost car rejoins", lost.judge.counts.crashes, 1, 1)
	check("rejoins on time (s off)", absf(lost.track.distance_at(lost.clock.time) - lost.here.x) / 25.0, 0, 0.2)
	lost.queue_free()

	# Infinite: two joins without leaving the road.
	var endless := run("", 1, RhythmRun.Mode.ZEN)
	endless.playlist = ["slow_weather", "undertow", "redline_ritual"]
	add_child(endless)
	await wait_for(func() -> bool: return endless.total.songs >= 1, 180)
	check("second song begins", endless.total.songs, 1, 1)
	await wait_for(func() -> bool: return false, 12)
	check("still on the road (m from center)", absf(endless.here.y), 0, Track.ROAD_HALF)
	check("no crash at the join", endless.judge.counts.crashes, 0, 0)
	check("late after the join (s)", absf(endless.track.distance_at(endless.clock.time) - endless.here.x) / 25.0, 0, 0.3)
	endless.queue_free()

	await _imports()
	_end()


func _imports() -> void:
	var rate := 22050
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	var data := PackedByteArray()
	data.resize(rate * 12 * 2)
	for i in rate * 12:
		data.encode_s16(i * 2, int(sin(i * 0.02) * exp(-(i % (rate / 2)) / 2000.0) * 20000))
	wav.data = data
	DirAccess.make_dir_recursive_absolute(DIR + "/songs")
	wav.save_to_wav(DIR + "/songs/My Beat.wav")
	FileAccess.open(DIR + "/songs/broken.mp3", FileAccess.WRITE).store_string("not music".repeat(300))
	FileAccess.open(DIR + "/songs/notes.txt", FileAccess.WRITE).store_string("hi")
	var before := Library.songs.size()
	Library.import_paths([ProjectSettings.globalize_path(DIR + "/songs")])
	check("finds songs in a folder", Library.songs.size() - before, 2, 2)
	var key: String = Library.find("my beat")[0]
	var started := Time.get_ticks_msec() # Analysis runs in real time, not simulated time.
	await wait_for(func() -> bool: return not Library.analysis(key).is_empty() and Library.songs.size() == before + 1 or Time.get_ticks_msec() - started > 20000, INF)
	check("broken file is dropped", Library.songs.size() - before, 1, 1)
	var song := Library.analysis(key)
	check("imported tempo", song.get("bpm", 0), 119, 121)
	var fixed := Library.corrected(song, {tempo = 2.0, offset = 0.25, drops_added = [6.0]})
	check("double tempo", fixed.bpm, 238, 242)
	check("double tempo energy matches beats", fixed.energy.size() - fixed.beats.size(), 0, 0)
	check("offset moves beats", fixed.beats[0] - song.beats[0], 0.24, 0.26)
	check("drop added", fixed.drops.size() - song.drops.size(), 1, 1)
	check("corrected song still makes a road", Track.make(fixed, key, 2).problems().size(), 0, 0)
	check("half tempo", Library.corrected(song, {tempo = 0.5}).bpm, 59, 61)

	# ID3v2.3: a title, an artist, and a frame that claims to be longer than the file.
	var tag := PackedByteArray()
	for frame: Array in [["TIT2", "Night Bus"], ["TPE1", "Nobody"]]:
		var text: PackedByteArray = PackedByteArray([3]) + frame[1].to_utf8_buffer()
		tag += frame[0].to_ascii_buffer() + PackedByteArray([0, 0, 0, text.size(), 0, 0]) + text
	tag += "APIC".to_ascii_buffer() + PackedByteArray([120, 0, 0, 0, 0, 0, 1, 2])
	FileAccess.open(DIR + "/tag.mp3", FileAccess.WRITE).store_buffer("ID3".to_ascii_buffer() + PackedByteArray([3, 0, 0, 0, 0, 0, tag.size()]) + tag)
	var tags := SongTags.read(DIR + "/tag.mp3")
	check("reads tags", float(tags.get("title") == "Night Bus" and tags.get("artist") == "Nobody"), 1, 1)
	check("ignores damaged cover", float(tags.has("cover")), 0, 0)


func _end() -> void:
	wipe(DIR + "/songs")
	wipe(DIR)
	print("play: OK" if failures.is_empty() else "play: FAILED\n  " + "\n  ".join(failures))
	get_tree().quit(0 if failures.is_empty() else 1)
