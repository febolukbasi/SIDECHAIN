class_name RhythmRun
extends Node3D
## Play a song: the road, the car, the clock, and the judge, all kept together.
## Also runs Infinite (songs joined end to end) and replays.

enum Mode { SONG, ZEN, SURVIVAL, REPLAY }

signal ready_to_start
signal finished(summary: Dictionary)

const REJOIN_IMMUNITY := 2.0
const JOIN_BEFORE_END := 4.0 ## Infinite: the next song's road starts this long before the last song ends.

## Losing to the goose makes it honk through your next song, in time.
static var goose_remix := false

var song_key := ""
var level := 2
var remix := 0
var mode := Mode.SONG
var playlist: Array = []
## For multiplayer and the editor: use these instead of making them here.
var given_track: Track
var given_stream: AudioStream
var copy_offset := 0.0
## Multiplayer starts everyone together, so it calls begin() itself.
var wait_to_begin := false
var autopilot := false ## The simulated driver takes the wheel (tests and demo).
var recording: Recording ## What to show in REPLAY mode.

var track: Track
var road: Road
var scenery: Scenery
var clock: SongClock
var judge: Judge
var car := Car.new()
var body := CarBody.new()
var rig := CameraRig.new()
var hud := RunHud.new()
var layer := CanvasLayer.new()
var pause := TuningMenu.new()
var air: Atmosphere
var here := Vector2.ZERO
var ghost: Recording
var ghost_car: Car
var tape := Recording.new()
var lives := 3
var total := {score = 0, songs = 0, beats = 0, sum = 0.0, combo = 0}

var _pilot := Autopilot.new()
var _lost := 0.0
var _immune := 0.0
var _color := Color.WHITE
var _done := false
var _next := {}
var _song_index := 0
var _old: Array[Node] = []
var _goose := false
var _honked := -1
var practiced := false ## Rewound or looped, so the run isn't ranked.
var loop := Vector2.ZERO ## Section being practiced, in seconds.
var bonus := 0 ## Points from pulling up a drop for another go.
var mission := -1 ## Story chapter this run belongs to.
var challenge := {} ## A friend's run to beat: see Challenge.
var _pull_up := [] ## [drop start, drop end, offer runs out at]
var _encore := [] ## Scores to go back to after the bonus drop, and when it ends.
var _pulled := {}
var _called := -1


func _ready() -> void:
	process_physics_priority = -50
	add_child(layer)
	var wait := Ui.label("Reading the song...", 28)
	wait.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	wait.grow_horizontal = Control.GROW_DIRECTION_BOTH
	layer.add_child(wait)
	if mode in [Mode.ZEN, Mode.SURVIVAL] and song_key.is_empty():
		song_key = playlist[0]
	var song := {}
	if given_track == null:
		song = Library.analysis(song_key)
		if song.is_empty():
			Library.request(song_key, true)
			while song.is_empty():
				await Library.get_tree().process_frame
				if not is_inside_tree():
					return
				if not Library.songs.has(song_key):
					Game.menu() # It could not be read, and the library already said why.
					return
				wait.text = "Reading the song... %d%%" % (Library.progress.get(song_key, 0.0) * 100)
				song = Library.analysis(song_key)
	wait.text = "Laying the road..."
	await get_tree().process_frame
	await get_tree().process_frame
	_goose = goose_remix
	goose_remix = false
	var audio := given_stream if given_stream else Library.stream(song_key)
	if audio == null and challenge:
		audio = SongMatch.simple_beat(given_track)
	if audio == null:
		Game.menu()
		Library.import_failed.emit("The song file has moved or can't be read.")
		return
	track = given_track if given_track else Track.make(song, song_key, level, remix)
	road = Road.new(track)
	add_child(road)
	scenery = Scenery.new(track, (song_key + str(remix)).hash())
	add_child(scenery)
	air = Atmosphere.new(["sunset", "dusk", "night", "dawn"][absi(song_key.hash()) % 4] if mode != Mode.ZEN else "sunset")
	add_child(air)
	_color = Game.song_color(song_key)
	clock = _new_clock()
	_build_car()
	_build_screen()
	wait.queue_free()
	_set_judge()
	if mission >= 0 and mode == Mode.SONG:
		var chapter: Dictionary = Story.CHAPTERS[mission]
		hud.side_text = Story.goal_text(chapter)
		var talk := Talk.new()
		layer.add_child(talk)
		talk.say(chapter.lines)
	if mode == Mode.SONG and (given_track == null or challenge) and not autopilot:
		_add_ghost()
	for s in car.find_children("*", "CarSound", false, false):
		(s as CarSound).song_key = int(Library.analysis(song_key).get("key", -1)) if Library.songs.has(song_key) else -1
	here = Vector2(track.distance_at(-3.0), 0)
	_place_car(-3.0)
	ready_to_start.emit()
	if not wait_to_begin:
		begin(audio)


