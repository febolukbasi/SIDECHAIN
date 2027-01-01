class_name Track
extends RefCounted
## A road made from a song. Sampled every STEP meters, with the time the car should be there.
## Angles are clockwise from -Z seen from above, so positive curvature turns right.

const VERSION := 1
const STEP := 2.0
const LEAD_IN := 4.0 ## Seconds of road before the song starts.
const RUN_OUT := 5.0
const TICK := 1.0 / 60.0
const ROAD_HALF := 9.0 ## Meters, for one player.
const MAX_HEADING := 1.25 ## Below a quarter turn from straight ahead, a road can never cross itself.
const DRIFT_PULL := 7.9 ## Sideways m/s² of a comfortable drift, measured from the car.

const LEVELS := [
	{name = "Relaxed", slow = 62.0, fast = 74.0, corner = 3.6, lane = 4.6, blend = 1.5, assist = 0.55, guide = 4.2, pull = 0.94},
	{name = "Easy", slow = 68.0, fast = 84.0, corner = 3.0, lane = 3.9, blend = 1.35, assist = 0.3, guide = 3.8, pull = 0.96},
	{name = "Normal", slow = 76.0, fast = 96.0, corner = 2.5, lane = 3.3, blend = 1.2, assist = 0.0, guide = 3.4, pull = 0.98},
	{name = "Hard", slow = 84.0, fast = 108.0, corner = 2.2, lane = 2.8, blend = 1.1, assist = 0.0, guide = 3.1, pull = 1.0},
	{name = "Ridiculous", slow = 92.0, fast = 122.0, corner = 1.9, lane = 2.3, blend = 1.0, assist = 0.0, guide = 2.8, pull = 1.03},
]

var level := 2
var song_length := 0.0
var beat_times := PackedFloat64Array()
var energy := PackedFloat32Array()
var accents := PackedFloat32Array()
var drops := PackedInt32Array()
var bar := 0
var half_time := false
var road_half := ROAD_HALF
## Seconds behind the song this car should be, for following another car. Never changes the beats.
var lag := 0.0
# Per sample:
var points := PackedVector3Array()
var times := PackedFloat32Array()
var headings := PackedFloat32Array()
var curves := PackedFloat32Array()
var lane_offsets := PackedFloat32Array()
var lane_halves := PackedFloat32Array()
## [start time, end time, direction, kind] with kind 0 cruise, 1 drift, 2 drop sweep.
var corners := []
## [distance, offset from the road center] of bonus points to clip.
var clips := []
## [start distance, end distance]
var tunnels := []


static func make(song: Dictionary, song_key: String, difficulty: int, remix := 0, first_heading := 0.0) -> Track:
	var t := Track.new()
	t.level = clampi(difficulty, 0, LEVELS.size() - 1)
	t.song_length = song.length
	t.beat_times = PackedFloat64Array(song.beats)
	t.energy = PackedFloat32Array(song.energy)
	t.accents = PackedFloat32Array(song.accents)
	t.drops = PackedInt32Array(song.drops)
	t.bar = int(song.bar)
	t.half_time = song.bpm > 140.0
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%s|%d|%d|%d" % [song_key, difficulty, remix, VERSION]).hash()
	t._generate(song, rng, first_heading)
	return t


