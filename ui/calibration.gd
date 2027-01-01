class_name Calibration
extends Control
## Measures how late sound reaches the player, by having them tap along to a click, then to a flash.

const PERIOD := 0.6
const TAPS := 16

var _steps := ["sound", "light"]
var _step := 0
var _offsets := PackedFloat32Array()
var _start := 0.0
var _last_click := -1
var _text := Ui.label("", 28)
var _flash := 0.0
var _player := AudioStreamPlayer.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(MenuBackdrop.new())
	_text.set_anchors_and_offsets_preset(PRESET_CENTER)
	_text.grow_horizontal = GROW_DIRECTION_BOTH
	_text.grow_vertical = GROW_DIRECTION_BOTH
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_text)
	var dot := Dot.new()
	dot.owner_screen = self
	dot.set_anchors_and_offsets_preset(PRESET_CENTER)
	add_child(dot)
	_player.stream = _click_track()
	_player.bus = "Effects"
	add_child(_player)
	_begin()


func _begin() -> void:
	_offsets.clear()
	_start = Time.get_ticks_usec() / 1e6
	_last_click = -1
	if _steps[_step] == "sound":
		_player.play()
		_text.text = "Close your eyes and tap Space or A with the clicks.\n\nEsc to leave"
	else:
		_player.stop()
		_text.text = "Now tap when the circle flashes. There is no sound.\n\nEsc to leave"


## A loop of clicks, so timing comes from the audio device and not from the frame rate.
func _click_track() -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(int(PERIOD * Sfx.RATE) * 2)
	for i in 900:
		bytes.encode_s16(i * 2, int(sin(TAU * 1000.0 * i / Sfx.RATE) * exp(-i / 150.0) * 26000))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = Sfx.RATE
	wav.data = bytes
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = bytes.size() / 2
	return wav


func _now() -> float:
	if _steps[_step] == "sound":
		return _player.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	return Time.get_ticks_usec() / 1e6 - _start


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("menu"):
		Settings.save()
		Game.menu()
	elif event.is_action_pressed("handbrake") and not event.is_echo() and _step < _steps.size():
		var off := fposmod(_now() + PERIOD / 2, PERIOD) - PERIOD / 2
		_offsets.append(off)
		if _offsets.size() >= TAPS:
			_finish_step()


func _finish_step() -> void:
	var result := middle(_offsets.slice(4)) * 1000.0 # The first taps are finding the rhythm.
	if _steps[_step] == "sound":
		Settings.audio_delay_ms = result
	else:
		# Tapping late to light is the hand and controller; the rest of the sound delay is the speakers.
		Settings.input_delay_ms = clampf(result, -100, 200)
		Settings.audio_delay_ms = clampf(Settings.audio_delay_ms - result, -200, 500)
	_step += 1
	if _step < _steps.size():
		_begin()
	else:
		Settings.save()
		_text.text = "Done.\n\nSound delay %d ms, hand and controller %d ms.\nYou can fine-tune both in Settings while driving.\n\nEsc to go back" % [Settings.audio_delay_ms, Settings.input_delay_ms]


static func middle(values: PackedFloat32Array) -> float:
	var v := values.duplicate()
	v.sort()
	return v[v.size() / 2] if not v.is_empty() else 0.0


func _process(dt: float) -> void:
	_flash = maxf(_flash - dt * 4.0, 0.0)
	if _step < _steps.size() and _steps[_step] == "light":
		var n := int(_now() / PERIOD)
		if n != _last_click:
			_last_click = n
			_flash = 1.0


class Dot extends Control:
	var owner_screen: Calibration

	func _process(_dt: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if owner_screen._step < 2 and owner_screen._steps[owner_screen._step] == "light":
			draw_circle(Vector2(0, -180), 60, Color(Ui.WARM, 0.15 + 0.85 * owner_screen._flash))
