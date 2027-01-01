class_name MainMenu
extends Control
## Front door: pick a mode, pick a song.

var _page := Control.new()
var _note := Ui.label("", 18, Ui.WARM)
var _list: ItemList
var _detail := VBoxContainer.new()
var _keys: Array = []
var _filter := {text = "", favorites = false, playlist = ""}

static var last_song := "last_train_to_halcyon"
static var last_level := 1


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var back := MenuBackdrop.new()
	add_child(back)
	_page.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 70)
	add_child(_page)
	_note.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	_note.offset_top = -44
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_note)
	Library.import_failed.connect(func(why: String) -> void: _note.text = why)
	Library.changed.connect(_refresh)
	Library.analyzed.connect(func(_k: String) -> void: _refresh())
	home()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		home()


func _open(content: Control) -> void:
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	_list = null
	content.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_page.add_child(content)


func home() -> void:
	var first := Ui.button("Play a song", songs)
	var items: Array = [Ui.label("SIDECHAIN", 84), Ui.label("drift between the beats", 22, Color(1, 1, 1, 0.55)), Ui.label("", 20), first,
		Ui.button("Quick play", quick_play),
		Ui.button("Story", func() -> void: Game.show_screen(StoryScreen.new())),
		Ui.button("Daily road", daily),
		Ui.button("Infinite", infinite),
		Ui.button("Cruise the city", func() -> void: Game.show_screen(Cruise.new())),
		Ui.button("Racetrack", func() -> void: Game.show_screen(Raceway.new())),
		Ui.button("Playground", func() -> void: Game.show_screen(Playground.new())),
		Ui.button("Midnight drive", func() -> void:
			var c := Cruise.new()
			c.midnight = true
			Game.show_screen(c)),
		Ui.button("Play with friends", func() -> void: Game.show_screen(RoomScreen.new())),
		Ui.button("Garage", func() -> void: Game.show_screen(GarageScreen.new())),
		Ui.button("Driving practice", func() -> void: Game.show_screen(load("res://world/test_area.tscn").instantiate())),
		Ui.button("Match sound to your speakers", func() -> void: Game.show_screen(Calibration.new())),
		Ui.button("Quit", get_tree().quit)]
	var col := Ui.column(items)
	for b: Control in items:
		if b is Button:
			b.custom_minimum_size.x = 340
			b.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_open(col)
	first.grab_focus()


func quick_play() -> void:
	var from: Array = Library.favorites if not Library.favorites.is_empty() else Library.songs.keys()
	last_song = from.pick_random()
	play()


## The same road for everyone in the world today, with no server involved.
func daily() -> void:
	var day := Time.get_date_string_from_system(true)
	last_song = Library.INCLUDED.keys()[absi(day.hash()) % Library.INCLUDED.size()]
	last_level = 2
	play(int(day.replace("-", "")))


func play(remix := 0) -> void:
	var run := RhythmRun.new()
	run.song_key = last_song
	run.level = last_level
	run.remix = remix
	Game.show_screen(run)


# Songs

func songs() -> void:
	var search := LineEdit.new()
	search.placeholder_text = "Search"
	search.size_flags_horizontal = SIZE_EXPAND_FILL
	search.text = _filter.text
	search.text_changed.connect(func(t: String) -> void:
		_filter.text = t
		_refresh())
	var names: Array = ["All songs", "Favorites"] + Library.playlists.keys()
	var which := Ui.options(names, 0, func(i: int) -> void:
		_filter.favorites = i == 1
		_filter.playlist = names[i] if i > 1 else ""
		_refresh())
	_filter.favorites = false
	_filter.playlist = ""
	_list = ItemList.new()
	_list.size_flags_vertical = SIZE_EXPAND_FILL
	_list.item_selected.connect(func(i: int) -> void:
		last_song = _keys[i]
		_show_song())
	_list.item_activated.connect(func(_i: int) -> void: play())
	var left := Ui.column([Ui.row([Ui.button("Back", home), search, which]), _list, Ui.row([Ui.button("Add files", _pick.bind(false)), Ui.button("Add a folder", _pick.bind(true)), Ui.label("or drop them on this window", 16, Color(1, 1, 1, 0.5))])])
	left.custom_minimum_size.x = 760
	var right := PanelContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	_detail = VBoxContainer.new()
	right.add_child(_detail)
	var all := Ui.row([left, right])
	all.add_theme_constant_override("separation", 30)
	var list := _list
	_open(all)
	_list = list
	_refresh()
	_list.grab_focus()


func _pick(folder: bool) -> void:
	var d := FileDialog.new()
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.use_native_dialog = true
	d.file_mode = FileDialog.FILE_MODE_OPEN_DIR if folder else FileDialog.FILE_MODE_OPEN_FILES
	if not folder:
		d.filters = ["*.mp3, *.ogg, *.wav;Music"]
	d.files_selected.connect(Library.import_paths)
	d.dir_selected.connect(func(path: String) -> void: Library.import_paths([path]))
	add_child(d)
	d.popup_centered(Vector2i(900, 600))


func _refresh() -> void:
	if _list == null:
		return
	_keys = Library.find(_filter.text, _filter.favorites, _filter.playlist)
	_list.clear()
	for k: String in _keys:
		var s: Dictionary = Library.songs[k]
		_list.add_item("%s%s%s" % ["★  " if k in Library.favorites else "", s.title, "   " + s.artist if s.artist else ""])
	if last_song not in _keys and not _keys.is_empty():
		last_song = _keys[0]
	if last_song in _keys:
		_list.select(_keys.find(last_song))
	_show_song()


