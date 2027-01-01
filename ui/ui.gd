class_name Ui
## Shared look and small builders for menus.

const WARM := Color("ffb36b")
const INK := Color("14161b")


static func panel_box(color := Color(0.07, 0.08, 0.1, 0.86), margin := 20) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(6)
	b.set_content_margin_all(margin)
	return b


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 20
	t.set_stylebox("panel", "PanelContainer", panel_box())
	for look: Array in [["normal", Color(1, 1, 1, 0.07)], ["hover", Color(1, 1, 1, 0.16)], ["pressed", Color(WARM, 0.45)], ["disabled", Color(1, 1, 1, 0.03)]]:
		var b := panel_box(look[1], 10)
		b.content_margin_left = 18
		b.content_margin_right = 18
		for kind: String in ["Button", "OptionButton"]:
			t.set_stylebox(look[0], kind, b)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_border_width_all(2)
	focus.border_color = WARM
	focus.set_corner_radius_all(6)
	for kind: String in ["Button", "OptionButton", "LineEdit", "CheckButton", "CheckBox", "ItemList"]:
		t.set_stylebox("focus", kind, focus)
	t.set_stylebox("normal", "LineEdit", panel_box(Color(1, 1, 1, 0.07), 10))
	t.set_stylebox("panel", "ItemList", panel_box(Color(1, 1, 1, 0.03), 8))
	t.set_stylebox("panel", "TabContainer", panel_box(Color(1, 1, 1, 0.03), 12))
	t.set_constant("separation", "VBoxContainer", 10)
	t.set_constant("separation", "HBoxContainer", 10)
	t.set_constant("v_separation", "ItemList", 8)
	return t


static func label(text: String, size := 20, color := Color("f3eee6")) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func() -> void:
		Game.sfx.play("select")
		action.call())
	b.focus_entered.connect(func() -> void: Game.sfx.play("tick"))
	return b


static func row(items: Array) -> HBoxContainer:
	var h := HBoxContainer.new()
	for i: Control in items:
		h.add_child(i)
	return h


static func column(items: Array) -> VBoxContainer:
	var v := VBoxContainer.new()
	for i: Control in items:
		v.add_child(i)
	return v


static func options(names: Array, chosen: int, action: Callable) -> OptionButton:
	var o := OptionButton.new()
	for n: String in names:
		o.add_item(n)
	o.select(chosen)
	o.item_selected.connect(action)
	return o
