class_name Car
extends RigidBody3D
## Custom vehicle: ray suspension and combined-slip tires on a rigid body.
## The body's origin sits on the ground under the center of mass; forward is -Z.
## Slides come only from tire forces. `stability` is the one optional outside torque.

## `push` is which way the car was knocked, in its own space.
signal crashed(strength: float, push: Vector3)

class Wheel:
	var local: Vector3 ## Hub position at rest.
	var front: bool
	var corner_mass: float
	var steer := 0.0 ## Radians, positive is right.
	var spin := 0.0 ## Radians per second.
	var compression := 0.0
	var load := 0.0
	var grounded := false
	var point: Vector3
	var normal := Vector3.UP
	var forward: Vector3
	var right: Vector3
	var v_forward := 0.0
	var v_right := 0.0
	var grip := 0.0
	var force := Vector2.ZERO ## Forward, right.
	var slip := 0.0 ## 1 is peak grip; above that the tire slides.

const SUBSTEPS := 10
const MIN_SLIP_SPEED := 4.0 ## Keeps slip finite near standstill.
const RAY_UP := 0.4
const RPM := 60.0 / TAU

var spec: CarSpec
var player_controlled := true
var can_reverse := true
var throttle := 0.0
var brake := 0.0
var steer := 0.0
var handbrake := 0.0
var clutch := 0.0
## Extra push along the direction of travel, in m/s². Rhythm mode uses it to hold the beat.
var pace := 0.0
## Sideways pull the road asks for, in m/s², right positive. While sliding, the car's own pull is
## nudged toward it by at most `guide_limit`. Zero limit turns it off.
var guide := 0.0
var guide_limit := 0.0
## Steering suggestion mixed into the player's own, for drift assistance.
var assist_steer := 0.0
var assist := 0.0

## Puppets are shown from recorded or received states instead of being simulated.
var puppet := false
var wheels: Array[Wheel] = []
var gear := 1
var engine_speed := CarSpec.IDLE_RPM / RPM
var speed := 0.0
var drift_angle := 0.0 ## Radians. Positive when the car travels to the right of its nose.
var steer_angle := 0.0
var surface_grip := 1.0 ## 1 dry, less when wet.
var boost := 0.0 ## Turbo pressure, 0 to 1.
var build: CarBuild ## Looks and hull. Handling comes from `spec`.

var _shift_left := 0.0
var _limiter_time := 0.0
var _last_velocity := Vector3.ZERO
var _spawn: Transform3D
var _handbrake_on := false
var _query := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	if build == null:
		build = CarBuild.new()
	if spec == null:
		spec = CarSpec.new()
	for i in 4:
		wheels.append(Wheel.new())
	apply_spec()
	can_sleep = false
	continuous_cd = true
	linear_damp_mode = DAMP_MODE_REPLACE
	angular_damp_mode = DAMP_MODE_REPLACE
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.25
	var ends := build.slices()
	var roof := build.cabin_slices()
	var wide: float = ends.map(func(s: Array) -> float: return s[1]).max()
	var high: float = roof.map(func(s: Array) -> float: return s[3]).max()
	var long: float = ends[-1][0] - ends[0][0]
	for box: Array in [[Vector3(wide * 1.94, 0.5, long - 0.05), Vector3(0, 0.55, (ends[-1][0] + ends[0][0]) / 2)],
			[Vector3(wide * 1.4, high - 0.78, (roof[-1][0] - roof[0][0]) * 0.6), Vector3(0, (high + 0.78) / 2, (roof[-1][0] + roof[0][0]) / 2)]]:
		var c := CollisionShape3D.new()
		c.shape = BoxShape3D.new()
		c.shape.size = box[0]
		c.position = box[1]
		add_child(c)
	collision_mask = 3
	_query.collision_mask = 1
	_query.exclude = [get_rid()]
	_spawn = global_transform
	if puppet:
		player_controlled = false
		freeze = true
		freeze_mode = FREEZE_MODE_KINEMATIC
		collision_layer = 0
		collision_mask = 0


