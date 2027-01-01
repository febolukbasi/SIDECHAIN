class_name Traffic
extends Node3D
## Stillwater's self-driving cars. They follow lanes, obey signals, queue, and indicate.
## Cars live in a ring around the player; ones left behind move ahead out of sight.

const AMOUNTS := [0, 14, 32, 64] ## None, low, normal, rush hour.
const NEAR := 70.0
const FAR := 260.0

class Cab:
	var body: RigidBody3D
	var mesh: MeshInstance3D
	var edge := 0
	var forward := true ## From a to b.
	var lane := 0
	var d := 0.0
	var v := 0.0
	var next := -1
	var stunned := 0.0 ## Seconds left as loose wreckage after a hit.
	var turning := [] ## Curve through a junction: [from, control, to, length, progress].
	var long := 4.4
	var wait := 0.0

var city: City
var player: Car
var amount := 2
var time := 0.0
var cabs: Array[Cab] = []
var friends: Array[Node3D] = [] ## Other cars to stop for and keep company.
var follower := false ## Online guests only show what the host simulates.
var _looks := RandomNumberGenerator.new()
var _shown := [] ## Last two snapshots from the host: [time, data].
var _rng := RandomNumberGenerator.new()
var _meshes: Array[ArrayMesh] = []
var _look: ShaderMaterial
var _tick := 0


func _ready() -> void:
	_rng.seed = 77
	_looks.seed = 78
	_look = ShaderMaterial.new()
	_look.shader = preload("res://city/traffic_car.gdshader")
	for kind in 4:
		_meshes.append(_model(kind))
	set_amount(amount)


func set_amount(level: int) -> void:
	amount = clampi(level, 0, 3)
	while cabs.size() > AMOUNTS[amount]:
		cabs.pop_back().body.queue_free()
	while cabs.size() < AMOUNTS[amount]:
		_add()
	for c in cabs:
		if follower or not _place(c, 20.0):
			c.body.position = Vector3(0, -50, 0)


func _add() -> void:
	var c := Cab.new()
	var kind := _looks.randi_range(0, 3)
	c.long = [4.2, 3.6, 5.6, 4.4][kind]
	c.body = RigidBody3D.new()
	c.body.mass = 1300
	c.body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	c.body.freeze = true
	c.body.collision_layer = 2
	c.body.collision_mask = 3
	c.body.contact_monitor = true
	c.body.max_contacts_reported = 2
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1.8, 1.2, c.long)
	shape.position.y = 0.75
	c.body.add_child(shape)
	c.mesh = MeshInstance3D.new()
	c.mesh.mesh = _meshes[kind]
	c.mesh.material_override = _look
	var tint: Color = [Color("dfe4e6"), Color("dfe4e6"), Color("b9c4c9"), Color("8fa3a8"), Color("c98f5a"), Color("5f7f8f"), Color("a85a4a")][_looks.randi() % 7]
	c.mesh.set_instance_shader_parameter("paint", tint)
	c.body.add_child(c.mesh)
	add_child(c.body)
	cabs.append(c)


## Finds a free spot on a road between `closest` and FAR meters from the player.
func _place(c: Cab, closest := NEAR) -> bool:
	for attempt in 24:
		var i := _rng.randi() % city.map.edges.size()
		var e := city.map.edges[i]
		if e.length < 40.0:
			continue
		var d := _rng.randf_range(15.0, e.length - 15.0)
		var p: Vector3 = e.at(d)[0]
		var away := _from_players(p)
		if away < closest or away > FAR:
			continue
		if cabs.any(func(o: Cab) -> bool: return o != c and o.body.position.distance_to(p) < 16.0):
			continue
		c.edge = i
		c.forward = _rng.randf() < 0.5
		c.lane = _rng.randi() % _lanes(e)
		c.d = d
		c.v = e.speed() * 0.7
		c.turning = []
		c.stunned = 0.0
		c.next = -1
		c.body.freeze = true
		_pose(c, true)
		return true
	return false


func _from_players(p: Vector3) -> float:
	var away := p.distance_to(player.global_position)
	for f in friends:
		if is_instance_valid(f) and f.visible:
			away = minf(away, p.distance_to(f.global_position))
	return away


