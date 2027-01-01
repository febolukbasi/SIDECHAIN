class_name GarageScreen
extends Node3D
## Pick, build and paint cars. Every change shows on the car and on the dyno at once.

const NAMES := {engine_tune = "Engine tune", ride = "Ride height", tint = "Window tint", glow = "Underglow", stance = "Wheel offset"}

var car := Car.new()
var body := CarBody.new()
var _camera := Camera3D.new()
var _turn := 2.5
var _tabs := TabContainer.new()
var _dyno := Dyno.new()
var _note := Ui.label("", 18, Ui.WARM)
var _title := LineEdit.new()
var _name_of_level := Ui.label("", 18, Color(1, 1, 1, 0.65))
var _before: CarSpec


func _ready() -> void:
	add_child(Atmosphere.new("dusk"))
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = CylinderMesh.new()
	floor_mesh.mesh.top_radius = 5.0
	floor_mesh.mesh.bottom_radius = 5.0
	floor_mesh.mesh.height = 0.1
	floor_mesh.position.y = -0.05
	floor_mesh.material_override = CarBody.material(Color("2a2d33"), 0.0, 0.7)
	add_child(floor_mesh)
	for side: float in [-1.0, 1.0]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(side * 3.5, 3.2, -2.5)
		lamp.light_color = Color("ffd9b0")
		lamp.light_energy = 2.0
		lamp.omni_range = 9.0
		lamp.light_specular = 0.2
		add_child(lamp)
	_before = Garage.build.make_spec(Garage.street)
	car.puppet = true
	car.build = Garage.build
	car.spec = Garage.build.make_spec(Garage.street)
	add_child(car)
	body.headlights = false
	car.add_child(body)
	_pose()
	add_child(_camera)
	_camera.fov = 42.0

	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_right = 640
	layer.add_child(panel)
	_title.max_length = 24
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.text_changed.connect(func(t: String) -> void: Garage.build.title = t)
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.tab_focus_mode = Control.FOCUS_ALL
	_dyno.custom_minimum_size.y = 190
	var back := Ui.button("Done", _leave)
	panel.add_child(Ui.column([Ui.row([back, _title, Ui.button("Test drive", func() -> void:
		Garage.apply()
		Game.show_screen(load("res://world/test_area.tscn").instantiate()))]), _name_of_level, _tabs, _dyno, _note]))
	_build_tabs()
	back.grab_focus()


func _leave() -> void:
	Garage.apply()
	Game.leave_screen()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_leave()
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_turn -= event.relative.x * 0.01


func _process(dt: float) -> void:
	_turn += Input.get_axis("look_left", "look_right") * 2.0 * dt + 0.08 * dt
	var at := Basis(Vector3.UP, _turn) * Vector3(0, 1.5, 7.6)
	_camera.position = at
	_camera.look_at(Vector3(0, 0.55, 0))
	_camera.h_offset = -1.5


func _pose() -> void:
	var s := PackedFloat32Array()
	s.resize(Recording.STRIDE)
	s[1] = car.spec.ride_height
	s[6] = 1.0
	car.show_state(s)


## After any change: new looks, new numbers.
func _changed(rebuild_tabs := false) -> void:
	car.build = Garage.build
	car.spec = Garage.build.make_spec(Garage.street)
	car.apply_spec()
	body.rebuild()
	_pose()
	_dyno.show_change(_before, car.spec)
	if rebuild_tabs:
		_build_tabs.call_deferred()


func _build_tabs() -> void:
	var tab := maxi(_tabs.current_tab, 0)
	for c in _tabs.get_children():
		_tabs.remove_child(c)
		c.queue_free()
	_title.text = Garage.build.title
	_name_of_level.text = "Everything unlocked" if Settings.everything_unlocked else "Level %d.  Play songs, cruise and race to unlock more." % Garage.level()
	_cars(_page("Cars"))
	_body(_page("Body"))
	_style(_page("Style"))
	_performance(_page("Performance"))
	_design(_page("Design"))
	_tabs.current_tab = mini(tab, _tabs.get_tab_count() - 1)
	_dyno.show_change(_before, car.spec)