## Call after changing `spec`.
func apply_spec() -> void:
	mass = spec.mass
	center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, spec.center_of_mass_height, 0)
	var size := spec.mass * spec.wheelbase * spec.wheelbase
	inertia = Vector3(0.23 * size, 0.25 * size * spec.yaw_inertia, 0.28 * spec.mass * spec.track_width * spec.track_width * 0.6)
	var to_front := spec.wheelbase * (1.0 - spec.front_weight)
	for i in 4:
		var w := wheels[i]
		w.front = i < 2
		w.local = Vector3(spec.track_width * (-0.5 if i % 2 == 0 else 0.5) * (spec.front_track if w.front else 1.0), CarSpec.WHEEL_RADIUS - spec.ride_height,
			-to_front if w.front else spec.wheelbase - to_front)
		w.corner_mass = spec.mass * 0.5 * (spec.front_weight if w.front else 1.0 - spec.front_weight)


func reset(to := _spawn) -> void:
	global_transform = to
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_last_velocity = Vector3.ZERO
	gear = 1
	engine_speed = CarSpec.IDLE_RPM / RPM
	steer = 0.0
	steer_angle = 0.0
	_handbrake_on = false
	for w in wheels:
		w.spin = 0.0
	reset_physics_interpolation()


## Sets off at a speed with wheels, gear and engine already matching.
func launch(v: float) -> void:
	linear_velocity = -global_basis.z * v
	_last_velocity = linear_velocity
	speed = v
	gear = 1
	while gear < int(spec.gears) and v / CarSpec.WHEEL_RADIUS * spec.ratio(gear) * RPM > spec.redline * 0.7:
		gear += 1
	engine_speed = v / CarSpec.WHEEL_RADIUS * spec.ratio(gear)
	for w in wheels:
		w.spin = v / CarSpec.WHEEL_RADIUS


func rpm() -> float:
	return engine_speed * RPM


func _unhandled_input(event: InputEvent) -> void:
	if not player_controlled or event.is_echo():
		return
	if event.is_action_pressed("reset_car"):
		# Upright again where you are; from far below, back to the start.
		if global_position.y < -5.0:
			reset()
		else:
			reset(Transform3D(Basis(Vector3.UP, global_rotation.y), global_position + Vector3.UP * 0.3))
	elif event.is_action_pressed("shift_up"):
		shift(1)
	elif event.is_action_pressed("shift_down"):
		shift(-1)
	elif event.is_action_pressed("handbrake"):
		_handbrake_on = not _handbrake_on


func shift(direction: int) -> void:
	var next := clampi(gear + direction, -1, int(spec.gears))
	if next != gear:
		gear = next
		_shift_left = spec.shift_time


func _read_player(dt: float) -> void:
	var gas := Input.get_action_strength("throttle")
	brake = Input.get_action_strength("brake")
	if Settings.auto_throttle and brake < 0.05:
		gas = 1.0
	throttle = smooth_throttle(throttle, gas, dt)
	handbrake = float(_handbrake_on) if Settings.handbrake_is_toggle else Input.get_action_strength("handbrake")
	clutch = Input.get_action_strength("clutch")
	var left := Input.get_action_raw_strength("steer_left")
	var target := Input.get_action_raw_strength("steer_right") - left
	# Whole values are keys (or a stick at full lock, where smoothing is harmless).
	if is_zero_approx(target) or is_equal_approx(absf(target), 1.0):
		steer = smooth_keys(steer, target, dt)
	else:
		var x := clampf((absf(target) - Settings.stick_deadzone) / (1.0 - Settings.stick_deadzone), 0, 1)
		steer = move_toward(steer, signf(target) * pow(x, Settings.stick_curve), 14.0 * dt)


## Keys jump straight to full, which would only spin the tires.
static func smooth_throttle(current: float, target: float, dt: float) -> float:
	return move_toward(current, target, (3.5 if target > current else 9.0) * dt)


static func smooth_keys(current: float, target: float, dt: float) -> float:
	var returning := is_zero_approx(target) or signf(target) != signf(current)
	return move_toward(current, target, (Settings.keyboard_return_speed if returning else Settings.keyboard_steer_speed) * dt)


## Everything needed to show this car somewhere else, as 14 numbers.
func state() -> PackedFloat32Array:
	var p := global_position
	var q := global_basis.get_rotation_quaternion()
	return PackedFloat32Array([p.x, p.y, p.z, q.x, q.y, q.z, q.w, linear_velocity.x, linear_velocity.y, linear_velocity.z,
		steer_angle, rpm(), brake, maxf(wheels[2].slip, wheels[3].slip)])