func _generate(song: Dictionary, rng: RandomNumberGenerator, first_heading: float) -> void:
	var L: Dictionary = LEVELS[level]
	var calm: bool = song.confidence < 0.32
	var wish: Dictionary = song.get("road", {}) ## The player's changes from the song editor.
	var ticks := int((LEAD_IN + song_length + RUN_OUT) / TICK)
	var quiet := PackedByteArray()
	var build := PackedByteArray()
	quiet.resize(beat_times.size() + 1)
	build.resize(beat_times.size() + 1)
	for q: Array in song.quiet:
		for b in range(q[0], q[1]):
			quiet[b] = 1
	for q: Array in song.builds:
		for b in range(q[0], q[1]):
			build[b] = 1

	# 1. Target speed follows energy and climbs through builds.
	var speed := PackedFloat32Array()
	speed.resize(ticks)
	var beat := 0
	for i in ticks:
		var t := i * TICK - LEAD_IN
		while beat + 1 < beat_times.size() and beat_times[beat + 1] <= t:
			beat += 1
		var e := 0.5 if calm else energy[beat] if t > 0 and not energy.is_empty() else 0.3
		if build[beat]:
			e = maxf(e, 0.85)
		speed[i] = lerpf(L.slow, L.fast, e) / 3.6
	speed = _smooth(_smooth(speed, 3.0), 2.0)

	# 2. Corners start on bars and alternate, so the road always heads onward.
	var pull := PackedFloat32Array()
	var shift := PackedFloat32Array()
	var half := PackedFloat32Array()
	var slope := PackedFloat32Array()
	for a: PackedFloat32Array in [pull, shift, half, slope]:
		a.resize(ticks)
	half.fill(L.lane)
	var heading := first_heading
	var side := 1 if rng.randf() < 0.5 else -1
	var b := bar
	var since_rest := 0
	while b < beat_times.size():
		var start := beat_times[b]
		var is_drop := drops.has(b)
		var v := speed[clampi(int((start + LEAD_IN) / TICK), 0, ticks - 1)]
		var shortest: float = L.corner
		var kind := 1
		if is_drop:
			kind = 2
			shortest = maxf(4.5, L.corner * 1.6)
		elif calm:
			shortest = maxf(4.5, L.corner * 1.5)
			kind = 1 if rng.randf() < 0.6 else 0
		elif quiet[b] or start < 2.0 or start > song_length - 9.0:
			kind = 0
			shortest = maxf(4.0, L.corner)
		elif build[b]:
			shortest = L.corner
		else:
			# Long held slides now and then, and a breather between runs of corners.
			if rng.randf() < 0.25:
				shortest = L.corner * 1.6
			if since_rest >= 5 + level * 2 and rng.randf() < 0.5:
				kind = 0
				shortest = 1.5
		if _near(wish.get("rest", []), start):
			kind = 0
		elif _near(wish.get("drift", []), start) and kind == 0:
			kind = 1
			shortest = L.corner
		var count := 4
		while b + count < beat_times.size() and beat_times[b + count] - start < shortest and not drops.has(b + count):
			count += 4
		# Never leave a sliver before a drop: let the corner run into it.
		if b + count < beat_times.size() and not drops.has(b + count) and drops.has(b + count + 4) and beat_times[b + count + 4] - beat_times[b + count] < L.corner * 0.75:
			count += 4
		if _near(wish.get("flip", []), start):
			side = -side
		if kind > 0:
			if heading * side > 0.45:
				side = -side
			# A corner too gentle to slide through is no fun, so shorten it rather than soften it.
			var most: float = (MAX_HEADING - heading * side) * v / (DRIFT_PULL * L.pull * 0.94)
			while count > 4 and b + count < beat_times.size() and beat_times[b + count] - start > most:
				count -= 4
		var end: float = beat_times[b + count] if b + count < beat_times.size() else song_length
		var seconds := maxf(end - start, 0.1)
		var strength := 0.0
		if kind == 0:
			since_rest = 0
			strength = rng.randf_range(0.0, 2.2)
			if absf(heading) > 0.3:
				side = -int(signf(heading))
		else:
			since_rest += 1
			strength = DRIFT_PULL * L.pull * rng.randf_range(0.94, 1.0)
		var room := MAX_HEADING - heading * side
		strength = minf(strength, maxf(room, 0.0) * v / seconds)
		heading += side * strength * seconds / v
		var from := clampi(int((start + LEAD_IN) / TICK), 0, ticks)
		var to := clampi(int((end + LEAD_IN) / TICK), from, ticks)
		var width: float = L.lane * (1.3 if kind == 0 else 1.15 if kind == 2 else 0.8 if build[b] else rng.randf_range(0.9, 1.05))
		var hill := 0.05 if build[b] else -0.055 if kind == 2 else rng.randf_range(-0.03, 0.03)
		for i in range(from, to):
			pull[i] = side * strength
			shift[i] = side * (2.2 if kind > 0 else 0.0)
			half[i] = width
			slope[i] = hill
		corners.append([start, end, side if strength > 6.0 else 0, kind if strength > 6.0 else 0])
		side = -side
		b += count
	# The last seconds run straight and level, so another song's road can join on.
	for i in range(maxi(int((LEAD_IN + song_length - 7.0) / TICK), 0), ticks):
		pull[i] = 0.0
		shift[i] = 0.0
		slope[i] = 0.0
	pull = _smooth(_smooth(pull, L.blend * 0.5), L.blend * 0.5)
	shift = _smooth(_smooth(shift, 1.2), 0.8)
	half = _smooth(half, 1.5)
	var roomy := clampf(wish.get("width", 1.0), 0.8, 1.5)
	for i in ticks:
		half[i] = clampf(half[i] * roomy, 1.7, 6.0)
	slope = _smooth(_smooth(slope, 3.0), 2.0)

	# 3. Integrate through time, writing a sample each STEP meters.
	heading = first_heading
	var at := Vector2.ZERO
	var height := 20.0
	var distance := 0.0
	var next := 0.0
	for i in ticks:
		if distance >= next:
			var over := distance - next # Step back to the exact spot and moment.
			points.append(Vector3(at.x - sin(heading) * over, height, at.y + cos(heading) * over))
			times.append(i * TICK - LEAD_IN - over / speed[i])
			headings.append(heading)
			curves.append(pull[i] / (speed[i] * speed[i]))
			lane_offsets.append(shift[i])
			lane_halves.append(half[i])
			next += STEP
		# A gentle spring keeps the road between the sea and the sky.
		var climb := slope[i] - clampf((height - 20.0) / 300.0, -0.05, 0.05)
		var d := speed[i] * TICK
		heading += pull[i] / speed[i] * TICK
		at += Vector2(sin(heading), -cos(heading)) * d
		height += climb * d
		distance += d

	# 4. Bonus clipping points on the inside of drift corners, and tunnels that burst open at drops.
	for c: Array in corners:
		if c[2] != 0 and c[1] - c[0] > 1.5:
			var i := index_at(distance_at(lerpf(c[0], c[1], 0.6)))
			clips.append([i * STEP, lane_offsets[i] + c[2] * (lane_halves[i] + 0.4)])
	for d in drops:
		var exit := distance_at(beat_times[d])
		tunnels.append([maxf(exit - speed[0] * 5.0, 0.0), exit])


