extends Node
## Saves pictures of a screen. Needs a display; see README.
## Usage: godot res://tests/shots.tscn -- <folder> <menu | songs | garage car... | run song level seconds... >

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	Settings.path = "user://test_settings.json"
	match args[1]:
		"menu", "songs":
			var m := MainMenu.new()
			add_child(m)
			if args[1] == "songs":
				m.songs()
			for i in 6:
				await get_tree().process_frame
			await save(args[0] + "/" + args[1])
		"garage":
			# Each name is a stock chassis, or "shuffle" and a number.
			for i in range(2, args.size()):
				var b: CarBuild
				if args[i].begins_with("shuffle"):
					var rng := RandomNumberGenerator.new()
					rng.seed = int(args[i])
					b = CarBuild.shuffled(rng)
				else:
					b = CarBuild.stock(args[i])
				Garage.builds[0] = b
				Garage.current = 0
				var g := GarageScreen.new()
				add_child(g)
				for k in 4:
					await get_tree().process_frame
				await save("%s/garage_%d_%s" % [args[0], i, args[i]])
				g.queue_free()
				await get_tree().process_frame
		"story":
			# Nothing for the chapter list, or a street chapter's number (from 0)
			var node: Node = StoryScreen.new()
			if args.size() > 2:
				node = StoryDrive.new()
				(node as StoryDrive).chapter = int(args[2])
			add_child(node)
			RenderingServer.render_loop_enabled = args.size() <= 2
			for i in 150 if args.size() > 2 else 6:
				await get_tree().process_frame
			RenderingServer.render_loop_enabled = true
			for i in 4:
				await get_tree().process_frame
			await save("%s/story_%s" % [args[0], args[2] if args.size() > 2 else "list"])
		"place":
			# raceway or playground, then x,y,z,heading,tilt for a drone; "car" for the player's own view
			var d: DrivePlace = Raceway.new() if args[2] == "raceway" else Playground.new()
			add_child(d)
			if d is Raceway:
				d.begin(Raceway.Mode.RACE)
			for i in range(3, args.size()):
				if args[i] != "car":
					var v := args[i].split_floats(",")
					var drone := Camera3D.new()
					drone.far = 2000
					drone.position = Vector3(v[0], v[1], v[2])
					drone.rotation = Vector3(deg_to_rad(v[4]), deg_to_rad(v[3]), 0)
					add_child(drone)
					drone.current = true
				RenderingServer.render_loop_enabled = false # Undrawn frames are fast; needs --fixed-fps.
				for k in 180:
					await get_tree().process_frame
				RenderingServer.render_loop_enabled = true
				for k in 6:
					await get_tree().process_frame
				await save("%s/%s_%d" % [args[0], args[2], i - 2])
		"city":
			# hour, weather, then places as x,z,heading in degrees[,height for a drone view]
			Cruise.start_hour = args[2].to_float()
			Cruise.start_weather = int(args[3])
			Cruise.time_flows = false
			var c := Cruise.new()
			add_child(c)
			c.wet = 1.0 if c.weather == 2 else 0.0
			c.hud.say("", 0)
			for i in range(4, args.size()):
				var v := args[i].split_floats(",")
				c.travel(Transform3D(Basis(Vector3.UP, deg_to_rad(v[2])), Vector3(v[0], maxf(c.city.height(v[0], v[1]), 0) + 0.5, v[1])))
				var drone: Camera3D
				if v.size() > 3:
					drone = Camera3D.new()
					drone.far = 3000
					drone.position = Vector3(v[0], v[3], v[1])
					drone.rotation = Vector3(-0.45, deg_to_rad(v[2]), 0)
					drone.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
					add_child(drone)
					drone.current = true
				c.traffic.set_amount(3)
				RenderingServer.render_loop_enabled = false # Undrawn frames are fast; needs --fixed-fps.
				for k in 40:
					await get_tree().process_frame
				RenderingServer.render_loop_enabled = true
				for k in 8:
					await get_tree().process_frame
				await save("%s/city_%s_%d" % [args[0], args[2], i - 3])
				if drone:
					drone.queue_free()
		"run":
			var r := RhythmRun.new()
			r.song_key = args[2]
			r.level = int(args[3])
			r.autopilot = true
			add_child(r)
			while r.clock == null:
				await get_tree().process_frame
			r.clock.free_running = true
			for i in range(4, args.size()):
				var at := args[i].to_float()
				# Undrawn frames are fast; smoke needs the last second and a half drawn.
				RenderingServer.render_loop_enabled = false
				if r.clock.time < at - 4.0:
					r.clock.seek(at - 4.0)
					r._place_car(at - 4.0)
				while r.clock.time < at - 0.8:
					await get_tree().process_frame
				RenderingServer.render_loop_enabled = true
				while r.clock.time < at:
					await get_tree().process_frame
				await save("%s/%s_%s" % [args[0], args[2], args[i]])
	get_tree().quit()


func save(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path + ".png")
