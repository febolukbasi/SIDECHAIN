class_name Circuit
extends RefCounted
## The raceway's line and land. Pure data, shared by the scene, AI, laps and tests.

const STEP := 4.0
const HALF := 6.5
const AREA := Rect2(-470, -330, 940, 660)
const CONTROL: Array[Vector2] = [
	Vector2(-60, 220), Vector2(120, 222), Vector2(270, 214), Vector2(352, 158), Vector2(330, 84), Vector2(236, 66), Vector2(176, 10), Vector2(232, -56),
	Vector2(334, -74), Vector2(372, -146), Vector2(312, -212), Vector2(196, -206), Vector2(112, -142), Vector2(28, -118), Vector2(-46, -176), Vector2(-146, -216),
	Vector2(-270, -200), Vector2(-322, -120), Vector2(-262, -50), Vector2(-152, -34), Vector2(-112, 36), Vector2(-176, 98), Vector2(-292, 90), Vector2(-356, 142), Vector2(-306, 208), Vector2(-196, 220)]

var points := PackedVector3Array()
var length := 0.0


func _init(reverse := false) -> void:
	var fine := PackedVector2Array()
	var n := CONTROL.size()
	for i in n:
		for k in 24:
			fine.append(CONTROL[i].cubic_interpolate(CONTROL[(i + 1) % n], CONTROL[posmod(i - 1, n)], CONTROL[(i + 2) % n], k / 24.0))
	# Even spacing makes laps, curvature and distance simple.
	var total := 0.0
	for i in fine.size():
		total += fine[i].distance_to(fine[(i + 1) % fine.size()])
	var count := int(total / STEP)
	var gap := total / count
	var gone := 0.0
	var next := 0.0
	for i in fine.size():
		var a := fine[i]
		var b := fine[(i + 1) % fine.size()]
		var d := a.distance_to(b)
		while next < gone + d and points.size() < count:
			var p := a.lerp(b, (next - gone) / d)
			points.append(Vector3(p.x, height(p.x, p.y), p.y))
			next += gap
		gone += d
	length = total
	if reverse:
		var first := points[0]
		points.reverse()
		points.resize(points.size() - 1)
		points.insert(0, first)


static func height(x: float, z: float) -> float:
	return 4.5 * sin(x * 0.011 + 0.6) * cos(z * 0.013) + 3.0 * sin(z * 0.017 + 1.0)


func side(i: int) -> Vector3:
	var n := points.size()
	return (points[(i + 1) % n] - points[posmod(i - 1, n)]).cross(Vector3.UP).normalized()


## Index of the nearest point, searching near a known one first.
func nearest(at: Vector3, near := -1) -> int:
	var n := points.size()
	var best := 0
	var close := INF
	for k in (41 if near >= 0 else n):
		var i := posmod(near - 20 + k, n) if near >= 0 else k
		var d := points[i].distance_squared_to(at)
		if d < close:
			close = d
			best = i
	return best


func place(i: int, across := 0.0) -> Transform3D:
	var n := points.size()
	i = posmod(i, n)
	var ahead := (points[(i + 1) % n] - points[posmod(i - 1, n)]).normalized()
	return Transform3D(Basis.looking_at(ahead), points[i] + side(i) * across + Vector3.UP * 0.4)