## Poses a puppet. `blend` mixes toward `next`, for smooth motion between recorded states.
func show_state(s: PackedFloat32Array, next := PackedFloat32Array(), blend := 0.0) -> void:
	var q := Quaternion(s[3], s[4], s[5], s[6]).normalized()
	var p := Vector3(s[0], s[1], s[2])
	if not next.is_empty():
		p = p.lerp(Vector3(next[0], next[1], next[2]), blend)
		q = q.slerp(Quaternion(next[3], next[4], next[5], next[6]).normalized(), blend)
	global_transform = Transform3D(Basis(q), p)
	var v := Vector3(s[7], s[8], s[9])
	linear_velocity = v
	speed = v.length()
	var local_v := global_basis.inverse() * v
	drift_angle = atan2(local_v.x, -local_v.z) if speed > 2.0 else 0.0
	steer_angle = s[10]
	engine_speed = s[11] / RPM
	brake = s[12]
	for w in wheels:
		w.steer = steer_angle if w.front else 0.0
		w.grounded = true
		w.point = global_transform * Vector3(w.local.x, 0, w.local.z)
		w.normal = global_basis.y
		w.compression = 9.81 / pow(TAU * (spec.spring_hz_front if w.front else spec.spring_hz_rear), 2)
		w.v_forward = -local_v.z
		w.v_right = local_v.x
		w.slip = s[13] if not w.front else 0.0
		w.spin = (-local_v.z + (w.slip * 1.5 if w.slip > 1.3 else 0.0)) / CarSpec.WHEEL_RADIUS


func _physics_process(dt: float) -> void:
	if puppet:
		return
	if player_controlled:
		_read_player(dt)
	var local_v := global_basis.inverse() * linear_velocity
	speed = linear_velocity.length()
	drift_angle = atan2(local_v.x, -local_v.z) if speed > 2.0 else 0.0

	var hit := (linear_velocity - _last_velocity).length()
	if hit > 2.5:
		crashed.emit(hit, global_basis.inverse() * (linear_velocity - _last_velocity))
	_last_velocity = linear_velocity

	var gas := throttle
	var stop := brake
	if Settings.automatic_gears:
		if gear == -1:
			gas = brake
			stop = throttle
		_auto_shift(dt, -local_v.z)
	_steer_wheels(dt, local_v)
	_suspension(dt)
	_drivetrain(dt, gas, stop)

	var tires := Vector3.ZERO
	for w in wheels:
		if w.grounded:
			tires += w.forward * w.force.x + w.right * w.force.y
			apply_force(w.normal * w.load + w.forward * w.force.x + w.right * w.force.y, w.point - global_position)
	apply_central_force(-linear_velocity * speed * spec.drag - global_basis.y * speed * speed * spec.downforce)
	if pace != 0.0 and speed > 3.0 and wheels.any(func(w: Wheel) -> bool: return w.grounded):
		apply_central_force(linear_velocity / speed * pace * mass)
	if guide_limit > 0.0 and speed > 8.0 and tires != Vector3.ZERO and -drift_angle * signf(guide) > 0.14:
		var across := linear_velocity.cross(Vector3.UP) / speed
		apply_central_force(across * clampf(guide - tires.dot(across) / mass, -guide_limit, guide_limit) * mass)
	_stabilize()


func _steer_wheels(dt: float, local_v: Vector3) -> void:
	var lock := deg_to_rad(spec.steering_lock)
	var reach := lerpf(lock, deg_to_rad(spec.high_speed_steer), clampf(speed / 30.0, 0, 1))
	var target := lerpf(steer, assist_steer, assist) * reach
	if -local_v.z > 3.0:
		# Like real caster: free front wheels point where the front axle is moving.
		var front_v := local_v.x + angular_velocity.dot(global_basis.y) * wheels[0].local.z
		target += Settings.steering_help * atan2(front_v, -local_v.z) * clampf((-local_v.z - 3.0) / 5.0, 0, 1)
	steer_angle = move_toward(steer_angle, clampf(target, -lock, lock), deg_to_rad(spec.steering_speed) * dt)
	# Ackermann: the inside wheel turns tighter.
	var inside := 1.0 + 0.1 * absf(steer_angle)
	wheels[0].steer = steer_angle * (inside if steer_angle < 0 else 1.0)
	wheels[1].steer = steer_angle * (inside if steer_angle > 0 else 1.0)