func _new_clock() -> SongClock:
	var c := SongClock.new()
	c.free_running = DisplayServer.get_name() == "headless"
	c.copy_offset = copy_offset
	add_child(c)
	return c


func begin(audio: AudioStream, lead := 3.0) -> void:
	clock.start(audio, track.song_length, lead)
	if mode == Mode.REPLAY:
		clock.seek(maxf(recording.best_moment - 2.0, 0.0))


func _build_car() -> void:
	car.spec = Settings.spec
	car.build = Garage.build
	car.puppet = mode == Mode.REPLAY
	car.player_controlled = not autopilot and mode != Mode.REPLAY
	add_child(car)
	car.add_child(body)
	car.add_child(CarSound.new())
	car.crashed.connect(_on_crash)
	rig.car = car
	if mode == Mode.REPLAY:
		rig.view = CameraRig.View.CINEMATIC
	add_child(rig)


func _build_screen() -> void:
	hud.car = car
	hud.accent = _color
	layer.add_child(hud)
	pause.car = car
	pause.title = Library.songs[song_key].title if Library.songs.has(song_key) else ""
	pause.actions = {"Quit to menu": Game.menu}
	if given_track == null:
		pause.actions = {"Restart": restart, "Quit to menu": Game.menu}
		if mode == Mode.SONG:
			pause.actions.merge({"Loop this part": practice.bind(false), "Loop the next drop": practice.bind(true), "Stop looping": func() -> void:
				loop = Vector2.ZERO
				pause.close()})
	layer.add_child(pause)
	rig.view_changed.connect(func(text: String) -> void:
		hud.say(text)
		hud.visible = not rig.photo)
	if mode == Mode.REPLAY:
		hud.say("Replay from your best moment.  C: camera   P: photo   Esc: menu", 4)


func _set_judge() -> void:
	if mode == Mode.REPLAY:
		return
	judge = Judge.new(track)
	hud.judge = judge
	hud.track = track
	hud.lives = lives if mode == Mode.SURVIVAL else -1
	judge.corner_rated.connect(func(text: String, _q: float) -> void:
		hud.rate(text)
		if text == "Perfect":
			Game.mix.perfect()
			if judge.rated_kind == 2:
				_offer_pull_up())
	judge.clipped.connect(func() -> void:
		hud.rate("Clip")
		Game.sfx.play("clip"))


func _add_ghost() -> void:
	ghost = challenge.recording if challenge else Scores.ghost(Scores.board_key(song_key, level, remix))
	if ghost == null:
		return
	ghost_car = Car.new()
	ghost_car.puppet = true
	ghost_car.build = CarBuild.from_dict(Garage.build.to_dict())
	ghost_car.build.colors.merge({paint = "9fb4c8", glow = "000000"}, true)
	ghost_car.build.parts.wrap = 0
	add_child(ghost_car)
	var shell := CarBody.new()
	shell.effects = false
	ghost_car.add_child(shell)
	shell.fade(0.72)


