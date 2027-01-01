extends Node3D
## Generates tracks for every included song and has the simulated driver complete them.

const SONGS := ["undertow", "redline_ritual", "last_train_to_halcyon", "concrete_bloom", "slow_weather", "loose_bolts"]

var failures: Array[String] = []
var verbose := "-v" in OS.get_cmdline_user_args()
var song_data := {}


func check(label: String, value: float, low: float, high: float) -> void:
	if verbose:
		print("%-44s %8.2f  (%s to %s)" % [label, value, low, high])
	if not (value >= low and value <= high):
		failures.append("%s: %.2f, expected %s to %s" % [label, value, low, high])


func analyze(song: String) -> Dictionary:
	return SongAnalyzer.analyze(load("res://music/%s.ogg" % song))


func _ready() -> void:
	Tunables.from_dict(Settings, {steering_help = 0.8, stability = 0.5, traction_control = 0.0, automatic_gears = true})
	var tasks := []
	for song: String in SONGS:
		tasks.append(WorkerThreadPool.add_task(func() -> void: song_data[song] = analyze(song)))
	for t: int in tasks:
		WorkerThreadPool.wait_for_task_completion(t)
	for song: String in SONGS:
		for level in Track.LEVELS.size():
			for remix in 4:
				var p := Track.make(song_data[song], song, level, remix).problems()
				if not p.is_empty():
					failures.append("%s level %d remix %d: %s (%d)" % [song, level, remix, p[0], p.size()])
	var a := Track.make(song_data.undertow, "undertow", 2).to_bytes()
	check("same song gives same track", float(a == Track.make(song_data.undertow, "undertow", 2).to_bytes()), 1, 1)
	check("remix differs", float(a == Track.make(song_data.undertow, "undertow", 2, 1).to_bytes()), 0, 0)
	check("track survives sending", float(Track.from_bytes(a) != null and Track.from_bytes(a).to_bytes() == a), 1, 1)
	a[a.size() / 2] ^= 255
	check("damaged track refused", float(Track.from_bytes(a) == null), 1, 1)
	check("junk refused", float(Track.from_bytes(PackedByteArray([1, 2, 3])) == null), 1, 1)

	# Several cars on separate roads at once, far apart vertically.
	var runs := []
	for i in SONGS.size():
		runs.append([SONGS[i], i % 5])
	runs.append_array([["undertow", 4], ["last_train_to_halcyon", 0], ["redline_ritual", 3], ["concrete_bloom", 2]])
	await _drive_all(runs)
	print("track: OK" if failures.is_empty() else "track: FAILED\n  " + "\n  ".join(failures))
	get_tree().quit(0 if failures.is_empty() else 1)


func _drive_all(runs: Array) -> void:
	var active := []
	for i in runs.size():
		var track := Track.make(song_data[runs[i][0]], runs[i][0], runs[i][1])
		var holder := Node3D.new()
		add_child(holder)
		var road := Road.new(track)
		holder.add_child(road)
		holder.position.y = i * 400.0
		var car := Car.new()
		car.player_controlled = false
		holder.add_child(car)
		var start := track.distance_at(-3.0)
		car.reset(holder.global_transform * track.place(start))
		car.launch(track.speed_at(start))
		active.append({name = "%s %s" % [runs[i][0], Track.LEVELS[runs[i][1]].name], track = track, car = car, pilot = Autopilot.new(), holder = holder,
			at = Vector2(start, 0), inside = 0, drifting = 0, corner = 0, ticks = 0, late = 0.0, hits = 0})
		var run: Dictionary = active[-1]
		car.crashed.connect(func(_s: float, _p: Vector3) -> void: run.hits += 1)
	var time := -3.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	while time < 75.0:
		for r: Dictionary in active:
			var track: Track = r.track
			var car: Car = r.car
			r.at = track.locate(car.global_position - r.holder.position, r.at.x)
			r.pilot.drive(car, track, r.at, time)
			car.steer = r.pilot.steer
			car.throttle = r.pilot.throttle
			car.brake = r.pilot.brake
			car.handbrake = r.pilot.handbrake
			Pace.help(car, track, r.at, time)
			if time > 0:
				r.ticks += 1
				var off := absf(r.at.y - track.value(track.lane_offsets, r.at.x))
				r.inside += int(off < track.value(track.lane_halves, r.at.x))
				r.late += absf(track.distance_at(time) - r.at.x) / maxf(car.speed, 5)
				if track.corner_at(time)[2] != 0:
					r.corner += 1
					r.drifting += int(absf(car.drift_angle) > 0.2)
		await get_tree().physics_frame
		time += dt
	for r: Dictionary in active:
		check(r.name + " in lane (%)", 100.0 * r.inside / r.ticks, 65 if r.track.level == 4 else 80, 100)
		check(r.name + " average timing error (ms)", 1000.0 * r.late / r.ticks, 0, 250)
		check(r.name + " sliding in corners (%)", 100.0 * r.drifting / maxi(r.corner, 1), 75, 100)
		check(r.name + " wall hits", r.hits, 0, 0)