func _suspension(dt: float) -> void:
	var space := get_world_3d().direct_space_state
	var up := global_basis.y
	for w in wheels:
		var hz := spec.spring_hz_front if w.front else spec.spring_hz_rear
		var stiffness := w.corner_mass * pow(TAU * hz, 2)
		var rest := 9.81 / pow(TAU * hz, 2)
		var hub := global_transform * w.local
		_query.from = hub + up * RAY_UP
		_query.to = hub - up * (CarSpec.WHEEL_RADIUS + rest)
		var hit := space.intersect_ray(_query)
		w.grounded = not hit.is_empty()
		if not w.grounded:
			w.compression = move_toward(w.compression, 0.0, 2.0 * dt)
			w.load = 0.0
			continue
		w.point = hit.position
		w.normal = hit.normal
		var v := linear_velocity + angular_velocity.cross(w.point - to_global(center_of_mass))
		w.compression = rest + RAY_UP + CarSpec.WHEEL_RADIUS - _query.from.distance_to(w.point)
		w.load = stiffness * w.compression - 2.0 * spec.damping * sqrt(stiffness * w.corner_mass) * v.dot(w.normal)
		w.load += maxf(w.compression - rest - spec.bump_travel, 0.0) * stiffness * 8.0
		w.forward = (global_basis * Vector3(sin(w.steer), 0, -cos(w.steer))).slide(w.normal).normalized()
		w.right = w.forward.cross(w.normal)
		v_to_wheel(w, v)
	for axle in 2:
		var l := wheels[axle * 2]
		var r := wheels[axle * 2 + 1]
		var roll := (l.compression - r.compression) * 1000.0 * (spec.antiroll_front if axle == 0 else spec.antiroll_rear)
		l.load = maxf(l.load + roll, 0.0) if l.grounded else 0.0
		r.load = maxf(r.load - roll, 0.0) if r.grounded else 0.0
	for w in wheels:
		var base := spec.front_grip if w.front else spec.rear_grip
		w.grip = base * surface_grip * clampf(1.0 - spec.load_sensitivity * (w.load / (w.corner_mass * 9.81) - 1.0), 0.6, 1.3)


static func v_to_wheel(w: Wheel, v: Vector3) -> void:
	w.v_forward = v.dot(w.forward)
	w.v_right = v.dot(w.right)