static func _near(list: Array, time: float) -> bool:
	return list.any(func(v: float) -> bool: return absf(v - time) < 0.35)


## Corners that answer a call: the first drift after a quiet stretch.
func answers() -> Array:
	var out := []
	for i in range(1, corners.size()):
		if corners[i][2] != 0 and corners[i - 1][2] == 0 and corners[i - 1][1] - corners[i - 1][0] >= 3.0 and corners[i][0] > 4.0:
			out.append(i)
	return out


## Moving average over `seconds`, run on tick data.
static func _smooth(x: PackedFloat32Array, seconds: float) -> PackedFloat32Array:
	var reach := maxi(int(seconds / TICK / 2), 1)
	var n := x.size()
	var sums := PackedFloat64Array()
	sums.resize(n + 1)
	for i in n:
		sums[i + 1] = sums[i] + x[i]
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var a := maxi(i - reach, 0)
		var b := mini(i + reach + 1, n)
		out[i] = (sums[b] - sums[a]) / (b - a)
	return out


## Makes room for several lanes side by side and moves this player's lane to slot 0..slots-1.
func widen(slot: int, slots: int) -> void:
	const APART := 6.5
	road_half = ROAD_HALF + APART * 0.5 * (slots - 1)
	var shift := (slot - (slots - 1) * 0.5) * APART
	for i in lane_offsets.size():
		lane_offsets[i] += shift
	for c: Array in clips:
		c[1] += shift


## Narrows the lane steadily toward the end.
func shrink(to: float) -> void:
	for i in lane_halves.size():
		lane_halves[i] *= lerpf(1.0, to, float(i) / lane_halves.size())


func total_length() -> float:
	return (points.size() - 1) * STEP


func index_at(distance: float) -> int:
	return clampi(int(distance / STEP), 0, points.size() - 2)


## Where the car should be at a song time.
func distance_at(time: float) -> float:
	time -= lag
	var i := clampi(times.bsearch(time) - 1, 0, times.size() - 2)
	return (i + clampf((time - times[i]) / (times[i + 1] - times[i]), 0, 1)) * STEP


func value(list: PackedFloat32Array, distance: float) -> float:
	var i := index_at(distance)
	return lerpf(list[i], list[i + 1], clampf(distance / STEP - i, 0, 1))


func speed_at(distance: float) -> float:
	var i := clampi(index_at(distance), 2, times.size() - 3)
	return 4 * STEP / (times[i + 2] - times[i - 2])


func beat_at(time: float) -> float:
	var i := clampi(beat_times.bsearch(time) - 1, 0, beat_times.size() - 2)
	return i + (time - beat_times[i]) / (beat_times[i + 1] - beat_times[i])


