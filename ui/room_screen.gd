class_name RoomScreen
extends Control
## Host or join a room, pick songs together, and start rounds.

var _page := Control.new()
var _note := Ui.label("", 18, Ui.WARM)
var _people: VBoxContainer
var _queue: VBoxContainer
var _code: Label
var _status: Label
var _start: Button
var _built_for := ""

static var mode := 0
static var level := 1
static var song := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(MenuBackdrop.new())
	_page.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 50)
	add_child(_page)
	_note.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	_note.offset_top = -40
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.text = Game.room_note
	Game.room_note = ""
	add_child(_note)
	Net.roster_changed.connect(_refresh)
	Net.left.connect(func(why: String) -> void:
		_note.text = why
		_refresh())
	Net.consent_needed.connect(_ask)
	Net.round_over.connect(func(_r: Array) -> void: _refresh())
	_refresh()


func _refresh() -> void:
	var want := "door" if not Net.online() else "connecting" if Net.players.is_empty() else "room"
	if want != _built_for:
		_built_for = want
		for c in _page.get_children():
			c.queue_free()
		_people = null
		match want:
			"door":
				_door()
			"connecting":
				_show(Ui.column([Ui.label("Connecting...", 32), Ui.button("Cancel", func() -> void: Net.leave())]))
			"room":
				_room()
	if want == "room":
		_fill()


func _show(what: Control) -> void:
	what.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_page.add_child(what)


func _door() -> void:
	var who := LineEdit.new()
	who.text = Settings.player_name
	who.max_length = 20
	who.custom_minimum_size.x = 340
	who.text_changed.connect(func(t: String) -> void: Settings.player_name = t if t else "Driver")
	var code := LineEdit.new()
	code.placeholder_text = "Room code"
	code.custom_minimum_size.x = 340
	var enter := func(_t := "") -> void:
		Settings.save()
		_note.text = ""
		Net.join(code.text)
		_refresh()
	code.text_submitted.connect(enter)
	var open := Ui.button("Open a room", func() -> void:
		Settings.save()
		Net.host())
	_show(Ui.column([Ui.label("Play with friends", 54), Ui.row([Ui.label("Your name"), who]), open,
		Ui.row([code, Ui.button("Join", enter)]),
		Ui.label("2 to 8 players. Rooms are private and encrypted; only people with the code can join.", 18, Color(1, 1, 1, 0.6)),
		Ui.button("Back", Game.menu)]))
	open.grab_focus()


