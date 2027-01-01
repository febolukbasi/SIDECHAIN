class_name CarBody
extends Node3D
## A car's looks, built in code from its CarBuild: body, glass, lights, wheels, smoke, skid marks and damage.
## Reads the parent Car and never changes how it drives.

const SKIDS := 1500

## Smoke, skid marks and headlights. Off for ghosts.
var effects := true
var headlights := true

var car: Car
var build: CarBuild
## 0 to 1. Looks only; the car drives the same.
var damage := 0.0
var indicator := 0 ## -1 left, 1 right, 2 both.
var _hubs: Array[Node3D] = []
var _rolls: Array[Node3D] = []
var _smoke: Array[GPUParticles3D] = []
var _skids: MultiMesh
var _skid_next := 0
var _skid_from: Array[Vector3] = [Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF]
var _tail: StandardMaterial3D
var _blink: Array[StandardMaterial3D] = []
var _smoke_look: StandardMaterial3D
var _coat: ShaderMaterial
var _solid: Array[MeshInstance3D] = []
var _faded := 0.0
var _dents := PackedVector4Array()
## Parts that can come loose: [node, how it's attached (Transform3D), looseness].
var _loose := []
var _time := 0.0


func _ready() -> void:
	car = get_parent()
	build = car.build
	_dents.resize(6)
	_build_shell()
	_build_wheels()
	if effects:
		_build_skids()
	if not car.puppet:
		car.crashed.connect(hurt)


## Rebuilds after the build changed (garage).
func rebuild() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_hubs.clear()
	_rolls.clear()
	_smoke.clear()
	_solid.clear()
	_blink.clear()
	_loose.clear()
	_smoke_look = null
	build = car.build
	_build_shell()
	_build_wheels()
	if effects:
		_build_skids()


## Makes the whole car see-through, 0 solid to 1 invisible.
func fade(amount: float) -> void:
	if absf(amount - _faded) < 0.01:
		return
	_faded = amount
	for n in _solid:
		if is_instance_valid(n):
			n.transparency = amount
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if amount < 0.3 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Dents the side that was hit, scratches the paint and shakes parts loose.
func hurt(strength: float, push: Vector3) -> void:
	if not Settings.damage_looks or push.length() < 0.1 or Vector2(push.x, push.z).length() < absf(push.y):
		return # Hard landings are the suspension's problem.
	damage = minf(damage + strength * 0.018, 1.0)
	var from := -Vector3(push.x, 0, push.z).normalized()
	var ends := build.slices()
	var at := Vector3(from.x * 0.95, 0.55, clampf(from.z * 3.0, ends[0][0], ends[-1][0]))
	# Deepen a dent that's already there; otherwise use the shallowest slot.
	var slot := 0
	for i in _dents.size():
		if _dents[i].w > 0.0 and Vector3(_dents[i].x, _dents[i].y, _dents[i].z).distance_to(at) < 0.6:
			slot = i
			break
		if _dents[i].w < _dents[slot].w:
			slot = i
	_dents[slot] = Vector4(at.x, at.y, at.z, minf(_dents[slot].w + strength * 0.012, 0.24))
	for l: Array in _loose:
		if is_instance_valid(l[0]) and l[0].visible and l[0].position.distance_to(at) < 1.8:
			l[2] += strength * 0.05
			if l[2] > 1.4:
				_drop(l[0])
	_show_damage()


func repair() -> void:
	damage = 0.0
	_dents.fill(Vector4.ZERO)
	for l: Array in _loose:
		if is_instance_valid(l[0]):
			l[2] = 0.0
			l[0].visible = true
			l[0].transform = l[1]
	_show_damage()


func _show_damage() -> void:
	_coat.set_shader_parameter("dents", _dents)
	_coat.set_shader_parameter("wear", damage)


