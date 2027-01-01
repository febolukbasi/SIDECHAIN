extends Node
## Drives the toys: jumps, a full loop, the bowl, bowling, and checks layouts from strangers.

var failures: Array[String] = []
var verbose := "-v" in OS.get_cmdline_user_args()
var p: Playground


func check(label: String, value: float, low: float, high: float) -> void:
	if verbose:
		print("%-44s %8.3f  (%s to %s)" % [label, value, low, high])
	if not (value >= low and value <= high):
		failures.append("%s: %.3f, expected %s to %s" % [label, value, low, high])


func send(at: Vector3, turn: float, speed: float) -> void:
	p.car.reset(Transform3D(Basis(Vector3.UP, turn), at))
	p.car.launch(speed)
	p.car.throttle = 1.0
	p.car.steer = 0.0


func _ready() -> void:
	Settings.path = "user://test_settings.json"
	Garage.path = "user://test_garage.json"
	Progress.path = "user://test_progress.json"
	p = Playground.new()
	add_child(p)
	p.car.player_controlled = false
	for i in 30:
		await get_tree().physics_frame
	p.load_layout([["Big ramp", 0, 0, 0]])
	await _jump()
	p.load_layout([["Loop", 0, 0, 0]])
	await _loop()
	p.load_layout([["Bowl", 0, 0, 0]])
	await _bowl()
	await _bowling()
	await _ball()
	var bad := Toys.clean([["Ramp", 1, 2, 3], ["rm -rf", 0, 0, 0], ["Ramp", INF, 0, 0], ["Loop", "x", 0, 0], 7, ["Cone"]])
	check("layouts from strangers are cleaned", bad.size(), 1, 1)
	var many := []
	for i in 500:
		many.append(["Cone", i, 0, 0])
	check("huge layouts are cut short", Toys.clean(many).size(), Toys.LIMIT, Toys.LIMIT)
	check("perfect game", Playground.bowling_score([10, 10, 10, 10, 10, 10, 10]), 150, 150)
	check("spares and opens", Playground.bowling_score([5, 5, 3, 2, 0, 0, 10, 4, 4]), 13 + 5 + 0 + 18 + 8, 44)
	for kind: String in Toys.KINDS:
		p.pick = Toys.KINDS.find(kind)
		p._show_pick()
		p.place_toy(p._spot())
		await get_tree().physics_frame
	print("playground: OK" if failures.is_empty() else "playground: FAILED\n  " + "\n  ".join(failures))
	get_tree().quit(0 if failures.is_empty() else 1)


func _jump() -> void:
	send(Vector3(0, 0.3, 40), 0, 24)
	var high := 0.0
	var air := 0.0
	for i in 480:
		await get_tree().physics_frame
		high = maxf(high, p.car.global_position.y)
		air += float(not p.car.wheels.any(func(w: Car.Wheel) -> bool: return w.grounded)) / 120
	check("big ramp height (m)", high, 4.5, 16)
	check("air time (s)", air, 0.6, 3.5)
	check("lands on its wheels", p.car.global_basis.y.y, 0.9, 1.01)


func _loop() -> void:
	send(Vector3(-3.9, 0.3, 30), 0, 27)
	var upside := 1.0
	var high := 0.0
	for i in 700:
		await get_tree().physics_frame
		upside = minf(upside, p.car.global_basis.y.y)
		high = maxf(high, p.car.global_position.y)
		# A person would hold the middle of the track.
		var t := clampf((p.car.global_position.y / 16.0), 0, 1)
		p.car.steer = clampf((0.0 if t > 0.05 else signf(p.car.global_position.z) * -3.9 - p.car.global_position.x) * 0.05, -0.3, 0.3)
	check("loop: upside down at the top", upside, -1.01, -0.9)
	check("loop: height (m)", high, 14, 17)
	check("loop: out the other side", p.car.global_position.z, -500, -15)
	check("loop: on its wheels", p.car.global_basis.y.y, 0.9, 1.01)


func _bowl() -> void:
	send(Vector3(0, 0.3, 60), 0, 11)
	var inside := false
	for i in 500:
		await get_tree().physics_frame
		p.car.throttle = 0.5
		var r := Vector2(p.car.global_position.x, p.car.global_position.z).length()
		inside = inside or r < 10.0 and p.car.global_position.y < 2.0
	check("drives into the bowl", float(inside), 1, 1)
	check("bowl: on its wheels", p.car.global_basis.y.y, 0.7, 1.01)


func _bowling() -> void:
	p._begin(Playground.Game_.BOWLING)
	p.car.launch(26)
	p.car.throttle = 0.6
	for i in 120 * 9:
		await get_tree().physics_frame
		if p._rolled:
			p.car.throttle = 0.0
			p.car.brake = 0.4
		if not p._frames.is_empty():
			break
	p.car.brake = 0.0
	check("bowling: a ball was scored", p._frames.size(), 1, 1)
	check("bowling: pins down", p._frames[0] if not p._frames.is_empty() else -1, 3, 10)
	p._set_pins()
	for i in 240:
		await get_tree().physics_frame
	check("pins stand up by themselves", p._pins_down(), 0, 0)


func _ball() -> void:
	p._begin(Playground.Game_.FOOTBALL)
	p.car.reset(Transform3D(Basis.IDENTITY, Playground.PITCH_AT + Vector3(0, 0.3, 25)))
	p.car.launch(22)
	p.car.throttle = 0.5
	for i in 120 * 7:
		await get_tree().physics_frame
		if p.score.get(0, 0) > 0:
			break
	check("straight kick scores", p.score.get(0, 0), 1, 1)
