class_name CameraRig
extends Camera3D
## All driving cameras, plus a free photo camera that pauses the game.

enum View { CLOSE, MEDIUM, FAR, HOOD, BUMPER, TIRE, CINEMATIC }
const NAMES := ["Close", "Medium", "Far", "Hood", "Front bumper", "Rear tire", "Cinematic"]
const CHASE := [Vector2(4.3, 1.45), Vector2(5.8, 1.95), Vector2(8.5, 3.0)] # Distance, height.

signal view_changed(title: String)

var car: Car
var view := View.MEDIUM
var photo := false

var _heading := 0.0
var _look := Vector2.ZERO
var _mouse := Vector2.ZERO
var _mouse_idle := 10.0
var _shake := 0.0
var _shot_left := 0.0
var _photo_fov := 60.0


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	near = 0.08
	far = 3000.0
	car.crashed.connect(func(strength: float) -> void: _shake = clampf(strength / 10.0, 0.2, 1))
	snap()


func snap() -> void:
	_heading = car.global_rotation.y
	_shot_left = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("photo_mode") and (photo or not get_tree().paused):
		photo = not photo
		get_tree().paused = photo
		_photo_fov = fov
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if photo else Input.MOUSE_MODE_VISIBLE
		view_changed.emit("Photo: move, look, Q/E height, wheel or shoulder buttons zoom" if photo else NAMES[view])
	elif event.is_action_pressed("camera_next") and not get_tree().paused:
		view = (view + 1) % View.size() as View
		snap()
		view_changed.emit(NAMES[view])
	elif event is InputEventMouseMotion and (photo or event.button_mask & MOUSE_BUTTON_MASK_RIGHT):
		var turn: Vector2 = event.relative * Settings.mouse_sensitivity * 0.01
		if photo:
			rotation.y -= turn.x
			rotation.x = clampf(rotation.x - turn.y, -1.5, 1.5)
		else:
			_mouse += turn
			_mouse_idle = 0.0
	elif photo and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_photo_fov -= 3
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_photo_fov += 3


func _process(dt: float) -> void:
	if photo:
		_fly(dt)
	elif not get_tree().paused:
		_follow(dt)


func _fly(dt: float) -> void:
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down", 0.15)
	rotation.y -= stick.x * 2.0 * dt
	rotation.x = clampf(rotation.x - stick.y * 2.0 * dt, -1.5, 1.5)
	rotation.z = 0
	var move := Vector3(Input.get_axis("steer_left", "steer_right"), 0, Input.get_axis("fly_forward", "fly_back"))
	position += basis * move * 8.0 * dt
	position.y = maxf(position.y + (float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))) * 5 * dt
		+ (Input.get_action_strength("throttle") - Input.get_action_strength("brake")) * 5 * dt * float(Input.get_connected_joypads().size() > 0 and not Input.is_physical_key_pressed(KEY_W) and not Input.is_physical_key_pressed(KEY_S)), 0.15)
	_photo_fov += (float(Input.is_joy_button_pressed(0, JOY_BUTTON_LEFT_SHOULDER)) - float(Input.is_joy_button_pressed(0, JOY_BUTTON_RIGHT_SHOULDER))) * 30 * dt
	_photo_fov = clampf(_photo_fov, 12, 110)
	fov = _photo_fov


func _follow(dt: float) -> void:
	var at := car.get_global_transform_interpolated()
	var back := Input.is_action_pressed("rear_view")
	_look = _look.lerp(Input.get_vector("look_left", "look_right", "look_up", "look_down", 0.15), 1.0 - exp(-10 * dt))
	_mouse_idle += dt
	if _mouse_idle > 1.5:
		_mouse = _mouse.lerp(Vector2.ZERO, 1.0 - exp(-4 * dt))
	_mouse.y = clampf(_mouse.y, -0.3, 1.0)
	var orbit := _look.x * 2.4 + _mouse.x + (PI if back else 0.0)
	var lift := clampf(_look.y * 0.5 + _mouse.y, -0.2, 1.0)
	fov = lerpf(fov, Settings.field_of_view + clampf(car.speed / 60.0, 0, 1) * 10.0, 1.0 - exp(-4 * dt))

	match view:
		View.CLOSE, View.MEDIUM, View.FAR:
			# Look partly where the car is going, so the road stays in view during a drift.
			var aim := at.basis.get_euler().y
			if car.speed > 3.0 and absf(car.drift_angle) < 1.9:
				aim -= car.drift_angle * 0.6 * clampf((car.speed - 3.0) / 6.0, 0, 1)
			_heading = lerp_angle(_heading, aim, 1.0 - exp(-7 * dt))
			var size: Vector2 = CHASE[view]
			var behind := Basis(Vector3.UP, _heading - orbit) * Vector3(0, 0, size.x)
			position = at.origin + behind * cos(lift) + Vector3.UP * (size.y + sin(lift) * size.x)
			look_at(at.origin + Vector3.UP * 0.95)
		View.HOOD:
			_mount(at, Vector3(0, 1.12, -0.55), orbit)
		View.BUMPER:
			_mount(at, Vector3(0, 0.5, 2.3 if back else -2.2), orbit)
		View.TIRE:
			position = at * Vector3(1.55, 0.42, 2.35)
			look_at(at * Vector3(0.6, 0.42, 0.2), at.basis.y)
		View.CINEMATIC:
			_film(at, dt)
	_shake = move_toward(_shake, 0, 2.5 * dt)
	var rumble := (_shake + clampf(car.speed / 90.0, 0, 1) * 0.08) * Settings.camera_shake
	h_offset = randf_range(-1, 1) * rumble * 0.12
	v_offset = randf_range(-1, 1) * rumble * 0.12


func _mount(at: Transform3D, offset: Vector3, orbit: float) -> void:
	position = at * offset
	basis = at.basis.orthonormalized() * Basis(Vector3.UP, -orbit)


## Roadside shots that cut when the car gets too far away or the shot gets old.
func _film(at: Transform3D, dt: float) -> void:
	_shot_left -= dt
	if _shot_left <= 0.0 or position.distance_to(at.origin) > 45.0:
		_shot_left = 6.0
		var ahead := car.linear_velocity * 1.3 if car.speed > 4 else Vector3.ZERO
		var side := Basis(Vector3.UP, randf() * TAU) * Vector3(0, 0, randf_range(5, 9))
		position = at.origin + ahead + side
		position.y = at.origin.y + randf_range(0.5, 3.5)
	look_at(at.origin + Vector3.UP * 0.7)
	fov = clampf(rad_to_deg(2.0 * atan(3.6 / position.distance_to(at.origin))), 18, 70)