## A part falls off and tumbles away. Repairing brings it back.
func _drop(part: Node3D) -> void:
	part.visible = false
	var junk := RigidBody3D.new()
	junk.collision_layer = 2
	junk.collision_mask = 3
	junk.mass = 8.0
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1.2, 0.1, 0.25)
	junk.add_child(shape)
	var copy := part.duplicate()
	copy.visible = true
	copy.transform = Transform3D.IDENTITY
	junk.add_child(copy)
	car.get_parent().add_child(junk)
	junk.global_transform = part.global_transform
	junk.global_position += Vector3.UP * 0.4
	junk.linear_velocity = car.linear_velocity * 0.7 + Vector3.UP * 3.0
	junk.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	get_tree().create_timer(8.0, false).timeout.connect(junk.queue_free)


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
	_solid.append(node)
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


static func _cylinder(radius: float, length: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = length
	c.radial_segments = 20
	c.rings = 0
	return c


## Value of a slice column at a place along the car.
static func _at(list: Array, z: float, column: int) -> float:
	for i in list.size() - 1:
		if z <= list[i + 1][0]:
			return lerpf(list[i][column], list[i + 1][column], clampf((z - list[i][0]) / maxf(list[i + 1][0] - list[i][0], 0.001), 0, 1))
	return list[-1][column]


func _group(at := Vector3.ZERO) -> Node3D:
	var g := Node3D.new()
	g.position = at
	add_child(g)
	_loose.append([g, g.transform, 0.0])
	return g


func _build_shell() -> void:
	var finish: int = build.parts.finish
	_coat = ShaderMaterial.new()
	_coat.shader = preload("res://car/car_paint.gdshader")
	_coat.set_shader_parameter("base", build.color("paint"))
	_coat.set_shader_parameter("accent", build.color("accent"))
	_coat.set_shader_parameter("wrap", build.parts.wrap)
	_coat.set_shader_parameter("metal", [0.15, 0.7, 0.0, 1.0][finish])
	_coat.set_shader_parameter("rough", [0.28, 0.32, 0.72, 0.06][finish])
	_coat.set_shader_parameter("coat", [1.0, 1.0, 0.0, 0.3][finish])
	_show_damage()
	var dark := material(Color("15171a"), 0.1, 0.6)
	var glass := material(Color("5a7078").lerp(Color("07090b"), build.sliders.tint), 0.6, 0.06)
	var metal := material(Color("9a9a9a"), 1, 0.3)

	var ends := build.slices()
	var body: Array[PackedVector3Array] = []
	for s: Array in ends:
		var w: float = s[1]
		var low: float = s[2]
		var top: float = s[3]
		var mid := lerpf(low, top, 0.55)
		body.append(PackedVector3Array([
			Vector3(-w * 0.92, low, s[0]), Vector3(-w, mid, s[0]), Vector3(-w * 0.9, top - 0.03, s[0]), Vector3(-w * 0.5, top + 0.015, s[0]),
			Vector3(w * 0.5, top + 0.015, s[0]), Vector3(w * 0.9, top - 0.03, s[0]), Vector3(w, mid, s[0]), Vector3(w * 0.92, low, s[0])]))
	_add(_loft(body), _coat)

	var cab := build.cabin_slices()
	var high: float = cab.map(func(s: Array) -> float: return s[3]).max()
	var glass_rings: Array[PackedVector3Array] = []
	var roof_rings: Array[PackedVector3Array] = []
	for s: Array in cab:
		var base := minf(_at(ends, s[0], 3) - 0.06, s[3] - 0.01)
		glass_rings.append(PackedVector3Array([Vector3(-s[1], base, s[0]), Vector3(-s[2], s[3], s[0]), Vector3(s[2], s[3], s[0]), Vector3(s[1], base, s[0])]))
		if s[3] > high - 0.15 * (high - 0.7):
			roof_rings.append(PackedVector3Array([Vector3(-s[2] - 0.02, s[3] - 0.05, s[0]), Vector3(-s[2] + 0.02, s[3] + 0.012, s[0]), Vector3(s[2] - 0.02, s[3] + 0.012, s[0]), Vector3(s[2] + 0.02, s[3] - 0.05, s[0])]))
	_add(_loft(glass_rings), glass)
	if roof_rings.size() > 1:
		_add(_loft(roof_rings), _coat)
	# A pillar behind the doors breaks up the glass.
	for side: float in [-1.0, 1.0]:
		var z: float = lerpf(cab[0][0], cab[-1][0], 0.58)
		var y := (_at(ends, z, 3) + _at(cab, z, 3)) / 2
		var pillar := _box(Vector3(0.03, _at(cab, z, 3) - _at(ends, z, 3) + 0.06, 0.09), _coat, Vector3(side * (_at(cab, z, 1) + _at(cab, z, 2)) * 0.5, y, z))
		pillar.rotation.z = side * atan2(_at(cab, z, 1) - _at(cab, z, 2), maxf(_at(cab, z, 3) - _at(ends, z, 3), 0.1))
		_box(Vector3(0.14, 0.09, 0.12), _coat, Vector3(side * (_at(ends, cab[0][0] + 0.3, 1) + 0.03), _at(ends, cab[0][0] + 0.3, 3) + 0.08, cab[0][0] + 0.35))

	_bumpers(ends, dark, metal)
	_lights(ends)
	_topside(ends, cab, high, dark, metal)
	_pipes(ends, metal)
	_words(ends)
	for w in car.wheels:
		if build.three_wheels() and w.front:
			continue
		var wide := _at(ends, w.local.z, 1)
		_add(_arch(), _coat, Vector3(signf(w.local.x) * maxf(wide - 0.05, absf(w.local.x) + 0.04), CarSpec.WHEEL_RADIUS, w.local.z))
		_add(_cylinder(0.37, 0.3), material(Color("08090a"), 0, 1), Vector3(signf(w.local.x) * (wide - 0.145), CarSpec.WHEEL_RADIUS + 0.01, w.local.z)).rotation.z = PI / 2
	if build.has_glow() and effects:
		var glow := OmniLight3D.new()
		glow.light_color = build.color("glow")
		glow.light_energy = 2.2
		glow.omni_range = 2.6
		glow.position.y = 0.14
		add_child(glow)
		for side: float in [-1.0, 1.0]:
			_box(Vector3(0.03, 0.02, 1.8), material(build.color("glow"), 0, 0.5, 3.0), Vector3(side * _at(ends, 0, 1) * 0.9, 0.17, 0))


func _bumpers(ends: Array, dark: Material, metal: Material) -> void:
	var nose: Array = ends[1]
	var tail: Array = ends[-2]
	var front := _group(Vector3(0, nose[2], nose[0]))
	_box(Vector3(nose[1] * 2.02, 0.06, 0.24), dark, Vector3(0, 0.02, 0.05), front)
	_box(Vector3(nose[1] * 1.3, 0.13, 0.1), dark, Vector3(0, (nose[3] - nose[2]) * 0.42, -0.05), front)
	match int(build.parts.bumper):
		1, 2:
			_box(Vector3(nose[1] * 2.15, 0.025, 0.36), dark, Vector3(0, -0.05, -0.06), front)
			if build.parts.bumper == 2:
				for side: float in [-1.0, 1.0]:
					for k in 2:
						_box(Vector3(0.2, 0.02, 0.18), dark, Vector3(side * (nose[1] + 0.02), 0.12 + k * 0.13, 0.12), front).rotation = Vector3(0.25, 0, side * 0.25)
		3:
			for side: float in [-1.0, 1.0]:
				_add(_cylinder(0.03, 0.55), metal, Vector3(side * 0.34, 0.28, -0.2), front)
			for k in 2:
				_add(_cylinder(0.03, nose[1] * 1.5), metal, Vector3(0, 0.3 + k * 0.22, -0.2), front).rotation.z = PI / 2
	var back := _group(Vector3(0, tail[2], tail[0]))
	_box(Vector3(tail[1] * 1.9, 0.16, 0.2), dark, Vector3(0, 0.05, 0.04), back)
	if build.parts.bumper in [1, 2]:
		for i in 5:
			_box(Vector3(0.02, 0.12, 0.22), dark, Vector3((i - 2) * tail[1] * 0.3, -0.03, 0.06), back)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(0.09, 0.07, 1.9 * build.sliders.length), dark, Vector3(side * (_at(ends, 0, 1) - 0.01), 0.2, 0.0))


