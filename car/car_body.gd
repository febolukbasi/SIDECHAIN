class_name CarBody
extends Node3D
## The coupe's looks, built in code: body, glass, lights, wheels, smoke and skid marks.
## Reads the parent Car and never changes how it drives.

const SKIDS := 1500

@export var paint := Color("d8572a")
## Smoke, skid marks and headlights. Off for ghosts.
var effects := true
var headlights := true

var car: Car
var _hubs: Array[Node3D] = []
var _rolls: Array[Node3D] = []
var _smoke: Array[GPUParticles3D] = []
var _skids: MultiMesh
var _skid_next := 0
var _skid_from: Array[Vector3] = [Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF]
var _tail: StandardMaterial3D
var _smoke_look: StandardMaterial3D


func _ready() -> void:
	car = get_parent()
	_build_shell()
	_build_wheels()
	_build_skids()


## Makes the whole car see-through, 0 solid to 1 invisible.
func fade(amount: float) -> void:
	for n in find_children("*", "GeometryInstance3D", true, false):
		n.transparency = amount
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A quick shiver after a crash.
func jolt() -> void:
	var t := create_tween()
	for i in 4:
		t.tween_property(self, "rotation:z", 0.05 * (1 if i % 2 else -1) * (1.0 - i / 4.0), 0.05)
	t.tween_property(self, "rotation:z", 0.0, 0.05)