const STRIDE := 7

func snapshot() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for c in cabs:
		var p := c.body.global_position
		var blink: float = c.mesh.get_instance_shader_parameter("blink") if c.mesh.get_instance_shader_parameter("blink") != null else 0.0
		var brake: float = c.mesh.get_instance_shader_parameter("brake") if c.mesh.get_instance_shader_parameter("brake") != null else 0.0
		out.append_array([p.x, p.y, p.z, c.body.global_rotation.y, c.v, blink, brake])
	return out


func receive(at: float, data: PackedFloat32Array) -> void:
	if data.size() != cabs.size() * STRIDE:
		return
	for v in data:
		if not is_finite(v):
			return
	_shown.append([at, data])
	if _shown.size() > 4:
		_shown.pop_front()


func _show(now: float) -> void:
	if _shown.size() < 2:
		return
	var i := _shown.size() - 2
	while i > 0 and _shown[i][0] > now:
		i -= 1
	var a: PackedFloat32Array = _shown[i][1]
	var b: PackedFloat32Array = _shown[i + 1][1]
	if a.size() != b.size() or a.size() != cabs.size() * STRIDE:
		return
	var t := clampf((now - _shown[i][0]) / maxf(_shown[i + 1][0] - _shown[i][0], 0.01), 0, 1.5)
	for n in cabs.size():
		var k := n * STRIDE
		var from := Vector3(a[k], a[k + 1], a[k + 2])
		var to := Vector3(b[k], b[k + 1], b[k + 2])
		var far := from.distance_to(to) > 15.0
		cabs[n].body.global_transform = Transform3D(Basis(Vector3.UP, b[k + 3] if far else lerp_angle(a[k + 3], b[k + 3], t)), to if far else from.lerp(to, t))
		cabs[n].body.linear_velocity = -cabs[n].body.global_basis.z * b[k + 4]
		cabs[n].mesh.set_instance_shader_parameter("blink", b[k + 5])
		cabs[n].mesh.set_instance_shader_parameter("brake", b[k + 6])
		if far:
			cabs[n].body.reset_physics_interpolation()


func _lanes(e: CityMap.Edge) -> int:
	return 2 if e.width >= 18.0 else 1


func _offset(e: CityMap.Edge, lane: int) -> float:
	return e.width * (0.25 if _lanes(e) == 1 else 0.13 + 0.23 * lane)


## Where a cab should be: position and heading at distance c.d in its own direction.
func _spot(i: int, forward: bool, lane: int, d: float) -> Array:
	var e := city.map.edges[i]
	var at := e.at(d if forward else e.length - d)
	var ahead: Vector3 = at[1] if forward else -at[1]
	return [at[0] + ahead.cross(Vector3.UP).normalized() * _offset(e, lane), ahead]


func _pose(c: Cab, jump := false) -> void:
	var at: Array
	if c.turning.is_empty():
		at = _spot(c.edge, c.forward, c.lane, c.d)
	else:
		var t: float = clampf(c.turning[4] / c.turning[3], 0, 1)
		var p: Vector3 = (c.turning[0] as Vector3).bezier_interpolate(c.turning[1], c.turning[1], c.turning[2], t)
		var q: Vector3 = (c.turning[0] as Vector3).bezier_derivative(c.turning[1], c.turning[1], c.turning[2], t)
		at = [p, q.normalized() if q.length() > 0.01 else c.turning[5]]
	c.body.global_transform = Transform3D(Basis.looking_at(at[1]), at[0] + Vector3.UP * 0.03)
	c.body.linear_velocity = at[1] * c.v
	if jump:
		c.body.reset_physics_interpolation()


