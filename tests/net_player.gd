extends Node
## One player in the multiplayer test, run as its own process by net_test.gd.

var role := ""
var dir := ""
var out := {role = "", sources = [], sync = [], reasons = [], said = [], results = [], places = []}
var began := Time.get_ticks_msec()


func until(test: Callable, seconds: float) -> bool:
	var stop := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < stop:
		if test.call():
			return true
		await get_tree().process_frame
	return false


func _ready() -> void:
	Engine.max_fps = 60 # Five copies share one computer here.
	role = OS.get_cmdline_user_args()[0]
	dir = OS.get_cmdline_user_args()[1]
	out.role = role
	Settings.path = dir + "/%s_settings.json" % role
	Settings.player_name = role
	Library.folder = dir + "/" + role
	Library.load_saved()
	Scores.folder = dir + "/" + role
	Net.said.connect(func(_id: int, text: String) -> void: out.said.append(text))
	Net.left.connect(func(why: String) -> void: out.reasons.append(why))
	Net.round_over.connect(func(r: Array) -> void: out.results = r)
	Net.consent_needed.connect(func(_t: String) -> void:
		out.estimate = Net.stream_estimate()
		Net.consent(true))
	if role in ["host", "copy"]:
		Library.import_paths([dir + "/%s.wav" % role])
		await until(func() -> bool: return Library.find("", false).any(func(k: String) -> bool: return not Library.songs[k].included and not Library.analysis(k).is_empty()), 30)
	Game.show_screen(RoomScreen.new())
	if role == "host":
		await _host()
	else:
		await _guest()
	FileAccess.open(dir + "/%s.json" % role, FileAccess.WRITE).store_string(JSON.stringify(out))
	Net.leave()
	get_tree().quit()


func _host() -> void:
	Net.host()
	var code := RoomCode.decode(Net.lan_code)
	FileAccess.open(dir + "/code.new", FileAccess.WRITE).store_string("%d %d" % [code.port, code.secret])
	DirAccess.rename_absolute(dir + "/code.new", dir + "/code")
	await until(func() -> bool: return Net.players.size() == 4, 25)
	out.joined = Net.players.size()
	var key := ""
	for k: String in Library.songs:
		if not Library.songs[k].included:
			key = k
	Net.start_round(key, "Side by Side", 1)
	await _drive()
	# One short second round in another mode, on an included song, ended by hand.
	await until(func() -> bool: return not Net.in_round, 20)
	await get_tree().create_timer(1.0).timeout
	Net.end_round()


func _guest() -> void:
	await until(func() -> bool: return FileAccess.file_exists(dir + "/code"), 30)
	var code := FileAccess.get_file_as_string(dir + "/code").split(" ")
	var port := int(code[0])
	if role == "stream":
		port = 27569 # Through the bad connection.
	if role == "stranger":
		Net.join(RoomCode.encode("127.0.0.1", port, (int(code[1]) + 1) & 0x7FFFFFF))
		await until(func() -> bool: return not out.reasons.is_empty(), 15)
		return
	var mine := RoomCode.encode("127.0.0.1", port, int(code[1]))
	Net.join(mine)
	await until(func() -> bool: return Net.players.size() > 0, 20)
	Net.say("hello from " + role)
	if role == "leaver":
		await until(func() -> bool: return Game.screen is OnlineRun and Game.screen.clock != null and Game.screen.clock.time > 3.0, 45)
		Net.leave("leaving")
		await get_tree().create_timer(2.0).timeout
		Net.join(mine)
		await until(func() -> bool: return Game.screen is OnlineRun and Net.spectating, 15)
		out.watching = Net.spectating
		await get_tree().create_timer(2.0).timeout
		out.sees = Game.screen.others.cars.values().filter(func(c: Car) -> bool: return c.visible).size() if Game.screen is OnlineRun else -1
		out.follows = Game.screen is OnlineRun and Game.screen.rig.car != Game.screen.car
		await until(func() -> bool: return not out.results.is_empty(), 30)
		return
	await _drive()


func _drive() -> void:
	await until(func() -> bool:
		if Game.screen is OnlineRun:
			Game.screen.autopilot = true
			Game.screen.car.player_controlled = false
		return Game.screen is OnlineRun and Game.screen.clock != null and Game.screen.clock.running, 60)
	if Game.screen is not OnlineRun:
		out.failed = "never started"
		return
	var run: OnlineRun = Game.screen
	out.sources.append(Net.playing.label)
	out.offset = Net.playing.offset
	out.track = hash(run.track.points)
	var gaps := []
	for i in 5:
		await get_tree().create_timer(2.0).timeout
		if not is_instance_valid(run) or not run.clock.running:
			break
		out.sync.append(Time.get_unix_time_from_system() - run.clock.time)
		for id: int in run.others.cars:
			var c: Car = run.others.cars[id]
			if c.visible and Net.players.has(id):
				# Everyone drives the same beat, so cars should be nearly level along the road.
				gaps.append(absf(run.track.locate(c.global_position, run.here.x).x - run.here.x))
	out.gap = gaps.max() if not gaps.is_empty() else -1
	out.seen = gaps.size()
	out.accuracy = run.judge.accuracy() if is_instance_valid(run) else -1
	await until(func() -> bool: return not out.results.is_empty(), 40)
	out.cleared = Net.playing.is_empty() and Net._inbox.is_empty() and Net._outbox.is_empty()
