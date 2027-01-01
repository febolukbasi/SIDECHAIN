class_name CityMap
extends RefCounted
## Halcyon's layout: a road network, the land under it, and which district is where.
## Pure data with no scene, so traffic, AI, the minimap and tests can all use it.

class Edge:
	var a := 0
	var b := 0
	var width := 12.0
	var kind := "street" ## avenue, street, lane, highway, hill
	var points := PackedVector3Array() ## Every few meters from node a to node b.
	var along := PackedFloat32Array() ## Distance at each point.
	var length := 0.0
	var tunnel := Vector2(-1, -1) ## Covered stretch, as distances.

	func measure() -> void:
		along.resize(points.size())
		length = 0.0
		for i in range(1, points.size()):
			length += points[i - 1].distance_to(points[i])
			along[i] = length

	## Position and direction at a distance from node a.
	func at(distance: float) -> Array:
		var i := clampi(along.bsearch(distance) - 1, 0, points.size() - 2)
		var t := clampf((distance - along[i]) / maxf(along[i + 1] - along[i], 0.001), 0, 1)
		return [points[i].lerp(points[i + 1], t), (points[i + 1] - points[i]).normalized()]

	func speed() -> float:
		return {avenue = 14.0, street = 12.0, lane = 8.0, highway = 25.0, hill = 11.0}[kind]


const DISTRICTS := {
	downtown = {name = "Downtown", center = Vector2(0, 0), song = "concrete_bloom"},
	oldtown = {name = "Old Town", center = Vector2(-620, 60), song = "loose_bolts"},
	hillside = {name = "Hillside", center = Vector2(0, -660), song = "slow_weather"},
	harbor = {name = "Harbor", center = Vector2(760, 840), song = "redline_ritual"},
	highway = {name = "Ring Road", center = Vector2(1200, -100), song = "undertow"},
	raceway = {name = "Halcyon Raceway", center = Vector2(1900, -250), song = "last_train_to_halcyon"},
	airfield = {name = "Airfield", center = Vector2(-1950, 0), song = "last_train_to_halcyon"},
}
const BLOCK := 120.0
const HARBOR := Rect2(540, 700, 460, 250) ## The open concrete apron.
const RUNWAY := Rect2(-2110, -480, 320, 960)
const LAND := Rect2(-2450, -1350, 5100, 2450)
const COAST := 965.0
const SUMMIT := 92.0

var nodes := PackedVector3Array()
var edges: Array[Edge] = []
var links := [] ## For each node: indices of its edges.
var signals := {} ## Node index -> phase offset in seconds.
var antennas: Array[Vector3] = [] ## Pirate radio masts to find.
var scenic: Array[Vector3] = []


func _init() -> void:
	_downtown()
	_ring()
	_old_town()
	_hill()
	_outskirts()
	for n in nodes.size():
		if links[n].size() >= 4 and absf(nodes[n].x) <= 240 and absf(nodes[n].z) <= 240:
			signals[n] = fposmod(nodes[n].x + nodes[n].z, 240.0) / 240.0 * 24.0
	antennas = [Vector3(185, 0, -62), Vector3(-700, 0, 205), Vector3(36, 0, -742), Vector3(960, 0, 925), Vector3(-1180, 0, -420), Vector3(1260, 0, 330)]
	scenic = [Vector3(10, 0, -716), Vector3(300, 0, 905), Vector3(560, 0, 930), Vector3(-1260, 0, -60)]


func _node(x: float, z: float) -> int:
	nodes.append(Vector3(x, 0, z))
	links.append([])
	return nodes.size() - 1


func _join(a: int, b: int, width: float, kind: String, between := []) -> Edge:
	var e := Edge.new()
	e.a = a
	e.b = b
	e.width = width
	e.kind = kind
	var through: Array[Vector2] = [Vector2(nodes[a].x, nodes[a].z)]
	for p: Vector2 in between:
		through.append(p)
	through.append(Vector2(nodes[b].x, nodes[b].z))
	# A smooth curve through the given places.
	for i in through.size() - 1:
		var p0 := through[maxi(i - 1, 0)]
		var p1 := through[i]
		var p2 := through[i + 1]
		var p3 := through[mini(i + 2, through.size() - 1)]
		var steps := maxi(int(p1.distance_to(p2) / 6.0), 1)
		for s in steps:
			var q := p1.cubic_interpolate(p2, p0, p3, s / float(steps)) if through.size() > 2 else p1.lerp(p2, s / float(steps))
			e.points.append(Vector3(q.x, 0.0, q.y))
	e.points.append(nodes[b])
	e.measure()
	edges.append(e)
	links[a].append(edges.size() - 1)
	links[b].append(edges.size() - 1)
	return e


