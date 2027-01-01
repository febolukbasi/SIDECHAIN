extends Node
## Every chassis and engine must be able to drift a real song. Builds from strangers must be harmless.

var failures: Array[String] = []
var verbose := "-v" in OS.get_cmdline_user_args()


func check(label: String, value: float, low: float, high: float) -> void:
	if verbose:
		print("%-44s %8.2f  (%s to %s)" % [label, value, low, high])
	if not (value >= low and value <= high):
		failures.append("%s: %.2f, expected %s to %s" % [label, value, low, high])


class Runner:
	var name := ""
	var car := Car.new()
	var pilot := Autopilot.new()
	var judge: Judge
	var here := Vector2.ZERO
	var lost := 0


func _ready() -> void:
	_data()
	var song := Library.analysis("last_train_to_halcyon")
	var track := Track.make(song, "last_train_to_halcyon", 2)
	add_child(Road.new(track))
	var builds := {}
	for c: String in CarBuild.CHASSIS:
		builds["car " + c] = CarBuild.stock(c)
	for e: String in CarBuild.ENGINES:
		var b := CarBuild.stock("coupe")
		b.engine = e
		builds["engine " + e] = b
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 12:
		builds["shuffled %d" % i] = CarBuild.shuffled(rng)
	var front := CarBuild.stock("hatch")
	front.parts.drive = 2
	builds["front drive"] = front
	var runners: Array[Runner] = []
	for n: String in builds:
		var r := Runner.new()
		r.name = n
		r.car.player_controlled = false
		r.car.build = builds[n]
		r.car.spec = builds[n].make_spec()
		r.judge = Judge.new(track)
		add_child(r.car)
		r.car.collision_layer = 0 # They all share one lane.
		r.car.reset(track.place(track.distance_at(-3.0)))
		r.car.launch(track.speed_at(track.distance_at(-3.0)))
		r.here.x = track.distance_at(-3.0)
		runners.append(r)
	var time := -3.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	while time < 70.0:
		await get_tree().physics_frame
		for r in runners:
			r.here = track.locate(r.car.global_position, r.here.x)
			r.pilot.drive(r.car, track, r.here, time)
			r.car.steer = r.pilot.steer
			r.car.throttle = r.pilot.throttle
			r.car.brake = r.pilot.brake
			r.car.handbrake = r.pilot.handbrake
			Pace.help(r.car, track, r.here, time)
			r.judge.tick(r.car, r.here, time, dt)
			if absf(track.distance_at(time) - r.here.x) > 45.0 or absf(r.car.drift_angle) > 2.0 and r.car.speed > 4.0:
				r.lost += 1
				r.car.reset(track.place(track.distance_at(time)))
				r.car.launch(track.speed_at(track.distance_at(time)))
				r.here.x = track.distance_at(time)
		time += dt
	for r in runners:
		check(r.name + " accuracy", r.judge.accuracy(), 0.6, 1)
		check(r.name + " rejoins", r.lost, 0, 2)
		if verbose:
			var s := r.car.spec
			print(r.car.build.to_dict() if r.judge.accuracy() < 0.7 else {})
			print("      %d hp, %d kg, 0-100 %.1f s" % [CarBuild.peak_power(s), s.mass, CarBuild.sprint(s)])
	print("garage: OK" if failures.is_empty() else "garage: FAILED\n  " + "\n  ".join(failures))
	get_tree().quit(0 if failures.is_empty() else 1)


func _data() -> void:
	var b := CarBuild.shuffled()
	check("build survives saving", float(str(CarBuild.from_dict(JSON.parse_string(JSON.stringify(b.to_dict()))).to_dict()) == str(CarBuild.from_dict(b.to_dict()).to_dict())), 1, 1)
	check("share code round trip", float(Garage.from_code(Garage.to_code(b)).title == b.title), 1, 1)
	for bad: String in ["", "SIDECAR:", "SIDECAR:!!!!", "hello", "SIDECAR:" + "A".repeat(20000)]:
		check("bad code refused", float(Garage.from_code(bad) == null), 1, 1)
	var nasty := CarBuild.from_dict({nose = "../../x", engine = 5, parts = {hood = 999, wheels = "a"}, sliders = {length = INF, width = -50}, colors = {paint = "red;"}, plate = "A".repeat(500), upgrades = []})
	check("nasty build becomes plain", float(nasty.nose == "coupe" and nasty.parts.hood == 3 and nasty.sliders.length == 1.0 and is_equal_approx(nasty.sliders.width, 0.9) and nasty.plate.length() <= 8), 1, 1)
	var car := Car.new()
	var body := CarBody.new()
	add_child(car)
	car.add_child(body)
	body.hurt(9, Vector3(0, 0, 9))
	check("crash leaves a mark", body.damage, 0.05, 1)
	check("nose dented", body._dents[0].z, -3, -1)
	for i in 20:
		body.hurt(9, Vector3(0, 0, 9))
	check("bumper falls off", float(body._loose[0][0].visible), 0, 0)
	body.repair()
	check("repair fixes everything", body.damage + float(not body._loose[0][0].visible), 0, 0)
	car.queue_free()
	check("locked at first", float(Garage.needs("engine", "jet")), 5, 20)
