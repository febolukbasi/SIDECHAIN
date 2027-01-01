extends Node
## Rewind, section loops, pull-ups, call and response, challenge files, song edits, tuned tires, and remapping.

var failures: Array[String] = []
var verbose := "-v" in OS.get_cmdline_user_args()
const DIR := "user://extras_test"


func check(label: String, value: float, low: float, high: float) -> void:
	if verbose:
		print("%-44s %8.3f  (%s to %s)" % [label, value, low, high])
	if not (value >= low and value <= high):
		failures.append("%s: %.3f, expected %s to %s" % [label, value, low, high])


func press(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame


func wait_until(test: Callable, seconds: float) -> void:
	for i in int(seconds * 120):
		if test.call():
			return
		await get_tree().physics_frame


func _ready() -> void:
	Settings.path = DIR + "/settings.json"
	Library.folder = DIR
	Scores.folder = DIR
	DirAccess.make_dir_recursive_absolute(DIR)
	_edits()
	_tuning()
	_remap()
	await _run()
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))
	print("extras: OK" if failures.is_empty() else "extras: FAILED\n  " + "\n  ".join(failures))
	get_tree().quit(0 if failures.is_empty() else 1)


func _edits() -> void:
	var raw := Library.analysis("undertow")
	var plain := Track.make(raw, "undertow", 2)
	var c: Array = plain.corners.filter(func(k: Array) -> bool: return k[2] != 0 and k[0] > 30.0)[0]
	for what: String in ["flip", "rest"]:
		var t := Track.make(Library.corrected(raw, {what: [c[0]]}), "undertow", 2)
		var now := t.corner_at(c[0] + 0.1)
		check("corner edit: " + what, now[2] * c[2], -1 if what == "flip" else 0, -1 if what == "flip" else 0)
		check("edited road is driveable", t.problems().size(), 0, 0)
	var wide := Track.make(Library.corrected(raw, {"width": 1.5}), "undertow", 4)
	check("widest lanes still driveable", wide.problems().size(), 0, 0)
	check("lane got wider", wide.lane_halves[500] / Track.make(raw, "undertow", 4).lane_halves[500], 1.3, 1.6)
	var before := Scores.board_key("undertow", 2, 0)
	Library.edits["undertow"] = {"width": 1.2}
	check("edited song has its own board", float(Scores.board_key("undertow", 2, 0) != before), 1, 1)
	Library.edits.erase("undertow")
	var e := SongEditor.new()
	e.key = "undertow"
	add_child(e)
	e.clock.seek(c[0] + 0.2)
	e._mark("flip")
	e._add_drop()
	e._shift(0.005)
	check("editor keeps changes", float(e.edit.flip.size() == 1 and e.edit.drops_added.size() == 1 and is_equal_approx(e.edit.offset, 0.005)), 1, 1)
	e._mark("flip")
	check("editor takes a change back", e.edit.flip.size(), 0, 0)
	e.queue_free()


func _tuning() -> void:
	# A tone at D with a fifth should be heard as D.
	var wav := CarSound._tones({147: 1.0, 220: 0.6, 294: 0.4}, 4.0, 1)
	check("finds the key of a D chord", SongAnalyzer.tonic(wav), 2, 2)
	for tonic in 12:
		var p := CarSound.in_key(1.0, tonic)
		var note := roundi(log(p) / log(2.0) * 12.0 + 9.0)
		check("tires sing root or fifth of %d" % tonic, float(posmod(note - tonic, 12) in [0, 7]), 1, 1)
		check("  and stay near natural pitch", p, 0.7, 1.45)


func _remap() -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_J
	check("remap accepted", float(Settings.remap("handbrake", e)), 1, 1)
	check("new key works", float(InputMap.action_has_event("handbrake", e)), 1, 1)
	var old := InputEventKey.new()
	old.physical_keycode = KEY_SPACE
	check("old key is free", float(InputMap.action_has_event("handbrake", old)), 0, 0)
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	check("controller is unchanged", float(InputMap.action_has_event("handbrake", pad)), 1, 1)
	Settings.reset_controls()
	check("defaults come back", float(InputMap.action_has_event("handbrake", old)), 1, 1)


func _run() -> void:
	var r := RhythmRun.new()
	r.song_key = "last_train_to_halcyon"
	r.level = 1
	r.autopilot = true
	add_child(r)
	await wait_until(func() -> bool: return r.clock != null and r.clock.time > 12.0, 40)
	r._pull_up = [] # The driver may well have earned one by now.
	var at := r.clock.time
	await press("rewind")
	check("rewinds three seconds", at - r.clock.time, 2.6, 3.1)
	check("rewound run isn't ranked", float(r.practiced), 1, 1)
	check("tape is cut too", r.tape.end() - r.clock.time, -0.2, 0.2)
	await wait_until(func() -> bool: return false, 2)
	check("still on the lane (m)", absf(r.here.y - r.track.value(r.track.lane_offsets, r.here.x)), 0, 4)
	# Loop.
	r.practice(true)
	var from := r.loop.x
	await wait_until(func() -> bool: return r.clock.time > r.loop.y - 0.1, 20)
	await wait_until(func() -> bool: return r.clock.time < r.loop.y - 3.0, 2)
	check("loops back (s from start)", r.clock.time - from, 0, 0.5)
	r.loop = Vector2.ZERO
	# Pull up: after a perfect drop, the repeat is worth bonus points and the score goes back.
	var drop: Array = r.track.corners.filter(func(c: Array) -> bool: return c[3] == 2)[0]
	r._encore = []
	r._pulled = {}
	r._jump(drop[1] - 1.0)
	await wait_until(func() -> bool: return r.clock.time > drop[1] + 0.05, 3)
	r._pull_up = []
	r._offer_pull_up()
	check("pull up is offered", r._pull_up.size(), 3, 3)
	var score := r.judge.score
	await press("rewind")
	check("back before the drop", drop[0] - r.clock.time, 2.5, 3.1)
	await wait_until(func() -> bool: return r.bonus > 0, 30)
	check("bonus is counted apart", r.bonus, 500, 50000)
	check("score is untouched", absf(r.judge.score - score), 0, 900)
	check("the song has answers to play", r.judge.answers.size(), 1, 30)
	# Challenge file.
	var bytes := Challenge.to_bytes(r.song_key, "Last Train", 1234, r.track, r.tape)
	var c := Challenge.from_bytes(bytes)
	check("challenge survives", float(c.get("score") == 1234 and c.track.points == r.track.points), 1, 1)
	check("damaged challenge refused", float(Challenge.from_bytes(bytes.slice(0, bytes.size() / 2)).is_empty() and Challenge.from_bytes(Crypto.new().generate_random_bytes(400)).is_empty()), 1, 1)
	r.queue_free()
	await get_tree().process_frame
	# Someone else's song that isn't here still plays, with a simple beat.
	var guest := RhythmRun.new()
	c.key = "not here"
	guest.challenge = c
	guest.given_track = c.track
	guest.song_key = c.key
	guest.level = c.track.level
	add_child(guest)
	await wait_until(func() -> bool: return guest.clock != null and guest.clock.time > 1.0, 20)
	check("challenge runs without the song", float(guest.clock != null and guest.clock.time > 1.0 and guest.ghost != null), 1, 1)
	guest.queue_free()