static func material(color: Color, metallic := 0.0, roughness := 0.5, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	return m


func _add(mesh: Mesh, mat: Material, at := Vector3.ZERO, parent: Node3D = self) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	parent.add_child(node)
	return node


func _box(size: Vector3, mat: Material, at: Vector3, parent: Node3D = self) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _add(b, mat, at, parent)


## Skins rings of points into a closed shape: smooth front to back, creased around.
func _loft(rings: Array[PackedVector3Array]) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := rings[0].size()
	for i in rings.size() - 1:
		for j in n:
			st.set_smooth_group(j)
			var a := rings[i][j]
			var b := rings[i][(j + 1) % n]
			var c := rings[i + 1][(j + 1) % n]
			var d := rings[i + 1][j]
			for v: Vector3 in [a, b, c, a, c, d]:
				st.add_vertex(v)
	for cap: int in [0, rings.size() - 1]:
		st.set_smooth_group(n + cap)
		for j in range(1, n - 1):
			var tri := [rings[cap][0], rings[cap][j + 1], rings[cap][j]]
			if cap > 0:
				tri.reverse()
			for v: Vector3 in tri:
				st.add_vertex(v)
	st.generate_normals()
	return st.commit()


func _build_shell() -> void:
	var coat := material(paint, 0.55, 0.28)
	coat.clearcoat_enabled = true
	coat.clearcoat_roughness = 0.08
	var dark := material(Color("15171a"), 0.1, 0.6)
	var glass := material(Color("0c1116"), 0.6, 0.06)

	# z, half width, bottom, top
	var body: Array[PackedVector3Array] = []
	for s: Array in [[-2.08, 0.6, 0.3, 0.52], [-2.0, 0.76, 0.22, 0.6], [-1.75, 0.84, 0.2, 0.68], [-1.2, 0.87, 0.18, 0.78],
			[-0.6, 0.86, 0.18, 0.84], [0.3, 0.85, 0.18, 0.86], [1.0, 0.88, 0.18, 0.9], [1.6, 0.88, 0.2, 0.93],
			[1.95, 0.82, 0.26, 0.91], [2.05, 0.72, 0.34, 0.84]]:
		var w: float = s[1]
		var low: float = s[2]
		var top: float = s[3]
		var mid := lerpf(low, top, 0.55)
		body.append(PackedVector3Array([
			Vector3(-w * 0.92, low, s[0]), Vector3(-w, mid, s[0]), Vector3(-w * 0.9, top - 0.03, s[0]), Vector3(-w * 0.5, top + 0.015, s[0]),
			Vector3(w * 0.5, top + 0.015, s[0]), Vector3(w * 0.9, top - 0.03, s[0]), Vector3(w, mid, s[0]), Vector3(w * 0.92, low, s[0])]))
	_add(_loft(body), coat)

	# z, half width at the base, half width at the top, top height
	for part in 2:
		var cabin: Array[PackedVector3Array] = []
		var stations := [[-0.72, 0.66, 0.64, 0.84], [-0.05, 0.74, 0.56, 1.2], [0.3, 0.75, 0.56, 1.25], [0.75, 0.74, 0.55, 1.22], [1.55, 0.66, 0.6, 0.93]]
		if part == 1:
			stations = [[-0.08, 0.57, 0.53, 1.2], [0.3, 0.57, 0.53, 1.26], [0.78, 0.56, 0.52, 1.225]]
		for s: Array in stations:
			var base: float = 0.8 if part == 0 else s[3] - 0.03
			cabin.append(PackedVector3Array([Vector3(-s[1], base, s[0]), Vector3(-s[2], s[3], s[0]), Vector3(s[2], s[3], s[0]), Vector3(s[1], base, s[0])]))
		_add(_loft(cabin), glass if part == 0 else coat)

	_box(Vector3(1.56, 0.05, 0.3), dark, Vector3(0, 0.2, -1.97))
	_box(Vector3(1.5, 0.16, 0.2), dark, Vector3(0, 0.33, 1.97))
	_box(Vector3(1.0, 0.13, 0.1), dark, Vector3(0, 0.38, -2.04))
	_box(Vector3(1.5, 0.03, 0.26), dark, Vector3(0, 1.13, 1.88))
	for side: float in [-1.0, 1.0]:
		_box(Vector3(0.03, 0.2, 0.14), dark, Vector3(side * 0.55, 1.03, 1.86))
		_box(Vector3(0.09, 0.07, 2.0), dark, Vector3(side * 0.84, 0.2, 0.0))
		_box(Vector3(0.14, 0.09, 0.12), coat, Vector3(side * 0.86, 0.92, -0.4))
		_box(Vector3(0.36, 0.05, 0.08), material(Color("fff1d6"), 0, 0.3, 4), Vector3(side * 0.5, 0.55, -2.05)).rotation.y = -side * 0.22
		var pipe := CylinderMesh.new()
		pipe.top_radius = 0.045
		pipe.bottom_radius = 0.045
		pipe.height = 0.16
		_add(pipe, material(Color("9a9a9a"), 1, 0.3), Vector3(side * 0.42, 0.28, 2.06)).rotation.x = PI / 2
		if not effects or not headlights:
			continue
		var lamp := SpotLight3D.new()
		lamp.position = Vector3(side * 0.5, 0.55, -2.1)
		lamp.rotation.x = -0.06
		lamp.light_color = Color("ffe9c4")
		lamp.light_energy = 3.0
		lamp.spot_range = 35.0
		lamp.spot_angle = 32.0
		add_child(lamp)
	_tail = material(Color("ff2413"), 0, 0.3, 1.2)
	_box(Vector3(1.3, 0.05, 0.05), _tail, Vector3(0, 0.72, 2.03))
	for w in car.wheels:
		_add(_arch(), coat, Vector3(signf(w.local.x) * 0.83, w.local.y, w.local.z))
		var well := CylinderMesh.new()
		well.top_radius = 0.37
		well.bottom_radius = 0.37
		well.height = 0.3
		_add(well, material(Color("08090a"), 0, 1), Vector3(signf(w.local.x) * 0.735, w.local.y + 0.01, w.local.z)).rotation.z = PI / 2


## Half-round wheel arch flare.
func _arch() -> ArrayMesh:
	var rings: Array[PackedVector3Array] = []
	for i in 13:
		var a := lerpf(-0.1, PI + 0.1, i / 12.0)
		var out := Vector3(0, sin(a), cos(a))
		rings.append(PackedVector3Array([out * 0.36 + Vector3(-0.1, 0, 0), out * 0.36 + Vector3(0.1, 0, 0), out * 0.4 + Vector3(0.1, 0, 0),
			out * 0.47 + Vector3(0.03, 0, 0), out * 0.47 + Vector3(-0.03, 0, 0), out * 0.4 + Vector3(-0.1, 0, 0)]))
	var mesh := _loft(rings)
	return mesh


func _build_wheels() -> void:
	var rubber := material(Color("101010"), 0, 0.9)
	var metal := material(Color("c9ccd1"), 0.9, 0.3)
	for w in car.wheels:
		var hub := Node3D.new()
		var roll := Node3D.new()
		hub.add_child(roll)
		add_child(hub)
		_hubs.append(hub)
		_rolls.append(roll)
		var side := signf(w.local.x)
		for c: Array in [[CarSpec.WHEEL_RADIUS, 0.23, rubber, 0.0], [0.235, 0.235, material(Color("1d1f22"), 0.5, 0.5), 0.0]]:
			var m := CylinderMesh.new()
			m.top_radius = c[0]
			m.bottom_radius = c[0]
			m.height = c[1]
			_add(m, c[2], Vector3.ZERO, roll).rotation.z = PI / 2
		for i in 5:
			var spoke := Node3D.new()
			spoke.rotation.x = TAU * i / 5
			roll.add_child(spoke)
			_box(Vector3(0.025, 0.21, 0.055), metal, Vector3(side * 0.118, 0.12, 0), spoke)
		var rim := TorusMesh.new()
		rim.inner_radius = 0.215
		rim.outer_radius = 0.245
		_add(rim, metal, Vector3(side * 0.112, 0, 0), roll).rotation.z = PI / 2
		if effects:
			_smoke.append(_build_smoke())


func _build_smoke() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 90
	p.lifetime = 1.8
	p.local_coords = false
	p.amount_ratio = 0.0
	p.visibility_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 20, 80))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.18
	m.direction = Vector3.UP
	m.spread = 70.0
	m.initial_velocity_min = 0.4
	m.initial_velocity_max = 1.6
	m.gravity = Vector3(0.3, 0.5, 0)
	m.damping_min = 0.6
	m.damping_max = 1.2
	m.angle_max = 360.0
	m.scale_min = 0.7
	m.scale_max = 1.3
	var grow := Curve.new()
	grow.max_value = 4.0
	grow.add_point(Vector2(0, 0.5))
	grow.add_point(Vector2(1, 3.6))
	m.scale_curve = CurveTexture.new()
	m.scale_curve.curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.34))
	fade.set_color(1, Color(1, 1, 1, 0))
	m.color_ramp = GradientTexture1D.new()
	m.color_ramp.gradient = fade
	p.process_material = m
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.gradient = Gradient.new()
	soft.gradient.set_color(0, Color.WHITE)
	soft.gradient.set_color(1, Color(1, 1, 1, 0))
	var quad := QuadMesh.new()
	quad.size = Vector2(0.9, 0.9)
	if _smoke_look: # All four wheels share one look.
		quad.material = _smoke_look
		p.draw_pass_1 = quad
		add_child(p)
		return p
	var look := StandardMaterial3D.new()
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.vertex_color_use_as_albedo = true
	look.albedo_texture = soft
	look.albedo_color = Color("e6e0da")
	_smoke_look = look
	look.proximity_fade_enabled = true
	look.proximity_fade_distance = 0.6
	quad.material = look
	p.draw_pass_1 = quad
	add_child(p)
	return p