func _lights(ends: Array) -> void:
	var lamp_look := material(Color("fff1d6"), 0, 0.3, 4)
	_tail = material(Color("ff2413"), 0, 0.3, 1.2)
	var nose: Array = ends[1]
	var back: Array = ends[-2]
	var y: float = lerpf(nose[2], nose[3], 0.78)
	var yb: float = lerpf(back[2], back[3], 0.72)
	var x: float = nose[1] * 0.66
	var xb: float = back[1] * 0.68
	var zf: float = nose[0] - 0.05
	var zb: float = back[0] + 0.06
	match int(build.parts.lights):
		0:
			_box(Vector3(back[1] * 1.6, 0.05, 0.05), _tail, Vector3(0, yb, zb))
		3:
			_box(Vector3(nose[1] * 1.7, 0.035, 0.05), lamp_look, Vector3(0, y, zf))
			_box(Vector3(back[1] * 1.8, 0.035, 0.05), _tail, Vector3(0, yb, zb))
	for side: float in [-1.0, 1.0]:
		match int(build.parts.lights):
			0:
				_box(Vector3(0.36, 0.05, 0.08), lamp_look, Vector3(side * x, y, zf)).rotation.y = -side * 0.22
			1:
				_add(_cylinder(0.095, 0.06), lamp_look, Vector3(side * x, y - 0.02, zf)).rotation.x = PI / 2
				for k in 2:
					_add(_cylinder(0.06, 0.05), _tail, Vector3(side * (xb - k * 0.16), yb, zb)).rotation.x = PI / 2
			2:
				for k in 2:
					_box(Vector3(0.24, 0.035, 0.07), lamp_look, Vector3(side * x, y + 0.03 - k * 0.1, zf))
				_box(Vector3(0.1, 0.2, 0.05), _tail, Vector3(side * xb, yb - 0.03, zb))
		var orange := material(Color("ff9a1f"), 0, 0.4, 0.2)
		_blink.append(orange)
		_box(Vector3(0.1, 0.04, 0.05), orange, Vector3(side * nose[1] * 0.92, y - 0.1, zf + 0.06))
		_box(Vector3(0.1, 0.04, 0.05), orange, Vector3(side * back[1] * 0.9, yb - 0.09, zb - 0.02))
		if effects and headlights:
			var lamp := SpotLight3D.new()
			lamp.position = Vector3(side * x, y, zf - 0.05)
			lamp.rotation.x = -0.06
			lamp.light_color = Color("ffe9c4")
			lamp.light_energy = 3.0
			lamp.spot_range = 35.0
			lamp.spot_angle = 32.0
			add_child(lamp)