func restart() -> void:
	var again := RhythmRun.new()
	again.song_key = playlist[0] if mode in [Mode.ZEN, Mode.SURVIVAL] else song_key
	again.level = level
	again.remix = remix
	again.mode = mode
	again.playlist = playlist
	again.recording = recording
	again.challenge = challenge
	again.mission = mission
	if challenge:
		again.given_track = challenge.track
	Game.show_screen(again)


func _place_car(time: float) -> void:
	var at := track.distance_at(time)
	car.reset(track.place(at))
	car.launch(track.speed_at(at))
	here = Vector2(at, track.value(track.lane_offsets, at))
	rig.snap()


func _physics_process(dt: float) -> void:
	if clock == null or track == null or not clock.running:
		if clock and not _done and judge and wait_to_begin:
			car.can_reverse = false
			car.brake = 1.0
		return
	var time := clock.time
	if mode == Mode.REPLAY:
		recording.show(time, car)
		here = track.locate(car.global_position, here.x)
		if time >= minf(recording.end(), track.song_length) - 0.1:
			clock.seek(0.0)
		return

	here = track.locate(car.global_position, here.x)
	_pilot.drive(car, track, here, time)
	if autopilot:
		car.steer = _pilot.steer
		car.throttle = _pilot.throttle
		car.brake = _pilot.brake
		car.handbrake = _pilot.handbrake
	else:
		car.assist = Track.LEVELS[track.level].assist if Settings.drift_assistance else 0.0
		car.assist_steer = _pilot.steer
	Pace.help(car, track, here, time)
	judge.tick(car, here, time, dt)
	tape.capture(time, car)
	if ghost and time < ghost.end():
		ghost.show(time, ghost_car)
	_check_lost(time, dt)
	_special_moments(time)
	if mode in [Mode.ZEN, Mode.SURVIVAL]:
		_continue(time)
	elif time >= track.song_length - 0.05 and not _done:
		_finish()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("rewind") and mode == Mode.SONG and not wait_to_begin and not _done and clock and clock.time > 1.0:
		if not _pull_up.is_empty() and clock.time < _pull_up[2]:
			# A drop that good gets another go, for bonus points on the side.
			_encore = [judge._snapshot(), _pull_up[1]]
			_pulled[_pull_up[0]] = true
			var back: float = _pull_up[0] - 3.0
			_pull_up = []
			hud.say("Pull up!", 1.5)
			_jump(back)
		elif _encore.is_empty():
			practiced = true
			_jump(maxf(clock.time - 3.0, 0.0))
			hud.say("Rewind (unranked)", 1.2)


## Repeats four bars around here, or the next drop, until told to stop.
func practice(drop: bool) -> void:
	var beats := track.beat_times
	var from := maxi(int(track.beat_at(clock.time)) - 4, 0)
	if drop:
		for d in track.drops:
			if beats[d] > clock.time:
				from = maxi(d - 4, 0)
				break
	loop = Vector2(beats[from], beats[mini(from + (24 if track.half_time else 16), beats.size() - 1)])
	practiced = true
	pause.close()
	_jump(loop.x)
	hud.say("Looping. Stop from the menu.", 2)


func _jump(to: float) -> void:
	Game.sfx.play("scratch", 1.2)
	clock.seek(to)
	tape.cut(to)
	judge.jump(to)
	_lost = 0.0
	_immune = REJOIN_IMMUNITY
	_called = -1
	_place_car(to)


func _offer_pull_up() -> void:
	var c := track.corner_at(clock.time - 0.2)
	if mode == Mode.SONG and not wait_to_begin and _encore.is_empty() and c[3] == 2 and not _pulled.has(c[0]):
		_pull_up = [c[0], c[1], clock.time + 4.0]
		hud.say("Perfect drop.  Z / D-pad left: pull up!", 3)


