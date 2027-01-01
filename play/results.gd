class_name Results
extends PanelContainer
## Grade, score, leaderboard, and a picture of the road you drove.

var run: RhythmRun
var summary := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 60)
	var infinite: bool = run.mode in [RhythmRun.Mode.ZEN, RhythmRun.Mode.SURVIVAL]
	var song: Dictionary = Library.songs.get(run.song_key, {title = "", artist = ""})
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 560
	left.add_child(Ui.label("Infinite" if infinite else song.title, 44))
	left.add_child(Ui.label("%d songs driven" % summary.songs if infinite else "%s   %s%s" % [song.artist, Track.LEVELS[run.level].name, "  remix %d" % run.remix if run.remix else ""], 20, Color(1, 1, 1, 0.6)))
	if summary.grade:
		left.add_child(Ui.label(summary.grade, 150, Game.song_color(run.song_key)))
	left.add_child(Ui.label("%d" % summary.score, 48))
	left.add_child(Ui.label("%.1f%% accuracy     best combo %d" % [summary.accuracy * 100, summary.combo]))
	if not infinite:
		var c: Dictionary = summary.counts
		left.add_child(Ui.label("Perfect %d    Smooth %d    Clean %d    Clips %d    Crashes %d" % [c.Perfect, c.Smooth, c.Clean, c.clips, c.crashes], 18, Color(1, 1, 1, 0.7)))
		if summary.get("bonus", 0) > 0:
			left.add_child(Ui.label("Pull-up bonus %d" % summary.bonus, 22, Ui.WARM))
		if not run.autopilot:
			Garage.earn((summary.score + summary.get("bonus", 0)) / 1500.0)
		if run.challenge:
			var won: bool = summary.score > run.challenge.score
			left.add_child(Ui.label("%s %s's %d" % ["You beat" if won else "Not yet:", run.challenge.name, run.challenge.score], 26, Ui.WARM))
		elif run.practiced:
			left.add_child(Ui.label("Practice run, not ranked", 20, Ui.WARM))
		var board := Scores.board_key(run.song_key, run.level, run.remix)
		var rank := 0 if run.autopilot or run.practiced or run.challenge else Scores.add(board, {score = summary.score, accuracy = summary.accuracy, grade = summary.grade,
			combo = summary.combo, date = Time.get_date_string_from_system()}, run.tape)
		if rank == 1:
			left.add_child(Ui.label("New best!", 26, Ui.WARM))
		var n := 0
		for e: Dictionary in Scores.top(board).slice(0, 5):
			n += 1
			left.add_child(Ui.label("%d.  %07d   %s   %.1f%%   %s" % [n, e.score, e.grade, e.accuracy * 100, e.get("date", "")], 18, Ui.WARM if n == rank else Color(1, 1, 1, 0.7)))
	var again := Ui.button("Again", run.restart)
	var buttons := [again]
	if run.mission >= 0:
		var won: bool = summary.accuracy >= Story.CHAPTERS[run.mission].need and not run.practiced
		left.add_child(Ui.label("Chapter cleared" if won else "Not this time. " + Story.goal_text(Story.CHAPTERS[run.mission]), 26, Ui.WARM))
		var next := Ui.button("Continue" if won else "Back to the story", Story.finish.bind(run.mission, won))
		buttons = [next, again] if won else [again, next]
		again = buttons[0]
	elif not infinite:
		if not run.practiced and not run.challenge:
			buttons.append(Ui.button("Save challenge", func() -> void:
				var file := Challenge.save(run, summary.score)
				run.hud.say("Saved %s\nSend it to a friend; they drop it on the game window." % file if file else "Could not save the file", 5)))
		buttons.append(Ui.button("Remix", func() -> void:
			run.challenge = {}
			run.remix += 1
			run.restart()))
		buttons.append(Ui.button("Watch replay", func() -> void:
			run.recording = run.tape
			run.mode = RhythmRun.Mode.REPLAY
			run.restart()))
	buttons.append(Ui.button("Save postcard", _save_postcard))
	buttons.append(Ui.button("Menu", Game.menu))
	left.add_child(Ui.row(buttons))
	var map := RoadMap.new()
	map.run = run
	map.size_flags_horizontal = SIZE_EXPAND_FILL
	map.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(Ui.row([left, map]))
	again.grab_focus()


func _save_postcard() -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var folder := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if folder.is_empty():
		folder = OS.get_user_data_dir()
	var path := folder.path_join("SIDECHAIN %s.png" % Time.get_datetime_string_from_system().replace(":", "-"))
	run.hud.say("Saved %s" % path if image.save_png(path) == OK else "Could not save to %s" % folder, 4)


## The road from above with your line over it, colored by speed.
class RoadMap extends Control:
	var run: RhythmRun

	func _draw() -> void:
		var track := run.track
		var box := Rect2(track.points[0].x, track.points[0].z, 0, 0)
		for p in track.points:
			box = box.expand(Vector2(p.x, p.z))
		box = box.grow(40)
		var zoom := minf(size.x / box.size.x, size.y / box.size.y)
		var middle := box.get_center()
		var spot := func(p: Vector3) -> Vector2: return (Vector2(p.x, p.z) - middle) * zoom + size / 2
		var line := PackedVector2Array()
		for i in range(0, track.points.size(), 3):
			line.append(spot.call(track.points[i]))
		var color := Game.song_color(run.song_key)
		draw_polyline(line, Color(color, 0.25), maxf(Track.ROAD_HALF * 2 * zoom, 5), true)
		var tape := run.tape.data
		var drive := PackedVector2Array()
		for i in range(0, tape.size(), Recording.STRIDE * 4):
			drive.append(spot.call(Vector3(tape[i], 0, tape[i + 2])))
		if drive.size() > 1 and run.mode == RhythmRun.Mode.SONG:
			draw_polyline(drive, Color(1, 1, 1, 0.85), 1.5, true)
		for d in track.drops:
			draw_circle(spot.call(track.place(track.distance_at(track.beat_times[d])).origin), 5, color)
