extends Node
## Player settings, input bindings and audio buses. Autoloaded as `Settings`.

var path := "user://settings.json"

@export_group("Driving help")
@export_range(0, 1, 0.05) var steering_help := 0.8
@export_range(0, 1, 0.05) var stability := 0.5
@export_range(0, 1, 0.05) var traction_control := 0.0
@export var automatic_gears := true
@export var drift_assistance := true ## Steering help in Relaxed and Easy.
@export_group("Controls")
@export_range(1, 10, 0.1) var keyboard_steer_speed := 4.5
@export_range(1, 15, 0.1) var keyboard_return_speed := 7.0
@export_range(0, 0.4, 0.01) var stick_deadzone := 0.08
@export_range(1, 3, 0.05) var stick_curve := 1.5
@export_range(0, 1, 0.05) var vibration := 0.7
@export var auto_throttle := false
@export var handbrake_is_toggle := false
@export_group("Camera")
@export_range(50, 110, 1) var field_of_view := 72.0
@export_range(0, 1, 0.05) var camera_shake := 0.3
@export_range(0.05, 1, 0.05) var mouse_sensitivity := 0.3
@export_group("Timing")
@export_range(-200, 500, 1) var audio_delay_ms := 0.0 ## Extra delay of speakers or Bluetooth.
@export_range(-100, 200, 1) var input_delay_ms := 0.0
@export_group("Picture")
@export_range(0, 2, 1) var detail := 1.0 ## 0 fast, 1 normal, 2 reflections.
@export_range(0, 1.5, 0.05) var glow := 1.0
@export_range(0, 1, 0.05) var flashes := 0.8
@export_range(0, 3, 1) var color_mode := 0.0 ## 0 song colors, then three colorblind-safe lane colors.
@export var fullscreen := false
@export var vsync := true
@export_range(0.5, 1, 0.05) var render_scale := 1.0 ## Lower is faster and softer.
@export_range(0, 240, 10) var frame_limit := 0.0 ## 0 for no limit.
@export_group("Garage")
@export var everything_unlocked := false
@export var damage_looks := true
@export_group("Online")
@export var room_stream := true ## Lets a room hear your song when they don't have it.
@export_range(1, 100, 1) var upload_mbps := 8.0
@export_range(0, 2, 1) var collisions := 1.0 ## With other players outside rhythm modes: 0 off, 1 soft, 2 on.
@export_range(0, 1, 0.05) var fade_near_cars := 0.6
@export_group("Volume")
@export_range(0, 1, 0.05) var music_volume := 0.8
@export_range(0, 1, 0.05) var engine_volume := 0.7
@export_range(0, 1, 0.05) var tire_volume := 0.6
@export_range(0, 1, 0.05) var wind_volume := 0.5
@export_range(0, 1, 0.05) var effects_volume := 0.7

## The car's tuning lives here so it survives restarts.
var spec := CarSpec.new()
var player_name := "Driver"

# Each action: keys, pad buttons, then pad axes as [axis, direction].
# The left hand (WASD) or right hand (arrows , . /) can drive alone.
const BINDINGS := {
	throttle = [[KEY_W, KEY_UP], [], [[JOY_AXIS_TRIGGER_RIGHT, 1]]],
	brake = [[KEY_S, KEY_DOWN], [], [[JOY_AXIS_TRIGGER_LEFT, 1]]],
	steer_left = [[KEY_A, KEY_LEFT], [], [[JOY_AXIS_LEFT_X, -1]]],
	steer_right = [[KEY_D, KEY_RIGHT], [], [[JOY_AXIS_LEFT_X, 1]]],
	handbrake = [[KEY_SPACE, KEY_SLASH], [JOY_BUTTON_A], []],
	clutch = [[KEY_SHIFT, KEY_PERIOD], [JOY_BUTTON_X], []],
	shift_up = [[KEY_E], [JOY_BUTTON_RIGHT_SHOULDER], []],
	shift_down = [[KEY_Q], [JOY_BUTTON_LEFT_SHOULDER], []],
	rewind = [[KEY_Z, KEY_BACKSPACE], [JOY_BUTTON_DPAD_LEFT], []],
	talk = [[KEY_T], [JOY_BUTTON_LEFT_STICK], []],
	repair = [[KEY_V], [JOY_BUTTON_DPAD_DOWN], []],
	horn = [[KEY_H], [JOY_BUTTON_LEFT_STICK], []],
	radio_next = [[KEY_N], [JOY_BUTTON_DPAD_RIGHT], []],
	radio_back = [[KEY_M], [JOY_BUTTON_DPAD_LEFT], []],
	camera_next = [[KEY_C], [JOY_BUTTON_Y], []],
	photo_mode = [[KEY_P], [JOY_BUTTON_DPAD_UP], []],
	rear_view = [[KEY_B, KEY_COMMA], [JOY_BUTTON_RIGHT_STICK], []],
	look_left = [[], [], [[JOY_AXIS_RIGHT_X, -1]]],
	look_right = [[], [], [[JOY_AXIS_RIGHT_X, 1]]],
	look_up = [[], [], [[JOY_AXIS_RIGHT_Y, -1]]],
	look_down = [[], [], [[JOY_AXIS_RIGHT_Y, 1]]],
	fly_forward = [[KEY_W], [], [[JOY_AXIS_LEFT_Y, -1]]],
	fly_back = [[KEY_S], [], [[JOY_AXIS_LEFT_Y, 1]]],
	fly_up = [[KEY_E], [], [[JOY_AXIS_TRIGGER_RIGHT, 1]]],
	fly_down = [[KEY_Q], [], [[JOY_AXIS_TRIGGER_LEFT, 1]]],
	zoom_in = [[], [JOY_BUTTON_RIGHT_SHOULDER], []],
	zoom_out = [[], [JOY_BUTTON_LEFT_SHOULDER], []],
	reset_car = [[KEY_R], [JOY_BUTTON_BACK], []],
	menu = [[KEY_TAB, KEY_ESCAPE], [JOY_BUTTON_START], []],
}


