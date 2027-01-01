class_name Judge
extends RefCounted
## Turns driving into rhythm scores. Every beat is rated on lane position, drift style and timing.

signal beat_scored(quality: float)
signal corner_rated(name: String, quality: float)
signal combo_lost(size: int)
signal clipped

const RATINGS := [[0.88, "Perfect"], [0.74, "Smooth"], [0.56, "Clean"]]
const GRADES := [[0.94, "S"], [0.86, "A"], [0.74, "B"], [0.58, "C"], [0.0, "D"]]
const TIERS := [0, 12, 32, 64] ## Combo needed for x1, x2, x3, x4.

var track: Track
var score := 0
var combo := 0
var best_combo := 0
var beats := 0
var counts := {Perfect = 0, Smooth = 0, Clean = 0, clips = 0, crashes = 0}
## 0..1 right now, smoothed a little. Drives the music.
var quality := 1.0
var inside := true
var best_moment := 0.0
## What the corner just rated was: 1 drift, 2 drop sweep.
var rated_kind := 0
var answers := [] ## Start times of corners that count double.

var _sum := 0.0
var _beat_sum := 0.0
var _beat_ticks := 0
var _beat := -1
var _corner := []
var _corner_sum := 0.0
var _corner_ticks := 0
var _best_corner := 0.0
var _next_clip := 0
var _tap_cooldown := 0.0


func _init(on: Track) -> void:
	track = on
	answers = track.answers().map(func(i: int) -> float: return track.corners[i][0])


func accuracy() -> float:
	return _sum / beats if beats > 0 else 0.0


func grade() -> String:
	for g: Array in GRADES:
		if accuracy() >= g[0]:
			return g[1]
	return "D"


func tier() -> int:
	var t := 0
	while t + 1 < TIERS.size() and combo >= TIERS[t + 1]:
		t += 1
	return t


## Call once per physics tick. `here` is from Track.locate().
func tick(car: Car, here: Vector2, time: float, dt: float) -> void:
	_tap_cooldown -= dt
	var now := rate(track, car, here, time - Settings.input_delay_ms / 1000.0)
	quality = lerpf(quality, now, 1.0 - exp(-6.0 * dt))
	inside = now > 0.15
	if time < 0.0 or time > track.song_length:
		return

	_beat_sum += now
	_beat_ticks += 1
	var beat := int(track.beat_at(time))
	if beat != _beat:
		if _beat >= 0:
			_finish_beat(_beat_sum / _beat_ticks)
		_beat = beat
		_beat_sum = 0.0
		_beat_ticks = 0

	var corner := track.corner_at(time)
	if _corner.is_empty() or corner[0] != _corner[0]:
		_finish_corner()
		_corner = corner
	# The first moments of a corner are the change of direction; don't punish those.
	if time > corner[0] + 0.45:
		_corner_sum += now
		_corner_ticks += 1

	while _next_clip < track.clips.size() and here.x > track.clips[_next_clip][0]:
		if absf(here.y - track.clips[_next_clip][1]) < 1.5 and absf(car.drift_angle) > 0.2:
			counts.clips += 1
			score += 250 * (tier() + 1)
			clipped.emit()
		_next_clip += 1


## How good this instant is, 0..1. Outside the lane it's near zero.
static func rate(track: Track, car: Car, here: Vector2, time: float) -> float:
	var half := track.value(track.lane_halves, here.x)
	var off := absf(here.y - track.value(track.lane_offsets, here.x)) / half
	var lane := 1.0 - smoothstep(0.55, 1.1, off) * 0.6
	if off > 1.0:
		lane *= 1.0 - smoothstep(1.0, 1.35, off)
	var corner := track.corner_at(track.times[track.index_at(here.x)])
	var style := 1.0
	if corner[2] != 0:
		var angle: float = rad_to_deg(-car.drift_angle) * corner[2]
		# Right after a change of direction the car is still swinging through zero.
		var swing := 1.0 - smoothstep(0.35, 0.9, time - corner[0])
		style = maxf(smoothstep(6.0, 18.0, angle) * (1.0 - smoothstep(55.0, 85.0, angle)), swing * 0.9)
	else:
		style = 1.0 - smoothstep(25.0, 60.0, rad_to_deg(absf(car.drift_angle))) * 0.4
	var late := absf(track.distance_at(time) - here.x) / maxf(car.speed, 8.0)
	var timing := 1.0 - smoothstep(0.12, 0.6, late)
	return lane * (0.3 + style * 0.5 + timing * 0.2)


## Call after the song jumps to another moment.
func jump(time: float) -> void:
	_beat = -1
	_beat_sum = 0.0
	_beat_ticks = 0
	_corner = []
	_corner_sum = 0.0
	_corner_ticks = 0
	_next_clip = 0
	while _next_clip < track.clips.size() and track.clips[_next_clip][0] < track.distance_at(time):
		_next_clip += 1


func _snapshot() -> Array:
	return [score, combo, best_combo, beats, _sum, counts.duplicate()]


func _restore(s: Array) -> void:
	score = s[0]
	combo = s[1]
	best_combo = s[2]
	beats = s[3]
	_sum = s[4]
	counts = s[5]


func _finish_beat(q: float) -> void:
	beats += 1
	_sum += q
	if q >= 0.5:
		combo += 1
		best_combo = maxi(best_combo, combo)
	elif q < 0.25:
		drop_combo()
	score += int(100 * q * (tier() + 1))
	beat_scored.emit(q)


func _finish_corner() -> void:
	if not _corner.is_empty() and _corner[2] != 0 and _corner_ticks > 60:
		var q := _corner_sum / _corner_ticks
		if q > _best_corner:
			_best_corner = q
			best_moment = _corner[0]
		rated_kind = _corner[3]
		for r: Array in RATINGS:
			if q >= r[0]:
				counts[r[1]] += 1
				score += int(500 * q * (tier() + 1)) * (2 if _corner[0] in answers else 1)
				corner_rated.emit(r[1], q)
				break
	_corner_sum = 0.0
	_corner_ticks = 0


func drop_combo() -> void:
	if combo >= 8:
		combo_lost.emit(combo)
	combo = 0


## A light brush of the wall with the tail out is style, not a mistake.
func wall_tap(car: Car) -> bool:
	if _tap_cooldown > 0.0 or absf(car.drift_angle) < 0.25:
		return false
	_tap_cooldown = 2.0
	score += 150 * (tier() + 1)
	return true


func crash() -> void:
	counts.crashes += 1
	quality = 0.0
	drop_combo()


func summary() -> Dictionary:
	return {score = score, accuracy = snappedf(accuracy(), 0.0001), grade = grade(), combo = best_combo, counts = counts.duplicate()}
