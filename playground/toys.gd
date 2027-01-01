class_name Toys
## Everything you can place in the playground, built from simple shapes.
## A placed toy is saved as [kind, x, z, turn in degrees].

const KINDS := ["Ramp", "Big ramp", "Loop", "Cone", "Cone row", "Box stack", "Bowl", "Moving platform", "Wet patch", "Ball", "Bowling pins", "Wall", "Sumo ring", "Goal"]
const LIMIT := 150
const RING := 20.0
const RING_HIGH := 2.6


## A saved layout, with anything odd removed.
static func clean(data: Variant) -> Array:
	var out := []
	if data is Array:
		for t: Variant in data.slice(0, LIMIT):
			if t is Array and t.size() == 4 and t[0] is String and t[0] in KINDS and t.slice(1).all(func(v: Variant) -> bool: return (v is float or v is int) and is_finite(v) and absf(v) < 2000.0):
				out.append([t[0], float(t[1]), float(t[2]), float(t[3])])
	return out


static func make(kind: String) -> Node3D:
	var root := Node3D.new()
	match kind:
		"Ramp":
			_wedge(root, 7, 9, 1.6)
		"Big ramp":
			_wedge(root, 9, 18, 4.5)
		"Loop":
			_loop(root)
		"Cone":
			_cone(root, Vector3.ZERO)
		"Cone row":
			for i in 7:
				_cone(root, Vector3(0, 0, (i - 3) * 9.0))
		"Box stack":
			for y in 4:
				for x in 4 - y:
					_loose(root, BoxMesh.new(), BoxShape3D.new(), Vector3(x * 1.25 - (3 - y) * 0.625, 0.56 + y * 1.12, 0), 12.0, Color("c99a5c"), Vector3.ONE * 1.1)
		"Bowl":
			_bowl(root)
		"Moving platform":
			var p := Platform.new()
			root.add_child(p)
		"Wet patch":
			var m := MeshInstance3D.new()
			var disc := CylinderMesh.new()
			disc.top_radius = 9
			disc.bottom_radius = 9
			disc.height = 0.02
			m.mesh = disc
			m.position.y = 0.02
			m.material_override = CarBody.material(Color("2a3540"), 0.2, 0.05)
			root.add_child(m)
			root.set_meta("wet", 9.0)
		"Ball":
			var ball := _loose(root, SphereMesh.new(), SphereShape3D.new(), Vector3(0, 2.2, 0), 60.0, Color("f0ece2"), Vector3.ONE * 3.6)
			ball.add_to_group("balls")
			ball.linear_damp = 0.08
			ball.angular_damp = 0.4
			ball.physics_material_override.bounce = 0.6
		"Bowling pins":
			for row in 4:
				for i in row + 1:
					pin(root, Vector3((i - row / 2.0) * 1.7, 0, -row * 1.5))
		"Wall":
			_solid(root, Scenery.box(Vector3(10, 1.4, 0.8)), Vector3(0, 0.7, 0), Color("d8d2c6"), 2)
		"Sumo ring":
			_ring(root)
		"Goal":
			for x: float in [-7.0, 7.0]:
				_solid(root, Scenery.box(Vector3(0.5, 5, 0.5)), Vector3(x, 2.5, 0), Color("f3eee6"), 2)
			_solid(root, Scenery.box(Vector3(14.5, 0.5, 0.5)), Vector3(0, 5.2, 0), Color("f3eee6"), 2)
			_solid(root, Scenery.box(Vector3(14, 5, 0.3)), Vector3(0, 2.5, 5), Color(0.8, 0.8, 0.75), 2)
	return root


