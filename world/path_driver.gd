class_name PathDriver
extends RefCounted
## Drives a real Car along a line of points: AI racers, convoy friends, rivals and the goose.

var points := PackedVector3Array()
var closed := false
var skill := 1.0 ## Fraction of the grip it dares to use.
var top := 90.0 ## Speed limit, m/s.
var lane := 0.0 ## Meters to the right of the line.
var index := 0
var laps := 0
var _fast := PackedFloat32Array()
var _stuck := 0.0


func follow(line: PackedVector3Array, is_closed := false) -> void:
	points = line
	closed = is_closed
	index = 0
	# Fastest speed through each point, then work backward so braking starts early enough.
	var n := points.size()
	_fast.resize(n)
	for i in n:
		var a := _at(i - 3)
		var b := _at(i)
		var c := _at(i + 3)
		var bend := absf((b - a).signed_angle_to(c - b, Vector3.UP)) / maxf((c - a).length() * 0.5, 0.5)
		_fast[i] = clampf(sqrt(8.2 / maxf(bend, 0.0005)), 5.0, 90.0)
	for lap in 2 if closed else 1:
		for i in range(n - 1, -1, -1):
			if i == n - 1 and not closed:
				continue
			var next := _fast[(i + 1) % n]
			_fast[i] = minf(_fast[i], sqrt(next * next + 2.0 * 6.0 * _at(i).distance_to(_at(i + 1))))


func _at(i: int) -> Vector3:
	return points[posmod(i, points.size())] if closed else points[clampi(i, 0, points.size() - 1)]


func _side(i: int) -> Vector3:
	return (_at(i + 1) - _at(i - 1)).cross(Vector3.UP).normalized()


func finished() -> bool:
	return not closed and index >= points.size() - 2


## Meters driven along the line, counting laps.
func progress(length: float) -> float:
	return (laps + index / float(points.size())) * length


func drive(car: Car, dt: float, pace := 1.0) -> void:
	if points.size() < 2:
		return
	var at := car.global_position
	for i in 12:
		var next := index + 1
		if not closed and next >= points.size():
			break
		if _at(next).distance_squared_to(at) > _at(index).distance_squared_to(at):
			break
		index = next
		if index >= points.size():
			index = 0
			laps += 1
	var reach := 4.0 + car.speed * 0.42
	var aim := index
	var gone := 0.0
	while gone < reach and (closed or aim < points.size() - 1) and aim < index + points.size():
		gone += _at(aim).distance_to(_at(aim + 1))
		aim += 1
	var to := car.to_local(_at(aim) + _side(aim) * lane)
	# Turn toward the aim point, and catch any slide.
	var bend := atan2(to.x, maxf(-to.z, 0.5))
	car.steer = clampf(bend * 2.6 + clampf(car.drift_angle, -0.6, 0.6) * 1.1, -1, 1)
	var want := minf(_fast[index % _fast.size()] * sqrt(skill) * pace, top)
	var off := want - car.speed
	car.throttle = clampf(off * 0.5 + 0.12, 0, 1) * (1.0 - 0.6 * clampf(absf(car.drift_angle) - 0.25, 0, 1))
	car.brake = clampf(-off * 0.3 - 0.15, 0, 1)
	car.handbrake = 0.0
	# Wedged against something: pop back onto the line.
	_stuck = _stuck + dt if car.speed < 1.5 and want > 4.0 else 0.0
	if _stuck > 2.5 or at.distance_to(_at(index)) > 45.0 or at.y < _at(index).y - 8.0:
		_stuck = 0.0
		place(car, index)


func place(car: Car, i: int) -> void:
	var ahead := (_at(i + 1) - _at(i)).normalized()
	car.reset(Transform3D(Basis.looking_at(ahead), _at(i) + _side(i) * lane + Vector3.UP * 0.4))