func _topside(ends: Array, cab: Array, high: float, dark: Material, metal: Material) -> void:
	var hood_z: float = (ends[0][0] + cab[0][0]) / 2
	var hood_y := _at(ends, hood_z, 3) + 0.015
	match int(build.parts.hood):
		1:
			_box(Vector3(0.42, 0.09, 0.5), _coat, Vector3(0, hood_y + 0.03, hood_z)).rotation.x = 0.07
			_box(Vector3(0.36, 0.06, 0.02), dark, Vector3(0, hood_y + 0.04, hood_z - 0.255))
		2:
			for side: float in [-1.0, 1.0]:
				for k in 3:
					_box(Vector3(0.22, 0.02, 0.05), dark, Vector3(side * 0.34, hood_y + 0.005, hood_z - 0.12 + k * 0.12))
		3:
			_box(Vector3(0.34, 0.2, 0.42), metal, Vector3(0, hood_y + 0.1, hood_z))
			for k in 3:
				_add(_cylinder(0.05, 0.14), dark, Vector3((k - 1) * 0.11, hood_y + 0.26, hood_z))
	var tail: Array = ends[-2]
	var deck: float = tail[3]
	match int(build.parts.spoiler):
		1:
			_box(Vector3(tail[1] * 1.7, 0.03, 0.16), dark, Vector3.ZERO, _group(Vector3(0, deck + 0.04, tail[0]))).rotation.x = -0.2
		2, 3:
			var big: bool = build.parts.spoiler == 3
			var rise := 0.5 if big else 0.22
			var wing := _group(Vector3(0, deck, tail[0] - 0.05))
			_box(Vector3(tail[1] * (2.3 if big else 1.85), 0.035, 0.4 if big else 0.26), dark, Vector3(0, rise, 0.02), wing).rotation.x = -0.1
			for side: float in [-1.0, 1.0]:
				_box(Vector3(0.03, rise, 0.14), dark, Vector3(side * 0.5, rise / 2, 0), wing)
				if big:
					_box(Vector3(0.03, 0.26, 0.5), _coat, Vector3(side * tail[1] * 1.15, rise, 0.02), wing)
		4:
			_box(Vector3(tail[1] * 1.75, 0.09, 0.2), _coat, Vector3.ZERO, _group(Vector3(0, deck + 0.02, tail[0]))).rotation.x = -0.45
	var mid: float = (cab[0][0] + cab[-1][0]) / 2
	match int(build.parts.roof):
		1:
			var rack := _group(Vector3(0, high + 0.1, mid))
			for side: float in [-1.0, 1.0]:
				_box(Vector3(0.03, 0.03, 1.1), dark, Vector3(side * 0.5, 0, 0), rack)
				_box(Vector3(0.04, 0.1, 0.04), dark, Vector3(side * 0.5, -0.05, -0.35), rack)
				_box(Vector3(0.04, 0.1, 0.04), dark, Vector3(side * 0.5, -0.05, 0.35), rack)
			for k in 4:
				_box(Vector3(1.0, 0.02, 0.05), dark, Vector3(0, 0, k * 0.32 - 0.48), rack)
		2:
			var bar := _group(Vector3(0, high + 0.07, mid - 0.25))
			_box(Vector3(1.0, 0.1, 0.12), dark, Vector3.ZERO, bar)
			for k in 4:
				_box(Vector3(0.18, 0.06, 0.02), material(Color("fff1d6"), 0, 0.3, 3), Vector3(k * 0.24 - 0.36, 0, -0.07), bar)
		3:
			_box(Vector3(0.36, 0.12, 0.45), _coat, Vector3(0, high + 0.05, mid - 0.1))
			_box(Vector3(0.3, 0.08, 0.02), dark, Vector3(0, high + 0.06, mid - 0.33))
		4:
			var gold := material(Color("e3b341"), 1, 0.25)
			var crown := _group(Vector3(0, high + 0.09, mid))
			_add(_cylinder(0.24, 0.12), gold, Vector3.ZERO, crown)
			for k in 6:
				_box(Vector3(0.07, 0.16, 0.03), gold, Vector3(sin(TAU * k / 6), 0.55, cos(TAU * k / 6)) * 0.23, crown).rotation.y = TAU * k / 6


