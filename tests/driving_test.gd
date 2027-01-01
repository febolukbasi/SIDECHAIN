extends Node3D
## Drives the real car on a flat plane with scripted inputs and checks the numbers.
## Run with tests/run.sh. Add `-- -v` to print every measurement.

var car: Car
var failures: Array[String] = []
var verbose := "-v" in OS.get_cmdline_user_args()


func _ready() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	# Jolt's world boundary is finite, and the top speed run drives off it.
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(8000, 10, 8000)
	shape.position.y = -5
	ground.add_child(shape)
	add_child(ground)
	Tunables.from_dict(Settings, {steering_help = 0.8, stability = 0.5, traction_control = 0.0, automatic_gears = true})
	await _run()
	print("driving: OK" if failures.is_empty() else "driving: FAILED\n  " + "\n  ".join(failures))
	get_tree().quit(0 if failures.is_empty() else 1)


func check(label: String, value: float, low: float, high: float) -> void:
	if verbose:
		print("%-44s %8.2f  (%s to %s)" % [label, value, low, high])
	if not (value >= low and value <= high):
		failures.append("%s: %.2f, expected %s to %s" % [label, value, low, high])


func spawn(spec: CarSpec, kmh := 0.0) -> void:
	if car:
		car.queue_free()
		await get_tree().physics_frame
	car = Car.new()
	car.spec = spec
	car.player_controlled = false
	add_child(car)
	await drive(0.5)
	if kmh > 0.0:
		var v := kmh / 3.6
		car.linear_velocity = Vector3(0, 0, -v)
		car._last_velocity = car.linear_velocity
		for w in car.wheels:
			w.spin = v / CarSpec.WHEEL_RADIUS
		car.gear = 2 if v < 20 else 3
		car.engine_speed = v / CarSpec.WHEEL_RADIUS * spec.ratio(car.gear)
		await drive(0.02)


func drive(seconds: float, gas := 0.0, turn := 0.0, stop := 0.0, hand := 0.0, clutch := 0.0) -> void:
	car.throttle = gas
	car.steer = turn
	car.brake = stop
	car.handbrake = hand
	car.clutch = clutch
	for i in int(seconds * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func degrees() -> float:
	return rad_to_deg(absf(car.drift_angle))


## Holds a right-hand drift near `goal` degrees. Keys means only full-on or full-off inputs.
func hold_drift(seconds: float, goal: float, keys: bool) -> Vector2:
	var low := 180.0
	var high := 0.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	car.brake = 0
	car.handbrake = 0
	car.clutch = 0
	for i in int(seconds / dt):
		# In a right-hand drift the car travels to the left of its nose.
		var angle := rad_to_deg(-car.drift_angle)
		var rate := -rad_to_deg(car.angular_velocity.y)
		var want := (goal - angle) * 0.05 - rate * 0.006 + 0.35
		if keys:
			car.steer = Car.smooth_keys(car.steer, 1.0 if want > 0.35 else -1.0 if want < -0.5 else 0.0, dt)
			car.throttle = Car.smooth_throttle(car.throttle, 1.0 if angle < goal + 28 else 0.0, dt)
		else:
			car.steer = clampf(want, -1, 1)
			car.throttle = clampf(0.75 + (goal - angle) * 0.02, 0.2, 1)
		await get_tree().physics_frame
		if i * dt > 1.5:
			low = minf(low, angle)
			high = maxf(high, angle)
	return Vector2(low, high)


func _run() -> void:
	for style: String in ["drift", "street"]:
		var spec := CarSpec.new() if style == "drift" else CarSpec.street()
		await spawn(spec)
		await drive(2)
		check(style + " rest height (m)", car.position.y, -0.03, 0.03)
		check(style + " rest speed (m/s)", car.linear_velocity.length(), 0, 0.02)

		var t := 0.0
		while car.speed < 100 / 3.6 and t < 15:
			await drive(0.05, 1)
			t += 0.05
		check(style + " 0-100 km/h (s)", t, 3.5, 8)
		check(style + " straight launch drift (m)", absf(car.position.x), 0, 1)
		await drive(30, 1)
		check(style + " top speed (km/h)", car.speed * 3.6, 190, 300)

		await spawn(spec, 100)
		var from := car.position
		t = 0.0
		while car.speed > 0.5 and t < 8:
			await drive(0.05, 0, 0, 1)
			t += 0.05
		check(style + " 100-0 km/h (m)", car.position.distance_to(from), 30, 55)
		await drive(3, 0, 0, 1)
		check(style + " reverses on brake (km/h)", car.linear_velocity.z * 3.6, 5, 60)

	await spawn(CarSpec.street(), 80)
	await drive(2.5, 0.35, 0.6)
	check("street corner (g)", car.speed * absf(car.angular_velocity.y) / 9.81, 0.7, 1.4)
	check("street corner stays tidy (deg)", degrees(), 0, 12)

	var entries := {
		"handbrake": func() -> void:
			await drive(0.45, 0, 1, 0, 1)
			await drive(0.3, 0.6, 0.6),
		"power-over": func() -> void:
			await drive(1.1, 1, 1),
		"clutch kick": func() -> void:
			await drive(0.3, 0.3, 0.6)
			await drive(0.25, 1, 0.8, 0, 0, 1)
			await drive(0.5, 1, 1),
		"feint": func() -> void:
			await drive(0.45, 0.4, -1)
			await drive(0.25, 0, 1, 0.3)
			await drive(0.5, 1, 1),
	}
	for entry: String in entries:
		await spawn(CarSpec.new(), 65)
		await entries[entry].call()
		check(entry + " starts a slide (deg)", degrees(), 12, 60)

	for keys: bool in [false, true]:
		var who := "keyboard" if keys else "controller"
		await spawn(CarSpec.new(), 65)
		await drive(0.45, 0, 1, 0, 1)
		var span := await hold_drift(8, 32, keys)
		check(who + " held drift, lowest (deg)", span.x, 15, 60)
		check(who + " held drift, highest (deg)", span.y, 15, 55)
		check(who + " held drift speed (km/h)", car.speed * 3.6, 30, 110)
		await drive(0.5, 0.5, -1)
		await drive(0.4, 0.8, -1)
		check(who + " flicks the other way (deg)", rad_to_deg(car.drift_angle), 8, 65)
		await drive(2.5, 0.2)
		check(who + " straightens when released (deg)", degrees(), 0, 6)

	# Same inputs must give the same drive, or replays and ghosts will not work.
	var ends: Array[Vector3] = []
	for i in 2:
		await spawn(CarSpec.new(), 65)
		await drive(0.45, 0, 1, 0, 1)
		await drive(2, 0.8, 0.5)
		ends.append(car.position)
	check("repeatability (m)", ends[0].distance_to(ends[1]), 0, 0.01)