func _page(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	_tabs.add_child(scroll)
	return rows


func _cars(page: VBoxContainer) -> void:
	page.add_child(Ui.row([Ui.label("Handling"), Ui.options(["Drift", "Street"], int(Garage.street), func(i: int) -> void:
		Garage.street = i == 1
		_changed())]))
	for i in Garage.builds.size():
		var b := Garage.builds[i]
		var chassis := b.cabin
		var open := Garage.unlocked("chassis", chassis) or b.nose != chassis
		var text := "%s%s" % ["●  " if i == Garage.current else "", b.title]
		if b.nose == chassis and b.tail == chassis:
			text += "     " + CarBuild.CHASSIS[chassis].about
		var pick := Ui.button(text if open else "%s     level %d" % [b.title, Garage.needs("chassis", chassis)], func() -> void:
			Garage.current = i
			_before = Garage.build.make_spec(Garage.street)
			_changed(true))
		pick.disabled = not open
		page.add_child(pick)
	page.add_child(Ui.row([Ui.button("Copy this car", func() -> void:
			_add(CarBuild.from_dict(Garage.build.to_dict()))),
		Ui.button("Shuffle Garage", func() -> void: _add(CarBuild.shuffled())),
		Ui.button("Delete", func() -> void:
			if Garage.builds.size() > 1:
				Garage.builds.remove_at(Garage.current)
				Garage.current = mini(Garage.current, Garage.builds.size() - 1)
				_changed(true))]))
	page.add_child(Ui.row([Ui.button("Back to stock", func() -> void:
			Garage.builds[Garage.current] = CarBuild.stock(Garage.build.cabin)
			_changed(true)),
		Ui.button("Copy share code", func() -> void:
			DisplayServer.clipboard_set(Garage.to_code(Garage.build))
			_note.text = "Copied. Send it to a friend."),
		Ui.button("Paste share code", func() -> void:
			var b := Garage.from_code(DisplayServer.clipboard_get())
			if b:
				_add(b)
			else:
				_note.text = "There's no car code on the clipboard.")]))


func _add(b: CarBuild) -> void:
	if Garage.builds.size() >= 50:
		_note.text = "Your garage is full (50 cars)."
		return
	Garage.builds.append(b)
	Garage.current = Garage.builds.size() - 1
	_changed(true)


## A row that steps through choices, showing what's still locked.
func _choice(page: VBoxContainer, title: String, group: String, names: Array, now: int, pick: Callable) -> void:
	var o := OptionButton.new()
	for i in names.size():
		var key: Variant = names[i][1] if names[i] is Array else i
		var open := Garage.unlocked(group, key) or i == now
		o.add_item((names[i][0] if names[i] is Array else names[i]) + ("" if open else "   (level %d)" % Garage.needs(group, key)))
		o.set_item_disabled(i, not open)
	o.select(now)
	o.item_selected.connect(pick)
	_line(page, title, o)


func _line(page: VBoxContainer, title: String, control: Control) -> void:
	var l := Ui.label(title)
	l.custom_minimum_size.x = 190
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(Ui.row([l, control]))


func _part(page: VBoxContainer, part: String) -> void:
	_choice(page, NAMES.get(part, part.capitalize()), part, CarBuild.PARTS[part], Garage.build.parts[part], func(i: int) -> void:
		Garage.build.parts[part] = i
		_changed())


func _slide(page: VBoxContainer, which: String) -> void:
	var s := HSlider.new()
	s.min_value = CarBuild.SLIDERS[which][0]
	s.max_value = CarBuild.SLIDERS[which][1]
	s.step = (s.max_value - s.min_value) / 40.0
	s.value = Garage.build.sliders[which]
	s.scrollable = false
	s.size_flags_vertical = Control.SIZE_FILL
	s.value_changed.connect(func(v: float) -> void:
		Garage.build.sliders[which] = v
		_changed())
	_line(page, NAMES.get(which, which.capitalize()), s)


func _body(page: VBoxContainer) -> void:
	for p: String in ["bumper", "hood", "spoiler", "roof", "lights", "exhaust", "wheels"]:
		_part(page, p)
	for s: String in ["ride", "camber", "stance"]:
		_slide(page, s)


func _style(page: VBoxContainer) -> void:
	for p: String in ["finish", "wrap"]:
		_part(page, p)
	for c: Array in [["paint", "Paint"], ["accent", "Wrap color"], ["wheel", "Wheels"], ["smoke", "Tire smoke"], ["glow", "Underglow (black is off)"]]:
		var b := ColorPickerButton.new()
		b.color = Garage.build.color(c[0])
		b.edit_alpha = false
		b.custom_minimum_size.y = 38
		b.color_changed.connect(func(color: Color) -> void:
			Garage.build.colors[c[0]] = color.to_html(false)
			_changed())
		_line(page, c[1], b)
	_slide(page, "tint")
	for w: Array in [["plate", "Number plate", 8], ["sticker", "Door sticker", 14]]:
		var e := LineEdit.new()
		e.text = Garage.build.get(w[0])
		e.max_length = w[2]
		e.text_changed.connect(func(t: String) -> void:
			Garage.build.set(w[0], t)
			_changed())
		_line(page, w[1], e)


func _performance(page: VBoxContainer) -> void:
	var ids := CarBuild.ENGINES.keys()
	_choice(page, "Engine", "engine", ids.map(func(e: String) -> Array: return [CarBuild.ENGINES[e].name, e]), ids.find(Garage.build.engine), func(i: int) -> void:
		Garage.build.engine = ids[i]
		_changed())
	_part(page, "drive")
	for u: String in CarBuild.UPGRADES:
		_choice(page, NAMES.get(u, u.capitalize()), u, ["Stock", "Stage 1", "Stage 2", "Stage 3"], Garage.build.step(u), func(i: int) -> void:
			Garage.build.upgrades[u] = i
			_changed())


func _design(page: VBoxContainer) -> void:
	page.add_child(Ui.label("Mix three cars into one, then stretch it.", 18, Color(1, 1, 1, 0.65)))
	var ids := CarBuild.CHASSIS.keys()
	for section: String in ["nose", "cabin", "tail"]:
		_choice(page, section.capitalize() + " from", "chassis", ids.map(func(c: String) -> Array: return [CarBuild.CHASSIS[c].name, c]), ids.find(Garage.build.get(section)), func(i: int) -> void:
			Garage.build.set(section, ids[i])
			_changed())
	for s: String in ["length", "width", "height"]:
		_slide(page, s)


## Power and torque curves: the car as you found it (faint) and as it is now.
class Dyno extends Control:
	var before: CarSpec
	var after: CarSpec

	func show_change(from: CarSpec, to: CarSpec) -> void:
		before = from
		after = to
		queue_redraw()

	func _draw() -> void:
		if after == null:
			return
		var font := get_theme_default_font()
		var x := 0.0
		for v: Array in [["Power", CarBuild.peak_power(before), CarBuild.peak_power(after), "hp", 1], ["Weight", before.mass, after.mass, "kg", -1],
				["0-100", CarBuild.sprint(before), CarBuild.sprint(after), "s", -1], ["Front / rear", before.front_weight * 100, after.front_weight * 100, "% front", 0]]:
			var text := ("%.1f %s" if v[3] == "s" else "%.0f %s") % [v[2], v[3]]
			var change: float = v[2] - v[1]
			draw_string(font, Vector2(x, 16), v[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.6))
			draw_string(font, Vector2(x, 40), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 21)
			if absf(change) > 0.049:
				draw_string(font, Vector2(x, 58), "%+.1f" % change, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.7) if v[4] == 0 else Color("9be28a") if change * v[4] > 0 else Color("ff9d7a"))
			x += size.x / 4
		var top := maxf(CarBuild.peak_power(before), CarBuild.peak_power(after)) * 1.1
		var most := maxf(before.redline, after.redline)
		for curve: Array in [[before, 0.3], [after, 1.0]]:
			var s: CarSpec = curve[0]
			var power := PackedVector2Array()
			var turn := PackedVector2Array()
			for i in 50:
				var rpm := s.redline * (i + 1) / 50.0
				var t := s.engine_torque(rpm, 1.0, 1.0)
				power.append(Vector2(rpm / most * size.x, size.y - t * rpm / Car.RPM / 745.7 / top * (size.y - 70)))
				turn.append(Vector2(rpm / most * size.x, size.y - t / 900.0 * (size.y - 70)))
			draw_polyline(turn, Color(0.6, 0.8, 1, curve[1] * 0.6), 2, true)
			draw_polyline(power, Color(Ui.WARM, curve[1]), 2.5, true)
		draw_string(font, Vector2(0, size.y - 4), "power", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Ui.WARM)
		draw_string(font, Vector2(56, size.y - 4), "torque", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.6, 0.8, 1))