func _drivetrain(dt: float, gas: float, stop: float) -> void:
	_shift_left = maxf(_shift_left - dt, 0.0)
	var h := dt / SUBSTEPS
	var total_ratio := spec.ratio(gear)
	var radius := CarSpec.WHEEL_RADIUS
	var share: Array[float] = [spec.front_drive, 1.0 - spec.front_drive]
	var driven_inertia := CarSpec.WHEEL_INERTIA * (4.0 if share[0] > 0.0 and share[1] > 0.0 else 2.0)
	# The handbrake opens the clutch, as a drift driver would.
	var engaged := 0.0 if _shift_left > 0.0 or gear == 0 or handbrake > 0.3 else 1.0 - clutch
	if Settings.traction_control > 0.0:
		var spinning := 0.0
		for w in wheels:
			if share[0 if w.front else 1] > 0.0:
				spinning = maxf(spinning, (absf(w.spin * radius) - absf(w.v_forward)) / maxf(absf(w.v_forward), MIN_SLIP_SPEED))
		gas *= 1.0 - Settings.traction_control * clampf((spinning - spec.peak_wheelspin) / 0.2, 0, 0.95)
	boost = move_toward(boost, gas * smoothstep(0.25, 0.6, rpm() / spec.redline), dt * (1.4 if gas > 0.5 else 5.0))
	var peak_side := tan(deg_to_rad(spec.peak_slip_degrees))
	for w in wheels:
		w.force = Vector2.ZERO
		w.slip = 0.0

	for step in SUBSTEPS:
		var driven := (wheels[0].spin + wheels[1].spin) * 0.5 * share[0] + (wheels[2].spin + wheels[3].spin) * 0.5 * share[1]
		var engine := spec.engine_torque(engine_speed * RPM, gas if _shift_left <= 0.0 else 0.0, boost)
		if engine_speed * RPM < CarSpec.IDLE_RPM:
			engine = maxf(engine, 60.0)
		# Torque that would match both sides within this substep, limited by what the clutch can hold.
		var bite := engaged * spec.clutch_strength * smoothstep(CarSpec.IDLE_RPM * 1.15, CarSpec.IDLE_RPM * 2.2, engine_speed * RPM)
		var match_torque := (engine_speed - driven * total_ratio) / (h * (1.0 / spec.flywheel + total_ratio * total_ratio / driven_inertia))
		var passed := clampf(match_torque, -bite, bite)
		engine_speed = maxf(engine_speed + (engine - passed) / spec.flywheel * h, 30.0)

		for w in wheels:
			var fx := 0.0
			if w.grounded:
				var reference := maxf(absf(w.v_forward), MIN_SLIP_SPEED)
				var sx := (w.spin * radius - w.v_forward) / reference / spec.peak_wheelspin
				var sy := -w.v_right / reference / peak_side
				var s := sqrt(sx * sx + sy * sy)
				if s > 0.0001:
					var f := w.load * w.grip * tire_curve(s) / s
					fx = f * sx
					w.force += Vector2(fx, f * sy) / SUBSTEPS
				w.slip += s / SUBSTEPS
			var torque := passed * total_ratio * share[0 if w.front else 1] * 0.5 - fx * radius
			w.spin += torque * h / CarSpec.WHEEL_INERTIA
			var braking := stop * spec.brake_force * (spec.brake_bias if w.front else 1.0 - spec.brake_bias) * 0.5
			# Anti-lock: ease off once the wheel turns much slower than the road.
			if absf(w.spin * radius) < absf(w.v_forward) * (1.0 - spec.peak_wheelspin * 1.2) and speed > 3.0:
				braking *= 0.15
			if not w.front:
				braking += handbrake * spec.handbrake_force * 0.5
			w.spin = move_toward(w.spin, 0.0, (braking + 0.012 * w.load * radius) * h / CarSpec.WHEEL_INERTIA)
		for axle in 2:
			if share[axle] > 0.0:
				var l := wheels[axle * 2]
				var r := wheels[axle * 2 + 1]
				var trade := (r.spin - l.spin) * 0.5 * spec.differential_lock
				l.spin += trade
				r.spin -= trade


## Rises to 1 at peak slip, then eases down to sliding grip.
func tire_curve(s: float) -> float:
	if s < 1.0:
		return sin(s * PI * 0.5)
	return lerpf(spec.sliding_grip, 1.0, exp(1.0 - s))


func _auto_shift(dt: float, forward_speed: float) -> void:
	if gear < 1:
		if throttle > 0.1 and forward_speed > -1.0:
			gear = 1
		return
	# Computer drivers never mean to reverse; for them the brake just holds the car.
	if can_reverse and brake > 0.1 and throttle < 0.1 and forward_speed < 0.7:
		gear = -1
		return
	if _shift_left > 0.0 or handbrake > 0.3 or clutch > 0.3:
		return
	# Gears follow road speed, so wheelspin in a drift doesn't cause hunting.
	var road := absf(forward_speed) / maxf(cos(drift_angle), 0.5) / CarSpec.WHEEL_RADIUS * RPM
	_limiter_time = _limiter_time + dt if rpm() > spec.redline * 0.97 else 0.0
	if gear < int(spec.gears) and (road * spec.ratio(gear) > spec.redline * 0.93
			or (_limiter_time > 0.35 and road * spec.ratio(gear + 1) > spec.redline * 0.4)):
		shift(1)
		_limiter_time = 0.0
	elif gear > 1 and road * spec.ratio(gear - 1) < spec.redline * (
			0.4 if absf(drift_angle) > 0.2 else 0.72 if throttle > 0.7 else 0.5):
		shift(-1)


func _stabilize() -> void:
	if Settings.stability <= 0.0 or not (wheels[2].grounded or wheels[3].grounded) or speed < 4.0 or absf(drift_angle) > 2.0:
		return
	var too_far := signf(drift_angle) * maxf(absf(drift_angle) - deg_to_rad(38), 0.0)
	var yaw := angular_velocity.dot(global_basis.y)
	apply_torque(-global_basis.y * inertia.y * Settings.stability * (too_far * 14.0 + yaw * 0.9))
