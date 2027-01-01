class_name Pace
## Gentle help that keeps the car near the beat. Only ever adds speed or drag, never steers.

const LIMIT := 3.2 ## m/s²


## Sets a car's pace and path help for this tick. `here` is from Track.locate().
static func help(car: Car, track: Track, here: Vector2, time: float) -> void:
	car.pace = push(track, here.x, time, car.speed)
	car.guide_limit = Track.LEVELS[track.level].guide
	var v := car.speed
	var error := here.y - track.value(track.lane_offsets, here.x)
	var course := wrapf(-car.global_rotation.y + car.drift_angle - track.value(track.headings, here.x), -PI, PI)
	car.guide = v * v * track.value(track.curves, here.x) + v * 1.2 * (-atan(error * 0.05) - course)


static func push(track: Track, distance: float, time: float, speed: float) -> float:
	var gap := track.distance_at(time) - distance
	var faster := track.speed_at(distance) - speed
	return clampf(gap * 0.35 + faster * 0.6, -LIMIT, LIMIT)
