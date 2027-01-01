extends Node
## Switches between screens and holds what is shared by all of them. Autoloaded as `Game`.

var screen: Node
var sfx := Sfx.new()
var mix: MusicMix
var room_note := "" ## Why the last room closed.
var room_results := []
var visiting := false ## In a shared place such as the city, rather than the lobby.


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	mix = MusicMix.new()
	Net.round_begins.connect(func(_at: float) -> void: show_screen(OnlineRun.new()))
	Net.place_changed.connect(_on_place)
	Net.left.connect(func(reason: String) -> void:
		room_note = reason
		if screen is OnlineRun or screen is RoomScreen or visiting:
			visiting = false
			show_screen(RoomScreen.new()))
	add_child(sfx)
	Library.challenged.connect(func(c: Dictionary) -> void:
		if not Net.online():
			var run := RhythmRun.new()
			run.challenge = c
			run.given_track = c.track
			run.song_key = c.key
			run.level = c.track.level
			show_screen(run))
	# Merged into the default so it also reaches menus that sit on a CanvasLayer.
	ThemeDB.get_default_theme().merge_with(Ui.make_theme())
	ThemeDB.get_default_theme().default_font_size = 20


## Replaces the current screen. The old one is freed at the end of the frame.
func show_screen(next: Node) -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	mix.reset()
	if screen:
		screen.queue_free()
	screen = next
	get_tree().root.add_child.call_deferred(next)


## Everyone in a room moves between shared places together.
func _on_place(where: String) -> void:
	visiting = where != "lobby"
	match where:
		"city":
			show_screen(Cruise.new())
		"raceway":
			show_screen(Raceway.new())
		"playground":
			show_screen(Playground.new())
		_:
			show_screen(RoomScreen.new())


## Where "quit" leads: back to the room when in one.
func leave_screen() -> void:
	if Net.hosting() and visiting:
		Net.go("lobby") # The host brings everyone back.
	elif Net.online():
		show_screen(RoomScreen.new())
	else:
		menu()


func menu() -> void:
	show_screen(MainMenu.new())


## A color for each song, steady between sessions. Colorblind modes use one safe color instead.
func song_color(key: String) -> Color:
	match int(Settings.color_mode):
		1:
			return Color("ffd23f")
		2:
			return Color("4cc9ff")
		3:
			return Color("ffffff")
	return Color.from_hsv(fposmod(key.hash() / 1000.0, 1.0), 0.55, 1.0)


func set_song_look(color: Color, energy: float) -> void:
	RenderingServer.global_shader_parameter_set("song_color", color)
	RenderingServer.global_shader_parameter_set("song_energy", energy)
