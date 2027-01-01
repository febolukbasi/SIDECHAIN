class_name Hud
extends Control
## Speed, gear, revs and a small drift-angle arc. Messages fade by themselves.

var car: Car
var speed_label := Label.new()
var _message := Label.new()
var _angle := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	for l: Label in [speed_label, _message]:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(l)
	speed_label.add_theme_font_size_override("font_size", 40)
	speed_label.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	speed_label.offset_left = -200
	speed_label.offset_right = 200
	speed_label.offset_top = -96
	_message.add_theme_font_size_override("font_size", 24)
	_message.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	_message.offset_top = 36


func say(text: String, seconds := 2.0) -> void:
	_message.text = text
	_message.modulate.a = 1.0
	var t := create_tween()
	t.tween_interval(seconds)
	t.tween_property(_message, "modulate:a", 0.0, 0.6)


func _process(dt: float) -> void:
	var gear := "R" if car.gear < 0 else "N" if car.gear == 0 else str(car.gear)
	speed_label.text = "%d km/h   %s" % [car.speed * 3.6, gear]
	_angle = lerpf(_angle, car.drift_angle if car.speed > 4 else 0.0, 1.0 - exp(-12 * dt))
	queue_redraw()


func _draw() -> void:
	var c := Vector2(size.x / 2, size.y - 60)
	var revs := clampf(car.rpm() / car.spec.redline, 0, 1)
	draw_rect(Rect2(c.x - 150, size.y - 32, 300, 4), Color(1, 1, 1, 0.2))
	draw_rect(Rect2(c.x - 150, size.y - 32, 300 * revs, 4), Color("ffb36b") if revs < 0.93 else Color("ff5a3c"))
	if absf(_angle) > 0.08:
		draw_arc(c, 130, -PI / 2, -PI / 2 + clampf(_angle, -1.2, 1.2), 32, Color("ffd9a8"), 5, true)