## Natural height of the land, before roads are cut into it.
static func ground(x: float, z: float) -> float:
	var hill := (SUMMIT + 8.0) * exp(-(pow(x / 380.0, 2) + pow((z + 700.0) / 215.0, 2)))
	var far := 85.0 * smoothstep(-1120.0, -1330.0, z) * (0.6 + 0.4 * sin(x * 0.006))
	var shore := -9.0 * smoothstep(COAST - 8.0, COAST + 30.0, z)
	return (hill if hill > 1.0 else hill * hill) + far + shore


func _downtown() -> void:
	for z in range(-2, 3):
		for x in range(-2, 3):
			_node(x * BLOCK, z * BLOCK)
	for z in 5:
		for x in 5:
			var n := z * 5 + x
			if x < 4:
				_join(n, n + 1, 20.0 if z == 2 else 13.0, "avenue" if z == 2 else "street")
			if z < 4:
				_join(n, n + 5, 20.0 if x == 2 else 13.0, "avenue" if x == 2 else "street")


var _ring_nodes: Array[int] = []

func _ring() -> void:
	# Nodes sit where other roads meet the ring.
	for angle: float in [0.0, 35.0, 58.0, 90.0, 125.0, 180.0, 235.0, 296.0, 322.0]:
		var p := _ring_at(angle)
		_ring_nodes.append(_node(p.x, p.y))
	var angles := [0.0, 35.0, 58.0, 90.0, 125.0, 180.0, 235.0, 296.0, 322.0, 360.0]
	for i in 9:
		var between := []
		var a: float = angles[i] + 6.0
		while a < angles[i + 1] - 4.0:
			between.append(_ring_at(a))
			a += 6.0
		var e := _join(_ring_nodes[i], _ring_nodes[(i + 1) % 9], 22.0, "highway", between)
		# The north side runs under the hill.
		for k in e.points.size():
			if ground(e.points[k].x, e.points[k].z) > 11.0 and e.length - e.along[k] > 60.0:
				e.tunnel = Vector2(e.along[k] if e.tunnel.x < 0 else e.tunnel.x, e.along[k])
		if e.tunnel.y - e.tunnel.x < 120.0:
			e.tunnel = Vector2(-1, -1)


## 0 degrees is east, 90 south, 180 west, 270 north.
static func _ring_at(degrees: float) -> Vector2:
	var a := deg_to_rad(degrees)
	var wave := 1.0 + 0.05 * sin(a * 3.0 + 1.0)
	return Vector2(cos(a) * 1230.0 * wave, sin(a) * 780.0 * wave - 110.0)


func _old_town() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var first := nodes.size()
	for z in 6:
		for x in 6:
			_node(-790 + x * 66 + rng.randf_range(-13, 13), -130 + z * 70 + rng.randf_range(-13, 13))
	for z in 6:
		for x in 6:
			var n := first + z * 6 + x
			# A few missing links make it a maze, but the outer streets always connect.
			if x < 5 and (z == 0 or z == 5 or z == 3 or rng.randf() < 0.78):
				_join(n, n + 1, 8.0, "lane")
			if z < 5 and (x == 0 or x == 5 or rng.randf() < 0.72):
				_join(n, n + 6, 8.0, "lane")
	_join(first + 3 * 6 + 5, 10, 13.0, "street", [Vector2(-360, 30)])
	_join(first + 5, 0, 11.0, "street", [Vector2(-370, -190)])
	_join(first + 35, 20, 11.0, "street", [Vector2(-360, 245)])
	_join(first + 18, _ring_nodes[5], 12.0, "street", [Vector2(-960, 40)])
	_join(first + 30, _ring_nodes[4], 12.0, "street", [Vector2(-800, 380)])


func _hill() -> void:
	var top := _node(0, -700)
	nodes[top].y = SUMMIT
	var up := _join(2, top, 9.5, "hill", [Vector2(10, -300), Vector2(70, -372), Vector2(185, -420), Vector2(238, -458), Vector2(170, -492), Vector2(20, -492), Vector2(-130, -500),
		Vector2(-205, -538), Vector2(-140, -576), Vector2(0, -572), Vector2(100, -586), Vector2(150, -622), Vector2(96, -656), Vector2(40, -672)])
	var down := _join(top, _ring_nodes[7], 9.5, "hill", [Vector2(-60, -712), Vector2(-170, -722), Vector2(-250, -760), Vector2(-190, -802), Vector2(-60, -806), Vector2(60, -818), Vector2(190, -806), Vector2(310, -772), Vector2(420, -776)])
	# One steady grade each way; the land is cut to fit the road.
	for e: Edge in [up, down]:
		for i in e.points.size():
			var t := e.along[i] / e.length
			e.points[i].y = SUMMIT * (_ease(t) if e == up else 1.0 - _ease(t))
		e.measure()


