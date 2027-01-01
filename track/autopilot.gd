class_name Autopilot
extends RefCounted
## Drives a Car along a Track by pressing the same controls a player has.
## Used to prove tracks are driveable, for demos, and blended in lightly as drift assistance.

var throttle := 0.0
var steer := 0.0
var brake := 0.0
var handbrake := 0.0
var _pulling := 0.0
var _rest := 0.0 ## Seconds until the handbrake may be pulled again.


func drive(car: Car, track: Track, here: Vector2, time: float) -> void:
	var v := maxf(car.speed, 5.0)
	# The car needs a moment to swing, so steer for where it will be shortly.
	var ahead := minf(here.x + v * 0.3, track.total_length())
	var error := here.y - track.value(track.lane_offsets, here.x)
	var drift_now := rad_to_deg(-car.drift_angle)
	var nose := -car.global_rotation.y
	var course := wrapf(nose + car.drift_angle - track.value(track.headings, here.x), -PI, PI)
	var want_course := -atan(error * 0.05)
	var pull := v * v * track.value(track.curves, ahead) + v * 1.5 * (want_course - course)
	pull = clampf(pull, -9.5, 9.5)
	var road_pull := v * v * track.value(track.curves, ahead)
	var goal := pull_to_angle(pull)
	var lean := pull / 8.0 ## Steering needed just to stay in this corner.
	var step := 1.0 / Engine.physics_ticks_per_second
	_rest -= step
	handbrake = 0.0
	if absf(road_pull) > 4.5:
		# A real corner: hold a slide, opening or closing the angle to stay on line.
		var side := signf(road_pull)
		goal = side * clampf(27.0 + (pull - road_pull) * side * 3.0, 18.0, 42.0)
		lean = side * clampf(0.9 + (pull - road_pull) * side * 0.05, 0.6, 1.2)
		if _pulling > 0.0 or (drift_now * side < 12.0 and _rest <= 0.0 and (pull - road_pull) * side > -4.0):
			if _pulling <= 0.0:
				_pulling = 0.5
				_rest = 1.0
			_pulling = _pulling - step if drift_now * side < 16.0 else 0.0
			handbrake = 1.0
	var turning := -rad_to_deg(car.angular_velocity.y)
	steer = clampf((goal - drift_now) * 0.05 - (turning - rad_to_deg(lean * 8.0 / v)) * 0.008 + 0.35 * lean, -1, 1)
	var late := track.distance_at(time) - here.x
	var want_speed := track.speed_at(ahead) + clampf(late * 0.4, -4, 4)
	throttle = clampf((want_speed - car.speed) * 0.35 + 0.3 + absf(drift_now) * 0.012, 0.45 if absf(drift_now) > 12.0 else 0.0, 1)
	if handbrake > 0.0:
		throttle = 0.0
	brake = clampf((car.speed - want_speed - 3.0) * 0.15, 0, 0.6)


## The drift angle, in degrees, at which the car pulls sideways this hard.
static func pull_to_angle(pull: float) -> float:
	var p := absf(pull)
	return signf(pull) * (p / 5.0 * 8.0 if p < 5.0 else 8.0 + (p - 5.0) * 10.0)
