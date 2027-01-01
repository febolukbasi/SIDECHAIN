extends Node
## Plays a real online round between five copies of the game on this computer: a host, a friend with
## their own copy of the song (with extra silence), a friend on a bad connection who needs it streamed,
## someone who leaves and returns, and a stranger with the wrong code. Plus checks on untrusted data.

var failures: Array[String] = []
var verbose := "-v" in OS.get_cmdline_user_args()


func check(label: String, value: float, low: float, high: float) -> void:
	if verbose:
		print("%-44s %8.3f  (%s to %s)" % [label, value, low, high])
	if not (value >= low and value <= high):
		failures.append("%s: %.3f, expected %s to %s" % [label, value, low, high])


func beat_song(path: String, silence: float) -> void:
	var rate := 22050
	var total := int((18.0 + silence) * rate)
	var data := PackedByteArray()
	data.resize(total * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var hits := []
	for i in 36: # Strength on the beat, then on the half beat, which is often empty.
		hits.append([rng.randf_range(0.5, 1.0), rng.randf_range(0.4, 0.8) if rng.randf() < 0.45 else 0.0])
	for i in total - int(silence * rate):
		var beat := i / (rate / 2)
		var into := i % (rate / 2)
		var hit: Array = hits[mini(beat, 35)]
		var v: float = sin(i * 0.02) * exp(-into / 2000.0) * 20000 * hit[0]
		if into >= rate / 4:
			v += sin(i * 0.05) * exp(-(into - rate / 4) / 1500.0) * 16000 * hit[1]
		data.encode_s16((i + int(silence * rate)) * 2, int(v))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	wav.save_to_wav(path)


func _ready() -> void:
	_units()
	var dir := OS.get_user_data_dir().path_join("net_test")
	_wipe(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	beat_song(dir + "/host.wav", 0.0)
	beat_song(dir + "/copy.wav", 0.4)
	var pids := []
	pids.append(OS.create_process("python3", [ProjectSettings.globalize_path("res://tools/bad_network.py"), "27569", str(RoomCode.FIRST_PORT), "70", "30", "0.04", "100"]))
	var roles := ["host", "copy", "stream", "leaver", "stranger"]
	for role: String in roles:
		var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", dir + "/%s.log" % role, "res://tests/net_player.tscn", "--", role, dir]
		pids.append(OS.create_process(OS.get_executable_path(), args))
	var stop := Time.get_ticks_msec() + 100_000
	while Time.get_ticks_msec() < stop and not roles.all(func(r: String) -> bool: return FileAccess.file_exists(dir + "/%s.json" % r)):
		OS.delay_msec(200)
		await get_tree().process_frame
	OS.delay_msec(500)
	for pid: int in pids:
		OS.kill(pid)
	var got := {}
	for role: String in roles:
		var data: Variant = Library.read_json(dir + "/%s.json" % role)
		check(role + " finished", float(data is Dictionary), 1, 1)
		got[role] = data if data is Dictionary else {}
		var log_text := FileAccess.get_file_as_string(dir + "/%s.log" % role)
		if "SCRIPT ERROR" in log_text:
			failures.append("%s: %s" % [role, log_text.substr(log_text.find("SCRIPT ERROR"), 500)])
		if verbose:
			print(role, " ", got[role])
	if got.values().all(func(d: Dictionary) -> bool: return not d.is_empty()):
		_judge(got)
	_wipe(dir)
	print("net: OK" if failures.is_empty() else "net: FAILED\n  " + "\n  ".join(failures))
	get_tree().quit(0 if failures.is_empty() else 1)


func _judge(got: Dictionary) -> void:
	check("everyone joined", got.host.get("joined", 0), 4, 4)
	check("same road for copy", float(got.copy.get("track") == got.host.get("track")), 1, 1)
	check("same road for stream", float(got.stream.get("track") == got.host.get("track")), 1, 1)
	check("copy found and used", float(got.copy.sources == ["Your own copy"]), 1, 1)
	check("copy offset (s)", got.copy.get("offset", 0), 0.385, 0.415)
	check("song streamed", float(got.stream.sources == ["Room Stream"]), 1, 1)
	for role: String in ["copy", "stream"]:
		var worst := 0.0
		for i in mini(got[role].sync.size(), got.host.sync.size()):
			worst = maxf(worst, absf(got[role].sync[i] - got.host.sync[i]))
		check(role + " out of time with host (s)", worst, 0, 0.045)
		check(role + " sync samples", got[role].sync.size(), 3, 5)
		check(role + " sees others", got[role].get("seen", 0), 4, 20)
		check(role + " furthest car (m)", got[role].get("gap", 99), 0, 12)
	check("results for three drivers", got.host.results.size(), 2, 3)
	check("results agree", float(str(got.host.results) == str(got.copy.results) and str(got.host.results) == str(got.stream.results)), 1, 1)
	for r: Dictionary in got.host.results:
		check(r.name + " accuracy", r.accuracy, 0.6, 1)
	check("leaver came back to watch", float(got.leaver.get("watching", false)), 1, 1)
	check("spectator sees drivers", got.leaver.get("sees", 0), 2, 3)
	check("spectator camera follows", float(got.leaver.get("follows", false)), 1, 1)
	check("stranger refused", float("out of date" in str(got.stranger.reasons)), 1, 1)
	check("chat arrives", float("hello from copy" in got.host.said), 1, 1)
	check("streamed song forgotten", float(got.stream.get("cleared", false) and got.host.get("cleared", false)), 1, 1)


func _units() -> void:
	for ip: String in ["127.0.0.1", "192.168.1.77", "255.1.0.254"]:
		var r := RoomCode.decode(RoomCode.encode(ip, 27543, 99887766).to_lower())
		check("room code " + ip, float(r.get("ip") == ip and r.get("port") == 27543 and r.get("secret") == 99887766), 1, 1)
	check("nonsense code refused", float(RoomCode.decode("hello").is_empty() and RoomCode.decode("ZZZZZ-ZZZZZ-ZZZZ").is_empty()), 1, 1)
	var a := Library.analysis("undertow")
	var b := Library.analysis("redline_ritual")
	check("same song matches itself", SongMatch.compare(SongMatch.envelope(a), SongMatch.envelope(a)).score, 0.99, 1.01)
	check("different songs don't match", SongMatch.compare(SongMatch.envelope(a), SongMatch.envelope(b)).score, 0, SongMatch.ENOUGH - 0.1)
	var noise := Crypto.new().generate_random_bytes(5000)
	check("random bytes are not a song", float(SongMatch.unpack(noise, 100) == null), 1, 1)
	check("oversized stream refused", float(SongMatch.unpack("OggS".to_ascii_buffer(), 1) == null), 1, 1)
	# Same Road, Your Song: undertow's road with nothing but the other songs available.
	var track := Track.make(a, "undertow", 2)
	var fits := SongMatch.compatible(track, a.bpm)
	check("compatible songs for 174 BPM", fits.size(), 2, 6)
	for f: Dictionary in fits:
		check("  %s speed" % f.key, f.rate, 0.94, 1.06)
		var song := Library.analysis(f.key)
		# Beats of the substitute should land on the road's beats halfway through.
		var heard: float = song.beats[song.beats.size() / 2]
		var at: float = (heard - f.offset) / f.rate
		var beat := track.beat_at(at)
		if f.key != "loose_bolts": # Its tempo wanders on purpose.
			check("  %s beat error" % f.key, absf(beat * 2 - roundf(beat * 2)) / 2, 0, 0.12)
	check("simple beat length", absf(SongMatch.simple_beat(track).get_length() - track.song_length), 0, 0.1)
	check("knockout times", OnlineRun.cut_times(track, 7).size(), 7, 7)
	check("possible score is above a perfect bot", Net.most_possible(track), 100000, 5000000)


func _wipe(path: String) -> void:
	for d in DirAccess.get_directories_at(path):
		_wipe(path.path_join(d))
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)
