extends Node
## Drives each street chapter of the story with the simulated driver, and checks that losing works too.
## Args: chapter numbers to run (default: all street chapters).

var failures: Array[String] = []


func check(label: String, ok: bool) -> void:
	print("%-60s %s" % [label, "ok" if ok else "FAILED"])
	if not ok:
		failures.append(label)


func _ready() -> void:
	Settings.path = "user://test_settings.json"
	Garage.path = "user://test_story_garage.json"
	Progress.path = "user://test_story_%d.json" % OS.get_process_id()
	seed(3)
	check("nothing is awake at first", Story.ORDER.all(func(d: String) -> bool: return not Story.awake(d, 0)))
	check("everything is awake at the end", Story.ORDER.all(func(d: String) -> bool: return Story.awake(d, Story.CHAPTERS.size())))
	var wanted: Array = Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a.is_valid_int()).map(func(a: String) -> int: return int(a))
	for i in Story.CHAPTERS.size():
		var kind: String = Story.CHAPTERS[i].kind
		if kind in ["song", "race"] or wanted and i not in wanted:
			continue
		await _play(i, true)
		if kind in ["escape", "duel"]:
			await _play(i, false)
	print("story: OK" if failures.is_empty() else "story: FAILED\n  " + "\n  ".join(failures))
	get_tree().quit(0 if failures.is_empty() else 1)


func _play(i: int, driving: bool) -> void:
	var d := StoryDrive.new()
	d.chapter = i
	add_child(d)
	d.car.player_controlled = false
	d.car.can_reverse = false
	var pilot := PathDriver.new()
	if d.line.size() > 1:
		pilot.follow(d.line)
		pilot.lane = 2.4
		pilot.skill = 1.0
	var ticks := 0
	while not d.over and ticks < 120 * 420:
		if d.plan.kind == "drift":
			d.slide_total = d.plan.need if ticks > 240 else 0
		elif driving:
			pilot.drive(d.car, 1.0 / 120)
		else:
			d.car.brake = 1.0
		await get_tree().physics_frame
		ticks += 1
		if "-v" in OS.get_cmdline_user_args() and ticks % 1200 == 0:
			print("   %d s  me %d/%d %.0f m/s at %s   rival %d  hurry %.2f  nearest chaser %.0f" % [ticks / 120, pilot.index, d.line.size(), d.car.speed, d.car.global_position.round(), d.rival.driver.index if d.rival else -1, d.rival.hurry if d.rival else 0.0, d._convoy.map(func(c: AiCar) -> float: return c.global_position.distance_to(d.car.global_position)).min() if d._convoy else 0.0])
	var text := "%d. %s, %s: %.0f s, %d of %d gates" % [i + 1, d.plan.title, "driven" if driving else "parked", ticks / 120.0, d.hits, d.gates.size()]
	var won: bool = d.over and d.hud._message.text == "Chapter cleared"
	# Nobody can time delivery windows without looking, so the blind driver only has to finish.
	check(text, d.over if d.plan.kind == "beat" else won == driving and d.over)
	d.queue_free()
	await get_tree().process_frame
