class_name SongEditor
extends Control
## Fixes what the analysis got wrong, and reshapes the road: tempo, beat offset, drops, corners, lane width.

var key := ""
var edit := {}
var song := {}
var track: Track
var clock := SongClock.new()
var _line := Timeline.new()
var _info := Ui.label("", 18)
var _click := true
var _last_beat := -1
var _offset := Ui.label("")
var _play: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(MenuBackdrop.new())
	add_child(clock)
	edit = Library.edits.get(key, {}).duplicate(true)
	_line.editor = self
	_line.custom_minimum_size.y = 260
	_play = Ui.button("Play / pause", _toggle)
	var click := CheckButton.new()
	click.text = "Click on beats"
	click.button_pressed = true
	click.toggled.connect(func(on: bool) -> void: _click = on)
	var width := HSlider.new()
	width.min_value = 0.8
	width.max_value = 1.5
	width.step = 0.05
	width.value = edit.get("width", 1.0)
	width.custom_minimum_size = Vector2(240, 30)
	width.value_changed.connect(func(v: float) -> void: _change("width", v))
	var page := Ui.column([Ui.label(Library.songs[key].title, 40),
		Ui.label("Click the timeline to move. Everything below happens at the white line.", 18, Color(1, 1, 1, 0.6)),
		_line, _info,
		Ui.row([_play, Ui.button("-4 beats", _step.bind(-4)), Ui.button("+4 beats", _step.bind(4)), click]),
		Ui.row([Ui.label("Tempo"), Ui.button("Half", _tempo.bind(0.5)), Ui.button("As found", _tempo.bind(1.0)), Ui.button("Double", _tempo.bind(2.0)),
			Ui.label("     Beats"), Ui.button("Earlier", _shift.bind(-0.005)), _offset, Ui.button("Later", _shift.bind(0.005)), Ui.button("Bar starts one beat later", func() -> void: _change("bar", (int(edit.get("bar", 0)) + 1) % 4))]),
		Ui.row([Ui.label("Drop"), Ui.button("Add here", _add_drop), Ui.button("Remove nearest", _remove_drop),
			Ui.label("     Corner"), Ui.button("Other way", _mark.bind("flip")), Ui.button("Make it straight", _mark.bind("rest")), Ui.button("Make it a drift", _mark.bind("drift"))]),
		Ui.row([Ui.label("Lane width"), width]),
		Ui.row([Ui.button("Save", _save), Ui.button("Undo all changes", func() -> void:
			edit = {}
			width.value = 1.0
			_rebuild()), Ui.button("Back without saving", Game.menu)])])
	page.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 50)
	add_child(page)
	_rebuild()
	_play.grab_focus()


func _rebuild() -> void:
	song = Library.corrected(Library._raw_analysis(key), edit) if edit else Library._raw_analysis(key)
	track = Track.make(song, key, MainMenu.last_level)
	_offset.text = "%+d ms" % roundi(edit.get("offset", 0.0) * 1000)
	_info.text = "%.1f BPM    %d drops    %d drifts on %s" % [song.bpm, song.drops.size(), track.corners.filter(func(c: Array) -> bool: return c[2] != 0).size(), Track.LEVELS[MainMenu.last_level].name]
	_line.queue_redraw()


func _change(what: String, value: Variant) -> void:
	edit[what] = value
	_rebuild()


func _toggle() -> void:
	if clock.running:
		clock.stop()
	else:
		var at := maxf(clock.time, 0.0)
		clock.free_running = DisplayServer.get_name() == "headless"
		clock.start(Library.stream(key), song.length, 0.0)
		clock.seek(at)


func _step(beats: int) -> void:
	var i := clampi(roundi(track.beat_at(clock.time)) + beats, 0, song.beats.size() - 1)
	clock.seek(song.beats[i])
	_line.queue_redraw()


func _tempo(times: float) -> void:
	# Drops and corner marks are kept as times, so they survive a tempo change.
	_change("tempo", times)


func _shift(by: float) -> void:
	_change("offset", clampf(edit.get("offset", 0.0) + by, -0.5, 0.5))


func _add_drop() -> void:
	edit.drops_removed = edit.get("drops_removed", []).filter(func(t: float) -> bool: return absf(t - clock.time) > 2.0)
	_change("drops_added", edit.get("drops_added", []) + [clock.time])