func _init() -> void:
	for action: String in BINDINGS:
		InputMap.add_action(action, 0.05)
		_bind(action)
	for bus: String in ["Music", "Engine", "Tires", "Wind", "Effects"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)


## The player's own controls: action -> [key or 0, pad button or -1]. Each replaces that half of the default.
var remapped := {}


func _bind(action: String) -> void:
	InputMap.action_erase_events(action)
	var mine: Array = remapped.get(action, [0, -1])
	for key: Key in BINDINGS[action][0] if mine[0] == 0 else [mine[0]]:
		var e := InputEventKey.new()
		e.physical_keycode = key
		InputMap.action_add_event(action, e)
	for button: JoyButton in BINDINGS[action][1] if mine[1] < 0 else [mine[1]]:
		var e := InputEventJoypadButton.new()
		e.device = -1
		e.button_index = button
		InputMap.action_add_event(action, e)
	# A remapped trigger or stick direction is replaced by its button.
	for axis: Array in BINDINGS[action][2] if mine[1] < 0 else []:
		var e := InputEventJoypadMotion.new()
		e.device = -1
		e.axis = axis[0]
		e.axis_value = axis[1]
		InputMap.action_add_event(action, e)


func remap(action: String, event: InputEvent) -> bool:
	var mine: Array = remapped.get(action, [0, -1]).duplicate()
	if event is InputEventKey:
		mine[0] = int(event.physical_keycode)
	elif event is InputEventJoypadButton:
		mine[1] = int(event.button_index)
	else:
		return false
	remapped[action] = mine
	_bind(action)
	save()
	return true


func reset_controls() -> void:
	var old := remapped.keys()
	remapped = {}
	for action: String in old:
		_bind(action)
	save()


## What's bound, as text: "W / Up" or "A".
func binding_text(action: String, pad: bool) -> String:
	var names := []
	for e in InputMap.action_get_events(action):
		if e is InputEventKey and not pad:
			names.append(OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(e.physical_keycode) if DisplayServer.get_name() != "headless" else e.physical_keycode))
		elif e is InputEventJoypadButton and pad:
			names.append({0: "A", 1: "B", 2: "X", 3: "Y", 4: "Back", 6: "Start", 7: "L stick click", 8: "R stick click", 9: "LB", 10: "RB", 11: "D-pad up", 12: "D-pad down", 13: "D-pad left", 14: "D-pad right"}.get(e.button_index, "Button %d" % e.button_index))
		elif e is InputEventJoypadMotion and pad:
			names.append({JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT"}.get(e.axis, "%s stick %s" % ["Left" if e.axis < 2 else "Right", ("right" if e.axis_value > 0 else "left") if e.axis % 2 == 0 else ("down" if e.axis_value > 0 else "up")]))
	return " / ".join(names) if names else "-"


func apply_picture() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if full != fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	get_viewport().scaling_3d_scale = render_scale
	Engine.max_fps = int(frame_limit)


func _ready() -> void:
	if FileAccess.file_exists(path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary:
			Tunables.from_dict(self, data.get("settings"))
			Tunables.from_dict(spec, data.get("car"))
			player_name = str(data.get("name", player_name)).left(20)
			if data.get("controls") is Dictionary:
				for action: Variant in data.controls:
					var v: Variant = data.controls[action]
					if BINDINGS.has(action) and v is Array and v.size() == 2 and v[0] is float and v[1] is float:
						remapped[action] = [int(v[0]), clampi(int(v[1]), -1, 30)]
						_bind(action)
	apply_volumes()
	apply_picture()


func save() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("Could not save settings: %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify({settings = Tunables.to_dict(self), car = Tunables.to_dict(spec), name = player_name, controls = remapped}, "\t"))


func apply_volumes() -> void:
	for bus: Array in [["Music", music_volume], ["Engine", engine_volume], ["Tires", tire_volume], ["Wind", wind_volume], ["Effects", effects_volume]]:
		AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(bus[0]), bus[1])