func _show_song() -> void:
	for c in _detail.get_children():
		c.queue_free()
	if last_song not in _keys:
		_detail.add_child(Ui.label("No songs here yet."))
		return
	var s: Dictionary = Library.songs[last_song]
	var info := Library.analysis(last_song)
	if not s.included:
		var art := SongTags.cover(s.path)
		if art:
			var pic := TextureRect.new()
			pic.texture = art
			pic.custom_minimum_size = Vector2(180, 180)
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
			_detail.add_child(pic)
	_detail.add_child(Ui.label(s.title, 36))
	_detail.add_child(Ui.label(s.artist, 20, Color(1, 1, 1, 0.6)))
	if info.is_empty():
		Library.request(last_song, true)
		_detail.add_child(Ui.label("Reading the song in the background...", 18, Ui.WARM))
	else:
		_detail.add_child(Ui.label("%d:%02d     %s     %d drops" % [int(info.length) / 60, int(info.length) % 60,
			"%d BPM" % roundi(info.bpm) if info.confidence >= 0.32 else "no steady beat", info.drops.size()], 18, Color(1, 1, 1, 0.8)))
		var curve := EnergyCurve.new()
		curve.song = info
		curve.color = Game.song_color(last_song)
		curve.custom_minimum_size.y = 110
		_detail.add_child(curve)
	var levels: Array = Track.LEVELS.map(func(l: Dictionary) -> String: return l.name)
	_detail.add_child(Ui.row([Ui.label("Difficulty"), Ui.options(levels, last_level, func(i: int) -> void:
		last_level = i
		_show_song())]))
	if not info.is_empty():
		var road := Track.make(info, last_song, last_level)
		var drifts := road.corners.filter(func(c: Array) -> bool: return c[2] != 0).size()
		_detail.add_child(Ui.label("%.1f km of road, %d drifts, %d a minute" % [road.total_length() / 1000, drifts, drifts / maxf(info.length / 60.0, 0.1)], 18, Color(1, 1, 1, 0.8)))
	_detail.add_child(Ui.row([Ui.button("Drive", play), Ui.button("Remix", func() -> void: play(randi_range(1, 9999))),
		Ui.button("Unfavorite" if last_song in Library.favorites else "Favorite", func() -> void: Library.toggle_favorite(last_song))]))
	var extras := [_playlist_picker(), Ui.button("Edit", func() -> void:
		if not Library.analysis(last_song).is_empty():
			var e := SongEditor.new()
			e.key = last_song
			Game.show_screen(e))]
	if not s.included:
		extras.append(Ui.button("Remove from list", func() -> void: Library.remove(last_song)))
	_detail.add_child(Ui.row(extras))
	var best := Scores.top(Scores.board_key(last_song, last_level, 0))
	_detail.add_child(Ui.label("Best drives" if not best.is_empty() else "No drives yet", 18, Ui.WARM))
	for e: Dictionary in best.slice(0, 5):
		_detail.add_child(Ui.label("%07d   %s   %.1f%%   %s" % [e.score, e.grade, e.accuracy * 100, e.get("date", "")], 18))


func _playlist_picker() -> OptionButton:
	var names: Array = ["Add to playlist..."] + Library.playlists.keys() + ["New playlist"]
	var key := last_song
	return Ui.options(names, 0, func(i: int) -> void:
		if i == 0:
			return
		var title: String = names[i]
		if i == names.size() - 1:
			title = "Playlist %d" % (Library.playlists.size() + 1)
			Library.playlists[title] = []
		if key not in Library.playlists[title]:
			Library.playlists[title].append(key)
		Library.save()
		_note.text = "Added to %s" % title)


# Infinite

func infinite() -> void:
	var names: Array = ["All songs", "Favorites"] + Library.playlists.keys()
	var pick := {list = 0, shuffle = true}
	var start := func(mode: RhythmRun.Mode) -> void:
		var i: int = pick.list
		var keys := Library.find("", i == 1, names[i] if i > 1 else "")
		if keys.is_empty():
			_note.text = "That list is empty."
			return
		if pick.shuffle:
			keys.shuffle()
		var run := RhythmRun.new()
		run.playlist = keys
		run.level = last_level
		run.mode = mode
		Game.show_screen(run)
	var shuffle := CheckButton.new()
	shuffle.text = "Shuffle"
	shuffle.button_pressed = true
	shuffle.toggled.connect(func(on: bool) -> void: pick.shuffle = on)
	var zen := Ui.button("Zen: no failure, just drive", start.bind(RhythmRun.Mode.ZEN))
	_open(Ui.column([Ui.label("Infinite", 54), Ui.label("One endless road through your songs.", 20, Color(1, 1, 1, 0.6)),
		Ui.row([Ui.label("Songs"), Ui.options(names, 0, func(i: int) -> void: pick.list = i), shuffle]),
		Ui.row([Ui.label("Difficulty"), Ui.options(Track.LEVELS.map(func(l: Dictionary) -> String: return l.name), last_level, func(i: int) -> void: last_level = i)]),
		zen, Ui.button("Survival: three mistakes, slowly harder", start.bind(RhythmRun.Mode.SURVIVAL)), Ui.button("Back", home)]))
	zen.grab_focus()


## A song's shape: energy over time, with drops marked.
class EnergyCurve extends Control:
	var song := {}
	var color := Color.WHITE

	func _draw() -> void:
		var n: int = song.energy.size()
		for i in int(size.x / 4):
			var e: float = song.energy[mini(int(i * 4 / size.x * n), n - 1)]
			draw_rect(Rect2(i * 4, size.y - 6 - e * (size.y - 24), 3, 6 + e * (size.y - 24)), Color(color, 0.35 + e * 0.5))
		for d: float in song.drops:
			draw_circle(Vector2(song.beats[int(d)] / song.length * size.x, 6), 5, Color.WHITE)