## Tints the smoke, for example with the song's color as a combo grows.
func set_smoke_color(color: Color) -> void:
	_smoke_look.albedo_color = color


func _build_skids() -> void:
	_skids = MultiMesh.new()
	_skids.transform_format = MultiMesh.TRANSFORM_3D
	_skids.use_colors = true
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	_skids.mesh = quad
	_skids.instance_count = SKIDS
	for i in SKIDS:
		_skids.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -100, 0)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = _skids
	node.top_level = true
	node.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	node.custom_aabb = AABB(Vector3.ONE * -5000, Vector3.ONE * 10000)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := material(Color(0.02, 0.02, 0.02), 0, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	node.material_override = mat
	add_child(node)


func _physics_process(dt: float) -> void:
	_tail.emission_energy_multiplier = 6.0 if car.brake > 0.05 and car.gear > 0 else 1.2
	for i in 4:
		var w := car.wheels[i]
		var hz := car.spec.spring_hz_front if w.front else car.spec.spring_hz_rear
		_hubs[i].position = w.local + Vector3.UP * (w.compression - 9.81 / pow(TAU * hz, 2))
		_hubs[i].rotation.y = -w.steer
		_rolls[i].rotation.x = wrapf(_rolls[i].rotation.x - w.spin * dt, -PI, PI)
		if not effects:
			continue
		var rub := Vector2(w.spin * CarSpec.WHEEL_RADIUS - w.v_forward, w.v_right).length()
		var amount := clampf((w.slip - 1.3) * 0.5, 0, 1) * clampf((rub - 2.0) / 7.0, 0, 1) if w.grounded else 0.0
		_smoke[i].amount_ratio = amount
		_smoke[i].emitting = amount > 0.02
		if amount > 0.02:
			_smoke[i].global_position = w.point + Vector3.UP * 0.12
		_mark(i, w, amount)


func _mark(i: int, w: Car.Wheel, amount: float) -> void:
	if amount <= 0.02:
		_skid_from[i] = Vector3.INF
		return
	var here := w.point + w.normal * 0.012
	var from := _skid_from[i]
	if not from.is_finite() or from.distance_to(here) > 3.0:
		_skid_from[i] = here
		return
	var along := here - from
	if along.length() < 0.35:
		return
	var side := along.normalized().cross(w.normal) * 0.2
	_skids.set_instance_transform(_skid_next, Transform3D(Basis(side, w.normal, -along), (from + here) * 0.5))
	_skids.set_instance_color(_skid_next, Color(1, 1, 1, 0.25 + amount * 0.5))
	_skid_next = (_skid_next + 1) % SKIDS
	_skid_from[i] = here