func _pipes(ends: Array, metal: Material) -> void:
	var back: Array = ends[-2]
	var y: float = back[2] + 0.02
	var z: float = back[0] + 0.1
	match int(build.parts.exhaust):
		1:
			for side: float in [-1.0, 1.0]:
				_add(_cylinder(0.045, 0.16), metal, Vector3(side * back[1] * 0.5, y, z)).rotation.x = PI / 2
		2:
			_add(_cylinder(0.075, 0.22), metal, Vector3(back[1] * 0.55, y, z)).rotation.x = PI / 2
		3:
			for side: float in [-1.0, 1.0]:
				_add(_cylinder(0.05, 1.3), metal, Vector3(side * (_at(ends, 0, 1) + 0.04), 0.24, 0.1)).rotation.x = PI / 2
		4:
			_add(_cylinder(0.17, 0.5), metal, Vector3(0, y + 0.22, z + 0.1)).rotation.x = PI / 2
			_add(_cylinder(0.12, 0.02), material(Color("ff8a3c"), 0, 0.5, 3), Vector3(0, y + 0.22, z + 0.35)).rotation.x = PI / 2


func _words(ends: Array) -> void:
	var back: Array = ends[-2]
	if build.plate:
		_box(Vector3(0.46, 0.12, 0.02), material(Color("efe9d8"), 0, 0.5), Vector3(0, back[2] + 0.17, back[0] + 0.15))
		_label(build.plate, Vector3(0, back[2] + 0.17, back[0] + 0.165), 0.0, 0.0011, Color("1a1c20"))
	if build.sticker:
		for side: float in [-1.0, 1.0]:
			_label(build.sticker, Vector3(side * (_at(ends, 0.25, 1) + 0.012), 0.62, 0.25), side * PI / 2, 0.0026, build.color("accent"))