func corner_at(time: float) -> Array:
	for c: Array in corners:
		if time >= c[0] and time < c[1]:
			return c
	return [time, time, 0, 0]


static func direction(heading: float) -> Vector3:
	return Vector3(sin(heading), 0, -cos(heading))


static func rightward(heading: float) -> Vector3:
	return Vector3(cos(heading), 0, sin(heading))


## Position and facing on the lane, for spawning.
func place(distance: float, offset := NAN) -> Transform3D:
	var i := index_at(distance)
	var h := value(headings, distance)
	var p := points[i].lerp(points[i + 1], clampf(distance / STEP - i, 0, 1))
	p += rightward(h) * (value(lane_offsets, distance) if is_nan(offset) else offset)
	var forward := (points[i + 1] - points[i]).normalized()
	return Transform3D(Basis.looking_at(forward), p)


## Nearest spot on the road as [distance, sideways offset]. Searches near `hint` only.
func locate(at: Vector3, hint: float) -> Vector2:
	var best := INF
	var found := 0
	var center := index_at(hint)
	for i in range(maxi(center - 20, 0), mini(center + 40, points.size())):
		var d := Vector2(points[i].x - at.x, points[i].z - at.z).length_squared()
		if d < best:
			best = d
			found = i
	var away := at - points[found]
	return Vector2(clampf(found * STEP + away.dot(direction(headings[found])), 0, total_length()), away.dot(rightward(headings[found])))


## Problems that would make the road undriveable. Empty means fine.
func problems() -> Array[String]:
	var out: Array[String] = []
	for i in range(1, points.size() - 1):
		var v := speed_at(i * STEP)
		var gap := points[i].distance_to(points[i + 1])
		if not points[i].is_finite() or absf(gap - STEP) > 0.6:
			out.append("gap %.2f at %d" % [gap, i])
		if absf(curves[i]) * v * v > 8.8:
			out.append("corner too tight at %d" % i)
		if absf(curves[i] - curves[i - 1]) / STEP * v * v * v > 40.0:
			out.append("corner too sudden at %d" % i)
		if absf(headings[i]) > PI / 2:
			out.append("road doubles back at %d" % i)
		if lane_halves[i] < 1.5 or absf(lane_offsets[i]) + 1.0 > road_half:
			out.append("bad lane at %d" % i)
		if times[i] <= times[i - 1]:
			out.append("time stalls at %d" % i)
	return out


const SAVED := ["level", "song_length", "beat_times", "energy", "accents", "drops", "bar", "half_time", "points", "times",
	"headings", "curves", "lane_offsets", "lane_halves", "corners", "clips", "tunnels"]


func to_bytes() -> PackedByteArray:
	var d := {version = VERSION}
	for key: String in SAVED:
		d[key] = get(key)
	return var_to_bytes(d).compress(FileAccess.COMPRESSION_DEFLATE)


## Rebuilds a track received from someone else. Returns null unless everything checks out.
static func from_bytes(bytes: PackedByteArray) -> Track:
	if bytes.size() > 4_000_000:
		return null
	var raw := bytes.decompress_dynamic(32_000_000, FileAccess.COMPRESSION_DEFLATE)
	if raw.is_empty():
		return null
	var d: Variant = bytes_to_var(raw) # Never creates objects, so nothing in it can run.
	if d is not Dictionary or d.get("version") != VERSION:
		return null
	var t := Track.new()
	for key: String in SAVED:
		if typeof(d.get(key)) != typeof(t.get(key)):
			return null
		t.set(key, d[key])
	var n := t.points.size()
	if n < 50 or t.beat_times.size() < 2 or t.level < 0 or t.level >= LEVELS.size() or t.energy.size() != t.beat_times.size():
		return null
	for list: PackedFloat32Array in [t.times, t.headings, t.curves, t.lane_offsets, t.lane_halves]:
		if list.size() != n:
			return null
	for group: Array in [[t.corners, 4], [t.clips, 2], [t.tunnels, 2]]:
		for entry: Variant in group[0]:
			if entry is not Array or entry.size() != group[1] or not entry.all(func(v: Variant) -> bool: return v is float or v is int):
				return null
	for drop in t.drops:
		if drop < 0 or drop >= t.beat_times.size():
			return null
	return t if t.problems().is_empty() else null