func _remove_drop() -> void:
	var near := INF
	for d: float in song.drops:
		if absf(song.beats[int(d)] - clock.time) < absf(near - clock.time):
			near = song.beats[int(d)]
	if near < INF:
		edit.drops_added = edit.get("drops_added", []).filter(func(t: float) -> bool: return absf(t - near) > 2.0)
		_change("drops_removed", edit.get("drops_removed", []) + [near])


## Changes the corner under the line. Doing the same thing again takes it back.
func _mark(what: String) -> void:
	var at: float = track.corner_at(clock.time)[0]
	var list: Array = edit.get(what, []).duplicate()
	var had := list.size()
	list = list.filter(func(t: float) -> bool: return absf(t - at) > 0.35)
	if list.size() == had:
		list.append(at)
	for other: String in ["rest", "drift"]:
		if what in ["rest", "drift"] and other != what:
			edit[other] = edit.get(other, []).filter(func(t: float) -> bool: return absf(t - at) > 0.35)
	_change(what, list)


func _save() -> void:
	if edit:
		Library.edits[key] = edit
	else:
		Library.edits.erase(key)
	Library.save()
	Game.menu()


func _process(_dt: float) -> void:
	if not clock.running:
		return
	_line.queue_redraw()
	var beat := int(track.beat_at(clock.time))
	if beat != _last_beat:
		_last_beat = beat
		if _click and clock.time > 0.0:
			Game.sfx.play("count", 1.5 if posmod(beat - int(song.bar), 4) == 0 else 1.0)


## The whole song above, a close-up of the next seconds below.
class Timeline extends Control:
	var editor: SongEditor
	const CLOSE := 16.0

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var t: float = event.position.x / size.x
			editor.clock.seek(t * editor.song.length if event.position.y < size.y / 2 else maxf(editor.clock.time + (t - 0.5) * CLOSE, 0.0))
			queue_redraw()

	func _draw() -> void:
		var s := editor.song
		var h := size.y / 2 - 8
		var now := maxf(editor.clock.time, 0.0)
		_part(0.0, s.length, 0.0, h)
		draw_rect(Rect2(now / s.length * size.x - 1, 0, 2, h), Color.WHITE)
		var from := now - CLOSE / 2
		_part(from, from + CLOSE, h + 16, h)
		for i in s.beats.size():
			var x: float = (s.beats[i] - from) / CLOSE * size.x
			if x > 0 and x < size.x:
				var first := posmod(i - int(s.bar), 4) == 0
				draw_rect(Rect2(x, h + 16, 2 if first else 1, h), Color(1, 1, 1, 0.5 if first else 0.2))
		draw_rect(Rect2(size.x / 2 - 1, h + 10, 3, h + 6), Color.WHITE)

	func _part(from: float, to: float, top: float, h: float) -> void:
		var s := editor.song
		var color := Game.song_color(editor.key)
		draw_rect(Rect2(0, top, size.x, h), Color(0, 0, 0, 0.35))
		# Left drifts sit in the lower half, right drifts in the upper.
		for c: Array in editor.track.corners:
			var a: float = clampf((c[0] - from) / (to - from), 0, 1) * size.x
			var b: float = clampf((c[1] - from) / (to - from), 0, 1) * size.x
			if b > a and c[2] != 0:
				draw_rect(Rect2(a, top + (0.0 if c[2] > 0 else h / 2), maxf(b - a - 1, 1), h / 2), Color(Color("ffb36b") if c[3] == 2 else color, 0.35))
		var n: int = s.energy.size()
		for i in int(size.x / 4):
			var t := from + (to - from) * i * 4 / size.x
			if t > 0 and t < s.length:
				var e: float = s.energy[clampi(int(editor.track.beat_at(t)), 0, n - 1)]
				draw_rect(Rect2(i * 4, top + h - e * h * 0.9, 2, e * h * 0.9), Color(1, 1, 1, 0.3))
		for d: float in s.drops:
			var x: float = (s.beats[int(d)] - from) / (to - from) * size.x
			if x >= 0 and x <= size.x:
				draw_rect(Rect2(x - 1, top, 3, h), Color("ff5a3c"))
