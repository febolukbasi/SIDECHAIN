class_name RoomChat
extends VBoxContainer
## Chat lines that fade, a box to type in (Enter), and quick reactions (keys 1-5 or the D-pad).

var always_open := false
var _lines := RichTextLabel.new()
var _box := LineEdit.new()
var _age := 0.0

static var history: Array[String] = []


func _ready() -> void:
	if not always_open:
		set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
		offset_left = 30
		offset_right = 430
		offset_top = -60
		offset_bottom = 160
	mouse_filter = MOUSE_FILTER_IGNORE
	_lines.mouse_filter = MOUSE_FILTER_IGNORE
	_lines.scroll_following = true
	_lines.size_flags_vertical = SIZE_EXPAND_FILL
	_lines.custom_minimum_size.y = 120
	add_child(_lines)
	_box.placeholder_text = "Say something (Enter)"
	_box.max_length = 200
	_box.visible = always_open
	_box.text_submitted.connect(func(text: String) -> void:
		if text.strip_edges():
			Net.say(text)
		_box.clear()
		if not always_open:
			_box.visible = false
			_box.release_focus())
	add_child(_box)
	Net.said.connect(_on_said)
	Net.reacted.connect(func(id: int, kind: int) -> void: _on_said(id, Net.REACTIONS[kind]))
	for line in history.slice(-8):
		_lines.add_text(line + "\n")
	_age = 0.0 if always_open else 9.0


func _on_said(id: int, text: String) -> void:
	# add_text, never append_text: other people's words must not become formatting.
	var line: String = "%s: %s" % [Net.players[id].name, text] if Net.players.has(id) else text
	if history.is_empty() or history[-1] != line or id != 0:
		history.append(line)
	if history.size() > 50:
		history.pop_front()
	_lines.add_text(line + "\n")
	_age = 0.0


func _process(dt: float) -> void:
	_age += dt
	_lines.modulate.a = 1.0 if always_open or _box.visible else 1.0 - smoothstep(5.0, 7.0, _age)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.is_echo():
		return
	if event.keycode == KEY_ENTER and not _box.visible:
		_box.visible = true
		_box.grab_focus()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE and _box.visible and not always_open:
		_box.visible = false
		get_viewport().set_input_as_handled()
	elif event.keycode >= KEY_1 and event.keycode < KEY_1 + Net.REACTIONS.size():
		Net.react(event.keycode - KEY_1)