## Flat at both ends, steady in between.
static func _ease(t: float) -> float:
	const SOFT := 0.08
	var slope := 1.0 / (1.0 - SOFT)
	if t < SOFT:
		return t * t / (2 * SOFT) * slope
	if t > 1.0 - SOFT:
		return 1.0 - (1.0 - t) * (1.0 - t) / (2 * SOFT) * slope
	return (t - SOFT / 2) * slope


func _outskirts() -> void:
	# Spokes from downtown to the ring.
	_join(14, _ring_nodes[0], 16.0, "avenue", [Vector2(520, 10), Vector2(850, -60)])
	_join(22, _ring_nodes[3], 16.0, "avenue", [Vector2(10, 440)])
	_join(4, _ring_nodes[8], 12.0, "street", [Vector2(420, -330), Vector2(620, -470)])
	_join(24, _ring_nodes[1], 12.0, "street", [Vector2(480, 290)])
	_join(0, _ring_nodes[6], 12.0, "street", [Vector2(-420, -360), Vector2(-560, -520)])
	# Harbor, raceway and airfield roads.
	var gate := _node(HARBOR.position.x + 60, HARBOR.position.y + 30)
	var quay := _node(HARBOR.end.x - 60, HARBOR.position.y + 40)
	_join(_ring_nodes[2], gate, 12.0, "street", [])
	_join(gate, quay, 12.0, "street", [Vector2(770, 745)])
	_join(quay, _ring_nodes[1], 12.0, "street", [Vector2(1010, 660), Vector2(1060, 560)])
	var race := _node(1560, -110)
	_join(_ring_nodes[0], race, 12.0, "street", [])
	var field := _node(-1790, 60)
	_join(_ring_nodes[5], field, 12.0, "street", [Vector2(-1480, -40)])


func edges_total() -> float:
	return edges.reduce(func(sum: float, e: Edge) -> float: return sum + e.length, 0.0)


static func district_at(x: float, z: float) -> String:
	if HARBOR.grow(60).has_point(Vector2(x, z)):
		return "harbor"
	if x > 1480:
		return "raceway"
	if x < -1560:
		return "airfield"
	if absf(x) < 320 and z > -320 and z < 320:
		return "downtown"
	if x > -880 and x < -420 and z > -230 and z < 330:
		return "oldtown"
	if absf(x) < 420 and z < -320 and z > -960:
		return "hillside"
	return "highway"


## Signal for traffic heading in `direction` at a node: 0 go, 1 get ready to stop, 2 stop.
func light(node: int, direction: Vector3, time: float) -> int:
	if not signals.has(node):
		return 0
	var t := fposmod(time + signals[node] + (12.0 if absf(direction.x) > absf(direction.z) else 0.0), 24.0)
	return 0 if t < 9.0 else 1 if t < 11.0 else 2


## The nearest point on any road: [edge index, distance along it, meters away].
func nearest(x: float, z: float) -> Array:
	var best := [-1, 0.0, INF]
	for i in edges.size():
		var e := edges[i]
		for k in range(0, e.points.size(), 2):
			var d := Vector2(e.points[k].x - x, e.points[k].z - z).length()
			if d < best[2]:
				best = [i, e.along[k], d]
	return best


## Shortest way between two nodes, as node indices.
func route(from: int, to: int) -> Array:
	var cost := {from: 0.0}
	var came := {}
	var open := [from]
	while not open.is_empty():
		var n: int = open[0]
		for m: int in open:
			if cost[m] < cost[n]:
				n = m
		if n == to:
			break
		open.erase(n)
		for i: int in links[n]:
			var e := edges[i]
			var next := e.b if e.a == n else e.a
			var c: float = cost[n] + e.length / e.speed()
			if not cost.has(next) or c < cost[next]:
				cost[next] = c
				came[next] = n
				if next not in open:
					open.append(next)
	var path := [to]
	while path[0] != from:
		if not came.has(path[0]):
			return []
		path.push_front(came[path[0]])
	return path


## The road through a list of nodes, as one line.
func line(stops: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for s in stops.size() - 1:
		var way := route(stops[s], stops[s + 1])
		for i in way.size() - 1:
			var e := edge_between(way[i], way[i + 1])
			var pts := e.points.duplicate()
			if e.b == way[i]:
				pts.reverse()
			out.append_array(pts if out.is_empty() else pts.slice(1))
	return out


func nearest_node(p: Vector3) -> int:
	var best := 0
	for n in nodes.size():
		if Vector2(nodes[n].x - p.x, nodes[n].z - p.z).length() < Vector2(nodes[best].x - p.x, nodes[best].z - p.z).length():
			best = n
	return best


func edge_between(a: int, b: int) -> Edge:
	for i: int in links[a]:
		if edges[i].a == b or edges[i].b == b:
			return edges[i]
	return null
