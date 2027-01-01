class_name StoryScreen
extends Control
## The chapters, what's next, and what people said about the last one.

var _detail := VBoxContainer.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(MenuBackdrop.new())
	var cleared := Story.done()
	var list := VBoxContainer.new()
	var focus: Button
	for i in Story.CHAPTERS.size():
		var b := Ui.button("%d.  %s" % [i + 1, Story.CHAPTERS[i].title if i <= cleared else "..."], _show.bind(i))
		b.disabled = i > cleared
		b.custom_minimum_size.x = 420
		if i < cleared:
			b.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
		if i <= cleared:
			focus = b
		list.add_child(b)
	list.add_child(Ui.button("Menu", Game.menu))
	_detail.custom_minimum_size.x = 640
	var page := Ui.column([Ui.label("All of Halcyon", 44),
		Ui.label("Stillwater's silent, self-driving streets have almost erased music. Districts awake: %d of %d" % [Story.ORDER.filter(func(d: String) -> bool: return Story.awake(d)).size(), Story.ORDER.size()], 18, Color(1, 1, 1, 0.6)),
		Ui.row([list, _detail])])
	page.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 50)
	add_child(page)
	var news := Story.news
	Story.news = {}
	_show(mini(cleared, Story.CHAPTERS.size() - 1), news)
	focus.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Game.menu()


func _show(i: int, news := {}) -> void:
	for c in _detail.get_children():
		_detail.remove_child(c)
		c.queue_free()
	if news and news.won:
		for l: Array in Story.CHAPTERS[news.chapter].after:
			_add(l[0], 16, Ui.WARM)
			_add(l[1], 20)
		_add("", 10)
	var c: Dictionary = Story.CHAPTERS[i]
	_add(c.title, 34)
	_add(CityMap.DISTRICTS[c.district].name, 18, Color(1, 1, 1, 0.6))
	_add(c.about, 22)
	_add(Story.goal_text(c), 20, Ui.WARM)
	_detail.add_child(Ui.button("Drive", Story.start.bind(i)))


func _add(text: String, size: int, color := Color("f3eee6")) -> void:
	var l := Ui.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(l)
