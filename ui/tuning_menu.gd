class_name TuningMenu
extends PanelContainer
## Sliders for every car value and setting, generated from their @export ranges.
## Opening it pauses the game; closing it applies and saves.

signal closed

var car: Car
var title := ""
## Buttons above the tabs: text -> what it does.
var actions := {}
## More controls for this place, shown under the buttons.
var extra: Control
## Online the world keeps going while this is open.
var pauses := true
var _tabs := TabContainer.new()
var _resume: Button


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	visible = false
	set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE)
	offset_left = -720
	_tabs.tab_focus_mode = Control.FOCUS_ALL
	var page := VBoxContainer.new()
	add_child(page)
	if title:
		page.add_child(Ui.label(title, 30))
	var top := HFlowContainer.new()
	page.add_child(top)
	_resume = Ui.button("Resume", close)
	top.add_child(_resume)
	for text: String in actions:
		top.add_child(Ui.button(text, actions[text]))
	if extra:
		page.add_child(extra)
	_tabs.size_flags_vertical = SIZE_EXPAND_FILL
	page.add_child(_tabs)
	_build()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("menu") and (visible or not get_tree().paused):
		get_viewport().set_input_as_handled()
		if visible:
			close()
		else:
			visible = true
			get_tree().paused = pauses
			_resume.grab_focus()


func close() -> void:
	_stop_listening()
	visible = false
	get_tree().paused = false
	_apply()
	Settings.save()
	closed.emit()


func _input(event: InputEvent) -> void:
	if _listening:
		_listen(event)
		return
	# Tab moves focus between sliders by default; here it must close the menu.
	if visible and event is InputEventKey and event.pressed and event.keycode == KEY_TAB:
		_unhandled_input(event)


func _apply() -> void:
	car.apply_spec()
	Settings.apply_volumes()
	Settings.apply_picture()


func _build() -> void:
	var page := _tabs.current_tab
	for child in _tabs.get_children():
		_tabs.remove_child(child)
		child.queue_free()
	_page("Car", car.spec, {
		"Drift style": func() -> void: _load_car(CarSpec.new()),
		"Street style": func() -> void: _load_car(CarSpec.street()),
	})
	_page("Settings", Settings, {"Defaults": _default_settings})
	_page_controls()
	_tabs.current_tab = maxi(page, 0)


func _load_car(from: CarSpec) -> void:
	Tunables.from_dict(car.spec, Tunables.to_dict(from))
	_apply()
	_build.call_deferred()


func _default_settings() -> void:
	for t in Tunables.list(Settings):
		Settings.set(t.name, Settings.get_script().get_property_default_value(t.name))
	_apply()
	_build.call_deferred()


func _list(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(rows)
	_tabs.add_child(scroll)
	return rows


func _page(title: String, target: Object, buttons: Dictionary) -> void:
	var rows := _list(title)
	var bar := HBoxContainer.new()
	rows.add_child(bar)
	for text: String in buttons:
		var b := Button.new()
		b.text = text
		b.pressed.connect(buttons[text])
		bar.add_child(b)
	var group := ""
	for t in Tunables.list(target):
		if t.group != group:
			group = t.group
			var head := Label.new()
			head.text = group
			head.modulate = Color("ffb36b")
			rows.add_child(head)
		var row := HBoxContainer.new()
		rows.add_child(row)
		var label := Label.new()
		label.text = t.name.capitalize()
		label.custom_minimum_size.x = 240
		row.add_child(label)
		if t.is_bool:
			var box := CheckButton.new()
			box.button_pressed = target.get(t.name)
			box.toggled.connect(func(on: bool) -> void: target.set(t.name, on))
			row.add_child(box)
			continue
		var slider := HSlider.new()
		slider.min_value = t.min
		slider.max_value = t.max
		slider.step = t.step
		slider.value = target.get(t.name)
		slider.size_flags_horizontal = SIZE_EXPAND_FILL
		slider.size_flags_vertical = SIZE_FILL
		slider.scrollable = false
		row.add_child(slider)
		var number := Label.new()
		number.custom_minimum_size.x = 80
		number.text = str(slider.value)
		row.add_child(number)
		slider.value_changed.connect(func(v: float) -> void:
			target.set(t.name, v)
			number.text = str(v)
			if target == Settings:
				Settings.apply_volumes())


const ACTIONS := {throttle = "Throttle", brake = "Brake, reverse", steer_left = "Steer left", steer_right = "Steer right", handbrake = "Handbrake", clutch = "Clutch kick",
	shift_up = "Gear up", shift_down = "Gear down", camera_next = "Next camera", rear_view = "Rear view", photo_mode = "Photo camera", reset_car = "Reset car",
	repair = "Quick repair", horn = "Horn", radio_next = "Radio next", radio_back = "Radio back", rewind = "Drift rewind", talk = "Push to talk", menu = "This menu"}

var _listening := ""
var _listen_button: Button


## Click a control, then press the new key or button.
func _page_controls() -> void:
	var rows := _list("Controls")
	rows.add_child(Ui.label("Pick a control, then press a key or controller button. Esc cancels.", 16, Color(1, 1, 1, 0.6)))
	for action: String in ACTIONS:
		var l := Ui.label(ACTIONS[action], 18)
		l.custom_minimum_size.x = 190
		var b := Ui.button("%s     %s" % [Settings.binding_text(action, false), Settings.binding_text(action, true)], func() -> void: pass)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			_stop_listening()
			_listening = action
			_listen_button = b
			b.text = "Press something...")
		rows.add_child(Ui.row([l, b]))
	rows.add_child(Ui.button("Default controls", func() -> void:
		Settings.reset_controls()
		_build.call_deferred()))
	rows.add_child(Ui.label("Right stick or right mouse drag looks around.\nThe WASD side or the arrow side works alone, for one hand.\nAuto Throttle and Handbrake Is Toggle are in Settings.", 16, Color(1, 1, 1, 0.6)))


func _stop_listening() -> void:
	if _listening and is_instance_valid(_listen_button):
		_listen_button.text = "%s     %s" % [Settings.binding_text(_listening, false), Settings.binding_text(_listening, true)]
	_listening = ""


func _listen(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or not (event is InputEventKey or event is InputEventJoypadButton):
		return
	get_viewport().set_input_as_handled()
	if not (event is InputEventKey and event.physical_keycode == KEY_ESCAPE):
		Settings.remap(_listening, event)
	_stop_listening()