func _physics_process(dt: float) -> void:
	_tick += 1
	if follower:
		_show(Net.now() - 0.2)
		for i in cabs.size():
			cabs[i].stunned -= dt
			if cabs[i].stunned <= 0.0 and player.global_position.distance_to(cabs[i].body.global_position) < 4.5 and _touching(cabs[i]):
				cabs[i].stunned = 2.0
				Net.tell("knock", [i, player.linear_velocity])
		return
	for i in cabs.size():
		var c := cabs[i]
		if c.stunned > 0.0:
			c.stunned -= dt
			if c.stunned <= 0.0 and _from_players(c.body.global_position) < 40.0:
				c.stunned = 1.0 # Don't vanish while someone is looking at it.
			elif c.stunned <= 0.0:
				_place(c)
			continue
		if (_tick + i) % 30 == 0 and _from_players(c.body.global_position) > FAR + 40.0:
			_place(c)
		if player.global_position.distance_to(c.body.global_position) < 4.5 and _touching(c):
			knock(i, player.linear_velocity)
			continue
		_drive(c, dt)


func _touching(c: Cab) -> bool:
	var at := c.body.global_transform.affine_inverse() * player.global_position
	return absf(at.x) < 1.95 and absf(at.z) < c.long / 2 + 2.3 and (player.linear_velocity - c.body.linear_velocity).length() > 2.5


## A hit turns the cab into an ordinary loose object for a while.
func knock(i: int, push: Vector3) -> void:
	if i < 0 or i >= cabs.size() or cabs[i].stunned > 0.0 or not push.is_finite():
		return
	var c := cabs[i]
	c.stunned = 7.0
	c.body.freeze = false
	c.body.linear_velocity = c.body.linear_velocity.lerp(push.limit_length(80.0), 0.35)
	c.mesh.set_instance_shader_parameter("blink", 2.0)


func _drive(c: Cab, dt: float) -> void:
	var e := city.map.edges[c.edge]
	var want := e.speed()
	var to_end := e.length - c.d
	var node := e.b if c.forward else e.a
	var gap := city._node_size(node) + 4.5
	if c.turning.is_empty():
		if c.next < 0:
			_choose(c, node)
		# Slow for the junction; stop for a red light, or a yellow one there's still room for.
		if to_end < 45.0:
			want = minf(want, 6.0 + maxf(to_end - gap, 0.0) * 0.3)
			var heading: Vector3 = _spot(c.edge, c.forward, c.lane, c.d)[1]
			var light := city.map.light(node, heading, time)
			var room := to_end - gap - c.long / 2
			if (light == 2 or light == 1 and room > 8.0) and room > -1.0:
				want = minf(want, sqrt(maxf(room - 0.5, 0.0) * 5.0))
	else:
		want = 6.5
	# Keep a gap to whatever is ahead.
	var clear := _clear_ahead(c)
	want = minf(want, maxf(clear - 2.5, 0.0) * 0.9)
	if want < 0.3 and clear < 4.0:
		c.wait += dt
		if c.wait > 14.0 and _from_players(c.body.global_position) > 60.0:
			c.wait = 0.0
			_place(c) # Untangles a jam nobody can see.
			return
	else:
		c.wait = 0.0
	c.mesh.set_instance_shader_parameter("brake", 1.0 if want < c.v - 0.5 or c.v < 0.3 else 0.0)
	c.v = move_toward(c.v, want, (6.5 if want < c.v else 2.4) * dt)
	if not c.turning.is_empty():
		c.turning[4] += c.v * dt
		if c.turning[4] >= c.turning[3]:
			c.turning = []
			c.mesh.set_instance_shader_parameter("blink", 0.0)
	else:
		c.d += c.v * dt
		if c.d >= e.length - gap:
			_turn(c, node)
	_pose(c)


func _clear_ahead(c: Cab) -> float:
	var at := c.body.global_transform
	var nose := -at.basis.z
	var best := INF
	for o in cabs:
		if o != c:
			best = minf(best, _gap(at.origin, nose, c, o.body.global_position, o.long))
	best = minf(best, _gap(at.origin, nose, c, player.global_position, 4.4))
	for f in friends:
		if is_instance_valid(f) and f.visible:
			best = minf(best, _gap(at.origin, nose, c, f.global_position, 4.4))
	return best


func _gap(from: Vector3, nose: Vector3, c: Cab, to: Vector3, long: float) -> float:
	var d := to - from
	var ahead := d.dot(nose)
	if ahead < 0.5 or ahead > 32.0 or absf(d.y) > 3.0:
		return INF
	# The view narrows to the lane on straights, and widens a little through junctions.
	var side := absf(d.cross(nose).y)
	return ahead - (c.long + long) / 2 if side < (1.5 if c.turning.is_empty() else 2.0) else INF