static func _solid(root: Node3D, mesh: Mesh, at: Vector3, color: Color, layer := 1, shape: Shape3D = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.position = at
	var m := MeshInstance3D.new()
	m.mesh = mesh
	var mat := CarBody.material(color, 0, 0.8)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.material_override = mat
	body.add_child(m)
	var c := CollisionShape3D.new()
	c.shape = shape if shape else mesh.create_trimesh_shape()
	if c.shape is ConcavePolygonShape3D:
		c.shape.backface_collision = true
	body.add_child(c)
	root.add_child(body)
	return body


static func _loose(root: Node3D, mesh: Mesh, shape: Shape3D, at: Vector3, weight: float, color: Color, size: Vector3) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.mass = weight
	b.position = at
	b.collision_layer = 2
	b.collision_mask = 3
	b.physics_material_override = PhysicsMaterial.new()
	b.physics_material_override.friction = 0.7
	if mesh is BoxMesh:
		mesh.size = size
		shape.size = size
	else:
		mesh.radius = size.x / 2
		mesh.height = size.x
		shape.radius = size.x / 2
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = CarBody.material(color, 0, 0.6)
	b.add_child(m)
	var c := CollisionShape3D.new()
	c.shape = shape
	b.add_child(c)
	root.add_child(b)
	return b


static func _cone(root: Node3D, at: Vector3) -> void:
	var b := RigidBody3D.new()
	b.mass = 3
	b.position = at
	b.collision_layer = 2
	b.collision_mask = 3
	b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	b.center_of_mass = Vector3(0, 0.12, 0)
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.03
	mesh.bottom_radius = 0.2
	mesh.height = 0.66
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position.y = 0.33
	m.material_override = CarBody.material(Color("ff6a2b"), 0, 0.7)
	b.add_child(m)
	var c := CollisionShape3D.new()
	c.shape = CylinderShape3D.new()
	c.shape.radius = 0.2
	c.shape.height = 0.64
	c.position.y = 0.32
	b.add_child(c)
	root.add_child(b)


static func pin(root: Node3D, at: Vector3) -> void:
	var b := RigidBody3D.new()
	b.mass = 9
	b.position = at
	b.collision_layer = 2
	b.collision_mask = 3
	b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	b.center_of_mass = Vector3(0, 0.8, 0)
	for part: Array in [[0.3, 0.42, 1.0, 0.5, "f3eee6"], [0.16, 0.3, 0.7, 1.35, "f3eee6"], [0.19, 0.19, 0.16, 1.6, "d8402a"], [0.1, 0.2, 0.5, 1.95, "f3eee6"]]:
		var mesh := CylinderMesh.new()
		mesh.top_radius = part[0]
		mesh.bottom_radius = part[1]
		mesh.height = part[2]
		mesh.radial_segments = 14
		mesh.rings = 0
		var m := MeshInstance3D.new()
		m.mesh = mesh
		m.position.y = part[3]
		m.material_override = CarBody.material(Color(part[4]), 0, 0.4)
		b.add_child(m)
	var c := CollisionShape3D.new()
	c.shape = CylinderShape3D.new()
	c.shape.radius = 0.38
	c.shape.height = 2.2
	c.position.y = 1.1
	b.add_child(c)
	b.add_to_group("pins")
	root.add_child(b)


static func _strip(rows: Array) -> ArrayMesh:
	# rows: arrays of points, each the same length.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w: int = rows[0].size()
	for r: Array in rows:
		for p: Vector3 in r:
			st.add_vertex(p)
	for i in rows.size() - 1:
		for j in w - 1:
			var v := i * w + j
			for k: int in [v, v + 1, v + w, v + 1, v + w + 1, v + w]:
				st.add_index(k)
	st.generate_normals()
	return st.commit()


## Curved up from flat, so the nose doesn't dig in. Drive toward -Z.
static func _wedge(root: Node3D, wide: float, long: float, high: float) -> void:
	var rows := []
	for i in 13:
		var t := i / 12.0
		var y := high * t * t
		rows.append([Vector3(-wide / 2, 0, long * (0.5 - t)), Vector3(-wide / 2, y, long * (0.5 - t)), Vector3(wide / 2, y, long * (0.5 - t)), Vector3(wide / 2, 0, long * (0.5 - t))])
	_solid(root, _strip(rows), Vector3.ZERO, Color("e08a4a"))


## A full loop that leans one lane over so the exit misses the entrance. Needs about 80 km/h.
static func _loop(root: Node3D) -> void:
	const R := 8.0
	const WIDE := 7.0
	var rows := []
	var left := []
	var right := []
	for i in 65:
		var t := i / 64.0
		var a := t * TAU
		var x := lerpf(-3.9, 3.9, smoothstep(0.1, 0.9, t))
		var p := Vector3(x, R - R * cos(a), -R * sin(a))
		var up := Vector3(0, cos(a), sin(a))
		rows.append([p + Vector3(-WIDE / 2, 0, 0), p + Vector3(WIDE / 2, 0, 0)])
		left.append([p + Vector3(-WIDE / 2, 0, 0), p + Vector3(-WIDE / 2, 0, 0) + up * 0.9])
		right.append([p + Vector3(WIDE / 2, 0, 0), p + Vector3(WIDE / 2, 0, 0) + up * 0.9])
	_solid(root, _strip(rows), Vector3(0, 0.03, 0), Color("e3b04b"))
	_solid(root, _strip(left), Vector3(0, 0.03, 0), Color("3c4650"), 2)
	_solid(root, _strip(right), Vector3(0, 0.03, 0), Color("3c4650"), 2)


static func _turned(profile: Array) -> ArrayMesh:
	var rows := []
	for i in 49:
		var a := TAU * i / 48
		rows.append(profile.map(func(p: Array) -> Vector3: return Vector3(cos(a) * p[0], p[1], sin(a) * p[0])))
	return _strip(rows)


static func _bowl(root: Node3D) -> void:
	_solid(root, _turned([[36, 0], [32, 0.9], [27, 3.6], [24, 4.4], [22, 4.4], [18, 2.2], [13, 0.7], [7, 0.1], [0.01, 0.04]]), Vector3.ZERO, Color("9db0b5"))


static func _ring(root: Node3D) -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = RING
	disc.bottom_radius = RING + 0.5
	disc.height = RING_HIGH
	disc.radial_segments = 48
	_solid(root, disc, Vector3(0, RING_HIGH / 2, 0), Color("c9bfae"))


## Glides back and forth, carrying whatever drives onto it.
class Platform extends AnimatableBody3D:
	var _time := 0.0

	func _ready() -> void:
		var m := MeshInstance3D.new()
		m.mesh = Scenery.box(Vector3(8, 0.5, 10))
		m.material_override = CarBody.material(Color("7fc0b0"), 0.1, 0.5)
		add_child(m)
		var c := CollisionShape3D.new()
		c.shape = BoxShape3D.new()
		c.shape.size = Vector3(8, 0.5, 10)
		add_child(c)

	func _physics_process(dt: float) -> void:
		_time += dt
		position = Vector3(0, 0.3 + 2.2 * (0.5 - 0.5 * cos(_time * 0.7)), -14.0 * (0.5 - 0.5 * cos(_time * 0.35)))