func _room() -> void:
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 620
	_code = Ui.label("", 20)
	left.add_child(Ui.label("Room", 40))
	left.add_child(_code)
	if Net.hosting():
		left.add_child(Ui.row([Ui.button("Copy code", func() -> void: DisplayServer.clipboard_set(Net.web_code if Net.web_code.length() == 16 else Net.lan_code)),
			Ui.button("Let friends join over the internet", func() -> void:
				_note.text = "Asking your router..."
				Net.open_router())]))
		_start = Ui.button("Start", func() -> void:
			if Library.analysis(MainMenu.last_song).is_empty():
				_note.text = "That song is still being read. Try again in a few seconds."
				Library.request(MainMenu.last_song, true)
			else:
				Net.start_round(MainMenu.last_song, Net.MODES[mode], level))
		var keys := Library.songs.keys()
		left.add_child(Ui.row([Ui.label("Song"), Ui.options(keys.map(func(k: String) -> String: return Library.songs[k].title), maxi(keys.find(MainMenu.last_song), 0), func(i: int) -> void: MainMenu.last_song = keys[i])]))
		left.add_child(Ui.row([Ui.options(Net.MODES, mode, func(i: int) -> void: mode = i),
			Ui.options(Track.LEVELS.map(func(l: Dictionary) -> String: return l.name), level, func(i: int) -> void: level = i), _start]))
	else:
		left.add_child(Ui.label("The host picks the mode and starts.", 18, Color(1, 1, 1, 0.6)))
	if Net.hosting():
		left.add_child(Ui.row([Ui.label("Or go together:"), Ui.button("City", Net.go.bind("city")), Ui.button("Track night", Net.go.bind("raceway")), Ui.button("Playground party", Net.go.bind("playground"))]))
	elif Net.place != "lobby":
		left.add_child(Ui.button("Join the others", func() -> void: Game._on_place(Net.place)))
	_status = Ui.label("", 18, Ui.WARM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_status)
	_people = VBoxContainer.new()
	left.add_child(_people)
	left.add_child(Ui.row([Ui.button("Garage", func() -> void: Game.show_screen(GarageScreen.new())), Ui.button("Leave room", func() -> void: Net.leave())]))

	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_child(Ui.label("Pass the Aux", 28))
	var mine := Library.songs.keys()
	var add := {i = 0}
	right.add_child(Ui.row([Ui.options(mine.map(func(k: String) -> String: return Library.songs[k].title), 0, func(i: int) -> void: add.i = i),
		Ui.button("Add to queue", func() -> void:
			Library.request(mine[add.i], true)
			Net.offer_song(mine[add.i]))]))
	if Net.hosting():
		right.add_child(Ui.button("Play the next one", func() -> void: Net.play_aux(Net.MODES[mode], level)))
	_queue = VBoxContainer.new()
	right.add_child(_queue)
	var results := VBoxContainer.new()
	for i in Game.room_results.size():
		var r: Dictionary = Game.room_results[i]
		results.add_child(Ui.label("%d.  %s   %d   %.1f%%" % [i + 1, r.name, r.score, r.accuracy * 100], 24 if i == 0 else 20, Ui.WARM if i == 0 else Color.WHITE))
	if not Game.room_results.is_empty():
		right.add_child(Ui.label("Last round", 28))
		right.add_child(results)
	var chat := RoomChat.new()
	chat.always_open = true
	chat.size_flags_vertical = SIZE_EXPAND_FILL
	right.add_child(chat)
	var both := Ui.row([left, right])
	both.add_theme_constant_override("separation", 40)
	_show(both)
	if _start:
		_start.grab_focus.call_deferred()


func _fill() -> void:
	if Net.hosting():
		_code.text = "Same network:  %s%s" % [Net.lan_code, "\nInternet:  " + Net.web_code if Net.web_code else ""]
		_start.disabled = Net.in_round
	else:
		_code.text = "Connected, %d ms" % Net.ping_ms()
	for c in _people.get_children():
		c.queue_free()
	for id: int in Net.players:
		var p: Dictionary = Net.players[id]
		var extra := "watching" if p.spectator else "%s  %d%%" % [p.source, p.progress * 100] if Net.in_round and p.source else ""
		_people.add_child(Ui.row([Ui.label("●", 20, CarBuild.from_dict(p.build).color("paint")), Ui.label("%s%s" % [p.name, "  ★%d" % p.wins if p.wins else ""]), Ui.label(extra, 18, Color(1, 1, 1, 0.6))]))
	_status.text = ""
	if Net.in_round:
		_status.text = "Getting ready: %s\n%s" % [Net.meta.get("title", "..."), Net.stream_estimate()]
	for c in _queue.get_children():
		c.queue_free()
	for a: Dictionary in Net.aux:
		_queue.add_child(Ui.row([Ui.button("♥ %d" % a.votes.size(), Net.vote.bind(a.id)), Ui.label("%s   (%s)" % [a.title, Net.players.get(a.owner, {name = "gone"}).name])]))


func _ask(title: String) -> void:
	var d := ConfirmationDialog.new()
	d.title = "Room Stream"
	d.dialog_text = "A friend doesn't have \"%s\".\nStream it to this private room?\n\n%s\n\nIt goes only to friends in this room, stays in memory, and is cleared afterward.\nOnly stream music you're allowed to share. You'll be asked once per session." % [title, Net.stream_estimate()]
	d.ok_button_text = "Stream it"
	d.cancel_button_text = "No"
	d.confirmed.connect(Net.consent.bind(true))
	d.canceled.connect(Net.consent.bind(false))
	add_child(d)
	d.popup_centered()