func _choose(c: Cab, node: int) -> void:
	var ways: Array = city.map.links[node].filter(func(i: int) -> bool: return i != c.edge)
	c.next = ways[_rng.randi() % ways.size()] if not ways.is_empty() else c.edge
	var e := city.map.edges[c.next]
	var out: Vector3 = _spot(c.next, e.a == node, 0, 2.0)[1]
	var now: Vector3 = _spot(c.edge, c.forward, c.lane, city.map.edges[c.edge].length - 2.0)[1]
	var bend := now.cross(out).y
	c.mesh.set_instance_shader_parameter("blink", -1.0 if bend > 0.4 else 1.0 if bend < -0.4 else 0.0)


func _turn(c: Cab, node: int) -> void:
	var from := c.body.global_position - Vector3.UP * 0.03
	var ahead := -c.body.global_basis.z
	var e := city.map.edges[c.next]
	var forward := e.a == node
	c.edge = c.next
	c.forward = forward
	c.lane = mini(c.lane, _lanes(e) - 1)
	c.d = minf(city._node_size(node) + 3.0, e.length * 0.45)
	c.next = -1
	var to := _spot(c.edge, forward, c.lane, c.d)
	var away: Vector3 = to[0] - from
	# The corner of the turn is where the two lanes' lines cross.
	var bend := ahead.cross(to[1]).y
	var corner := from + away * 0.5
	if absf(bend) > 0.15:
		corner = from + ahead * clampf(away.cross(to[1]).y / bend, 1.0, away.length())
	c.turning = [from, corner, to[0], maxf(from.distance_to(corner) * 0.9 + corner.distance_to(to[0]) * 0.9, 1.0), 0.0, ahead]


## One merged low-detail car. Vertex color red says what each part is: paint, glass, rubber, lamp, tail, indicators.
func _model(kind: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var long: float = [4.2, 3.6, 5.6, 4.4][kind]
	var box := func(size: Vector3, at: Vector3, part: int, taper := 0.0) -> void:
		for face: Array in [[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD], [Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.BACK, Vector3.LEFT], [Vector3.BACK, Vector3.UP, Vector3.LEFT], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT]]:
			var corners := []
			for k: Array in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var v: Vector3 = (face[0] + face[1] * k[1] + face[2] * k[0]) * size * 0.5
				if v.y > 0:
					v.x *= 1.0 - taper
					v.z *= 1.0 - taper
				corners.append(v + at)
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.set_color(Color(part / 10.0, 0, 0))
				st.set_normal(face[0])
				st.add_vertex(corners[k])
	var tall: float = [0.55, 0.75, 1.35, 0.6][kind]
	box.call(Vector3(1.76, 0.5, long), Vector3(0, 0.52, 0), 0)
	box.call(Vector3(1.66, 0.14, long * 0.96), Vector3(0, 0.84, 0), 0)
	box.call(Vector3(1.58, tall, long * [0.55, 0.72, 0.86, 0.5][kind]), Vector3(0, 0.9 + tall / 2, [0.1, 0.1, 0.15, 0.2][kind]), 1, 0.14)
	box.call(Vector3(1.3, 0.04, long * [0.4, 0.55, 0.7, 0.36][kind]), Vector3(0, 0.92 + tall, [0.1, 0.1, 0.15, 0.2][kind]), 0)
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.32, 0.32]:
			box.call(Vector3(0.22, 0.62, 0.62), Vector3(side * 0.8, 0.31, z * long), 2)
		box.call(Vector3(0.4, 0.08, 0.06), Vector3(side * 0.6, 0.68, -long / 2 - 0.01), 3)
		box.call(Vector3(0.4, 0.08, 0.06), Vector3(side * 0.6, 0.7, long / 2 + 0.01), 4)
		for end: float in [-1.0, 1.0]:
			box.call(Vector3(0.1, 0.07, 0.07), Vector3(side * 0.85, 0.62, end * (long / 2 + 0.0)), 5 if side < 0 else 6)
	return st.commit()
