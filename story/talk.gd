class_name Talk
extends PanelContainer
## Radio messages at the bottom of the screen, one after another, never in the way of the road.

var _queue: Array = []
var _left := 0.0
var _who := Ui.label("", 16, Ui.WARM)
var _what := Ui.label("", 20)


func _init() -> void:
	visible = false
	mouse_filter = MOUSE_FILTER_IGNORE
	add_child(Ui.column([_who, _what]))


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT, PRESET_MODE_MINSIZE, 28)
	grow_horizontal = GROW_DIRECTION_BEGIN
	grow_vertical = GROW_DIRECTION_BEGIN
	_what.custom_minimum_size.x = 420
	_what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


## Lines are [who, text]. They wait their turn behind anything already being said.
func say(lines: Array) -> void:
	_queue.append_array(lines)


func busy() -> bool:
	return _left > 0.0 or not _queue.is_empty()


func _process(dt: float) -> void:
	_left -= dt
	if _left > 0.0:
		return
	visible = not _queue.is_empty()
	if visible:
		var line: Array = _queue.pop_front()
		_who.text = line[0]
		_what.text = line[1]
		_left = 1.6 + line[1].length() * 0.055
		reset_size()
		Game.sfx.play("tick", 0.7)
