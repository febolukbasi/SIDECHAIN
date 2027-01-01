extends Node
## Saves pictures of a screen. Needs a display; see README.
## Usage: godot res://tests/shots.tscn -- <folder> <menu | songs | run song level seconds... >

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