func _special_moments(time: float) -> void:
	if loop.y > 0.0 and time > loop.y:
		_jump(loop.x)
	if not _encore.is_empty() and time > _encore[1] + 0.5:
		var won := maxi(judge.score - _encore[0][0], 0)
		bonus += won
		judge._restore(_encore[0])
		_encore = []
		hud.say("Bonus %d" % won, 2)
	# Call and response: two beats of light and sound say which way, then you answer with a drift.
	var beat := int(track.beat_at(time))
	if beat != _called and time > 0.0:
		_called = beat
		for start: float in judge.answers:
			var away := roundi(track.beat_at(start) - beat)
			if away == 4 or away == 3:
				var way: int = track.corner_at(start + 0.1)[2]
				hud.rate("<<<" if way < 0 else ">>>")
				Game.sfx.play("perfect", 1.0 if way < 0 else 1.335)


func _check_lost(time: float, dt: float) -> void:
	_immune -= dt
	var behind := track.distance_at(time) - here.x
	var spun := absf(car.drift_angle) > 2.0 and car.speed > 4.0
	var bad := absf(behind) / maxf(track.speed_at(here.x), 10.0) > 1.6 or spun or car.global_basis.y.y < 0.3
	_lost = _lost + dt if bad and time > 0.0 else 0.0
	if (_lost > 0.6 or car.global_position.y < track.points[track.index_at(here.x)].y - 6.0) and _immune <= 0.0:
		rejoin()


func _on_crash(strength: float, _push: Vector3) -> void:
	if _immune > 0.0 or judge == null or clock.time < 0.0:
		return
	if strength > 8.0:
		rejoin()
	elif judge.wall_tap(car):
		hud.rate("Wall tap")
		Game.sfx.play("clip", 0.7)


## The song stumbles like a record, and you're back in the lane at the right moment.
func rejoin() -> void:
	_lost = 0.0
	_immune = REJOIN_IMMUNITY
	judge.crash()
	Game.mix.stumble()
	Game.sfx.play("scratch")
	body.jolt()
	_place_car(clock.time)
	if mode == Mode.SURVIVAL:
		lives -= 1
		hud.lives = lives
		if lives <= 0:
			_finish()


func _process(dt: float) -> void:
	if clock == null or track == null:
		return
	var time := clock.time + Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second * float(clock.running)
	var beat := track.beat_at(time)
	var energy := track.energy[clampi(int(beat), 0, track.energy.size() - 1)] if time > 0.0 else 0.2
	var pulse := exp(-3.2 * fposmod(beat, 1.0)) * (0.35 + 0.65 * energy) * Settings.flashes if time > 0.0 else 0.0
	RenderingServer.global_shader_parameter_set("song_beat", beat)
	RenderingServer.global_shader_parameter_set("song_pulse", pulse)
	Game.set_song_look(_color, energy)
	hud.time = time
	if _goose and time > 0.0 and int(beat) != _honked and int(beat) % 4 in [2, 3]:
		_honked = int(beat)
		Game.sfx.play("honk", 1.0 if int(beat) % 4 == 2 else 1.25)
	if judge:
		var q := judge.quality if time > 0.0 else 1.0
		Game.mix.echo = 1.0 if track.tunnels.any(func(t: Array) -> bool: return here.x > t[0] and here.x < t[1]) else 0.0
		Game.mix.update(q, judge.tier(), beat, dt)
		RenderingServer.global_shader_parameter_set("lane_light", 0.55 + 0.6 * q)
		body.set_smoke_color(Garage.build.color("smoke").lerp(_color, judge.tier() / 3.0))
	air.env.glow_intensity = Settings.glow * (0.4 + pulse * 0.25)