func _label(text: String, at: Vector3, turn: float, pixel: float, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.outline_size = 0
	l.pixel_size = pixel * minf(1.0, 9.0 / text.length())
	l.modulate = color
	l.position = at
	l.rotation.y = turn
	l.shaded = true
	l.double_sided = false
	add_child(l)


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
	var metal := material(build.color("wheel"), 0.9, 0.3)
	var dark := material(Color("1d1f22"), 0.5, 0.5)
	for i in 4:
		var w := car.wheels[i]
		var hub := Node3D.new()
		var roll := Node3D.new()
		var lean := Node3D.new()
		hub.add_child(lean)
		lean.add_child(roll)
		add_child(hub)
		_hubs.append(hub)
		_rolls.append(roll)
		if effects:
			_smoke.append(_build_smoke())
		if build.three_wheels() and w.front:
			if i == 1:
				continue # The two front contact patches share one wheel, drawn in the middle.
			lean.position.x = -w.local.x
		var side := signf(w.local.x)
		lean.rotation.z = side * deg_to_rad(build.sliders.camber) * (1.0 if w.front else 0.7)
		_add(_cylinder(CarSpec.WHEEL_RADIUS, 0.23), rubber, Vector3.ZERO, roll).rotation.z = PI / 2
		_add(_cylinder(0.235, 0.235), dark, Vector3.ZERO, roll).rotation.z = PI / 2
		var face := side * 0.118
		var style: int = build.parts.wheels
		var spokes: int = [5, 10, 0, 16, 12, 6][style]
		for k in spokes:
			var spoke := Node3D.new()
			spoke.rotation.x = TAU * k / spokes
			roll.add_child(spoke)
			match style:
				3:
					_box(Vector3(0.02, 0.22, 0.014), metal, Vector3(face, 0.12, 0), spoke).rotation.x = 0.5 if k % 2 else -0.5
				4:
					_box(Vector3(0.05, 0.2, 0.03), metal, Vector3(face * 0.9, 0.12, 0), spoke).rotation.y = 0.9
				5:
					_add(_cylinder(0.055, 0.02), metal, Vector3(face, 0.13, 0), spoke).rotation.z = PI / 2
				_:
					_box(Vector3(0.025, 0.21, 0.055 if style == 0 else 0.026), metal, Vector3(face, 0.12, 0), spoke)
		if style == 2:
			_add(_cylinder(0.215, 0.02), metal, Vector3(face * 0.85, 0, 0), roll).rotation.z = PI / 2
			_box(Vector3(0.03, 0.05, 0.05), dark, Vector3(face, 0.12, 0), roll) # So you can see it turn.
		var rim := TorusMesh.new()
		rim.inner_radius = 0.215
		rim.outer_radius = 0.245
		rim.rings = 24
		rim.ring_segments = 6
		_add(rim, metal, Vector3(side * 0.112, 0, 0), roll).rotation.z = PI / 2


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
	look.albedo_color = build.color("smoke")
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
	_time += dt
	var on := fmod(_time, 0.8) < 0.4
	for i in _blink.size():
		_blink[i].emission_energy_multiplier = 5.0 if on and (indicator == 2 or indicator == (1 if i % 2 else -1)) else 0.1
	for l: Array in _loose:
		if l[2] > 0.3:
			# Loose parts rattle with speed.
			l[0].rotation.z = sin(_time * 31.0) * 0.03 * l[2] * clampf(car.speed / 15.0, 0, 1) + 0.06 * l[2]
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
