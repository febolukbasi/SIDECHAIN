extends Node
## Drifts around the skidpad and saves one picture per camera. Needs a display; see README.
## Usage: godot res://tests/shots.tscn -- <output folder>

func _ready() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	var area: Node3D = load("res://world/test_area.tscn").instantiate()
	add_child(area)
	var car: Car = area.car
	car.player_controlled = false
	car.reset(Transform3D(Basis.IDENTITY, Vector3(-20, 0.1, 30)))
	# Nothing is saved before the slide starts, so skip drawing it.
	RenderingServer.render_loop_enabled = false
	for i in 1100:
		if i == 300:
			RenderingServer.render_loop_enabled = true
		await get_tree().physics_frame
		var angle := rad_to_deg(-car.drift_angle)
		car.throttle = 1.0 if i < 250 else clampf(0.75 + (32 - angle) * 0.02, 0.2, 1)
		car.handbrake = 1.0 if i > 250 and i < 300 else 0.0
		car.steer = 0.0 if i < 250 else 1.0 if i < 300 else clampf((32 - angle) * 0.05 + rad_to_deg(car.angular_velocity.y) * 0.006 + 0.35, -1, 1)
		if i >= 480 and i % 80 == 79:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s.png" % [folder, CameraRig.NAMES[area.rig.view].replace(" ", "_")])
			area.rig.view = (area.rig.view + 1) % CameraRig.NAMES.size()
			area.rig.snap()
	var press := InputEventAction.new()
	press.action = "menu"
	press.pressed = true
	Input.parse_input_event(press)
	for i in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder + "/Menu.png")
	get_tree().quit()