func _finish() -> void:
	_done = true
	tape.best_moment = judge.best_moment
	var summary := judge.summary()
	if mode in [Mode.ZEN, Mode.SURVIVAL]:
		_bank()
		clock.stop()
		summary = {score = total.score, accuracy = total.sum / maxi(total.beats, 1), grade = "", combo = total.combo, counts = {}, songs = total.songs}
	summary.bonus = bonus
	finished.emit(summary)
	if wait_to_begin or given_track and not challenge:
		return
	get_tree().create_timer(1.2, false).timeout.connect(func() -> void:
		car.player_controlled = false
		car.throttle = 0.0
		car.can_reverse = false
		car.brake = 1.0
		var results := Results.new()
		results.run = self
		results.summary = summary
		layer.add_child(results))


# Infinite

func _bank() -> void:
	total.score += judge.score
	total.beats += judge.beats
	total.sum += judge.accuracy() * judge.beats
	total.combo = maxi(total.combo, judge.best_combo)
	total.songs += 1


func _continue(time: float) -> void:
	if _done:
		return
	if _next.is_empty() and time > track.song_length * 0.4:
		_prepare_next()
	if time >= _next.get("at", INF) and _next.get("ready", false):
		_swap()
	elif time >= track.song_length - 0.1:
		_finish() # Only if the next song could not be prepared in time.


func _prepare_next() -> void:
	var key: String = playlist[(_song_index + 1) % playlist.size()]
	_next = {key = key, ready = false}
	var song := Library.analysis(key)
	if song.is_empty():
		Library.request(key, true)
		while song.is_empty():
			await get_tree().process_frame
			if not Library.songs.has(key):
				_song_index += 1
				_next = {}
				return
			song = Library.analysis(key)
	_song_index += 1
	# Join at a seam between road pieces, so the old road can be cut cleanly.
	var piece := Road.CHUNK * Track.STEP
	var end := ceilf(track.distance_at(track.song_length - JOIN_BEFORE_END - 1.0) / piece) * piece
	_next.at = track.times[track.index_at(end)]
	# Slowly harder each song; Zen stays where you chose.
	var next_level := mini(level + _song_index / 2, Track.LEVELS.size() - 1) if mode == Mode.SURVIVAL else level
	var heading := track.value(track.headings, end)
	var turn := _song_index
	var made := []
	var task := WorkerThreadPool.add_task(func() -> void: made.append(Track.make(song, key, next_level, turn, heading)))
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	var new_track: Track = made[0]
	var shift := track.place(end, 0.0).origin - new_track.points[0]
	var new_road := Road.new(new_track)
	new_road.gradual = true
	new_road.position = shift
	add_child(new_road)
	var new_scenery := Scenery.new(new_track, key.hash() + turn)
	new_scenery.gradual = true
	new_scenery.with_sea = false
	new_scenery.position = shift
	add_child(new_scenery)
	_next.merge({track = new_track, road = new_road, scenery = new_scenery, shift = shift, stream = Library.stream(key)}, true)
	for i in new_track.points.size() / Road.CHUNK + 5:
		await get_tree().process_frame
	_next.ready = _next.stream != null
	if _next.ready:
		road.cut(end)


## Moves the whole world so the new road starts at the origin; nothing visibly changes.
func _swap() -> void:
	_bank()
	for n in _old:
		n.queue_free()
	var shift: Vector3 = _next.shift
	_old = [road, scenery]
	for n: Node3D in [road, scenery, _next.road, _next.scenery]:
		n.position -= shift
	car.global_position -= shift
	car.reset_physics_interpolation()
	rig.position -= shift
	track = _next.track
	road = _next.road
	scenery = _next.scenery
	song_key = _next.key
	_color = Game.song_color(song_key)
	hud.accent = _color
	here = track.locate(car.global_position, 10.0)
	var old := clock
	clock = _new_clock()
	begin(_next.stream, Track.LEAD_IN - maxf(old.time - _next.at, 0.0))
	create_tween().tween_property(old.player, "volume_linear", 0.0, JOIN_BEFORE_END)
	old.finished.connect(old.queue_free)
	_next = {}
	_set_judge()
	hud.say(Library.songs[song_key].title)
