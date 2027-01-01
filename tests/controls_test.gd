extends Node
## Checks the real game scene: inputs reach the car, the menu pauses and saves, bad files are rejected.

var failures: Array[String] = []


func check(label: String, ok: bool) -> void:
	if not ok:
		failures.append(label)


func press(action: String, down := true) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = down
	Input.parse_input_event(e)


func wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	Settings.path = "user://test_settings.json" # Never touch the player's own file.
	var defaults := CarSpec.new()
	Tunables.from_dict(Settings.spec, Tunables.to_dict(defaults))
	var area: Node3D = load("res://world/test_area.tscn").instantiate()
	area.process_mode = PROCESS_MODE_PAUSABLE
	add_child(area)
	var car: Car = area.car
	await wait(60)

	press("throttle")
	await wait(240)
	check("throttle moves the car", car.speed > 5)
	press("steer_right")
	await wait(60)
	check("steering right turns right", car.angular_velocity.y < -0.1)
	press("steer_right", false)
	press("throttle", false)

	for i in CameraRig.View.size():
		press("camera_next")
		press("camera_next", false)
		await wait(5)
	check("cameras cycle back", area.rig.view == CameraRig.View.MEDIUM)

	press("photo_mode")
	press("photo_mode", false)
	await wait(5)
	check("photo mode pauses", get_tree().paused)
	press("photo_mode")
	press("photo_mode", false)
	await wait(5)
	check("photo mode resumes", not get_tree().paused)

	press("menu")
	press("menu", false)
	await wait(5)
	check("menu pauses", get_tree().paused)
	Settings.spec.mass = 1500
	press("menu")
	press("menu", false)
	await wait(5)
	check("menu resumes", not get_tree().paused)
	check("menu applies tuning", is_equal_approx(car.mass, 1500))
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(Settings.path))
	check("menu saves tuning", saved is Dictionary and is_equal_approx(saved.car.mass, 1500))
	DirAccess.remove_absolute(Settings.path)

	press("reset_car")
	await wait(120) # It drops 0.3 m onto its wheels first.
	check("reset stops the car", car.speed < 1)

	var spec := CarSpec.new()
	Tunables.from_dict(spec, {mass = "heavy", torque = 1e12, drag = NAN, script = "res://x.gd", unknown = 1})
	check("wrong types ignored", spec.mass == defaults.mass)
	check("numbers clamped", spec.torque == 1500)
	check("NaN ignored", spec.drag == defaults.drag)
	Tunables.from_dict(spec, ["not a dictionary"])

	print("controls: OK" if failures.is_empty() else "controls: FAILED\n  " + "\n  ".join(failures))
	get_tree().quit(0 if failures.is_empty() else 1)
