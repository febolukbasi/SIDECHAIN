class_name City
extends Node3D
## Builds Halcyon from its CityMap: land, roads, blocks, buildings, trees, lamps and signals.

const GRID := 10.0
const CELL := 2.0
const STYLES := {avenue = 0, street = 1, lane = 2, highway = 3, hill = 4}

var map := CityMap.new()
var lamps := PackedVector3Array()
## District -> how alive it is, 0 silent to 1. Story mode brings them back one by one.
var life := {}
var parking: Array[Transform3D] = []
var _materials := {}
var _taken := {} ## Cells used by roads and buildings.
var _solid := {} ## District -> StaticBody3D
var _high := PackedFloat32Array()
var _across := 0
var _rng := RandomNumberGenerator.new()
var _pool: Array[SpotLight3D] = []
var _road_mat := ShaderMaterial.new()


func _ready() -> void:
	_rng.seed = 2046
	_road_mat.shader = preload("res://city/city_road.gdshader")
	for d: String in CityMap.DISTRICTS:
		life[d] = 1.0
	_mark_roads()
	_land()
	_roads()
	_tunnels()
	_downtown()
	_old_town()
	_hillside()
	_harbor()
	_along_roads()
	_signals()
	_landmarks()
	_sea()
	for i in 8:
		var l := SpotLight3D.new()
		l.rotation.x = -PI / 2
		l.light_color = Color("ffd3a0")
		l.spot_range = 19.0
		l.spot_angle = 66.0
		l.light_energy = 0.0
		add_child(l)
		_pool.append(l)


func set_life(district: String, amount: float) -> void:
	life[district] = amount
	if _materials.has(district):
		_materials[district].set_shader_parameter("lights", 0.06 + 0.5 * amount)


## Real lights follow the camera to the nearest lampposts; the rest only glow.
func update_lamps(eye: Vector3, dark: float) -> void:
	var near := []
	for p in lamps:
		var d := p.distance_squared_to(eye)
		if d < 8100.0:
			near.append([d, p])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in _pool.size():
		_pool[i].visible = dark > 0.05 and i < near.size()
		if _pool[i].visible:
			_pool[i].position = near[i][1]
			_pool[i].light_energy = 14.0 * dark * (1.0 - smoothstep(60.0, 90.0, sqrt(near[i][0])))


## Height of the finished land.
func height(x: float, z: float) -> float:
	var gx := (x - CityMap.LAND.position.x) / GRID
	var gz := (z - CityMap.LAND.position.y) / GRID
	var i := int(gz) * _across + int(gx)
	if gx < 0 or gz < 0 or int(gx) >= _across - 1 or i + _across + 1 >= _high.size():
		return 0.0
	return lerpf(lerpf(_high[i], _high[i + 1], fposmod(gx, 1)), lerpf(_high[i + _across], _high[i + _across + 1], fposmod(gx, 1)), fposmod(gz, 1))


# Land and roads

func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))


func _mark_roads() -> void:
	for e in map.edges:
		var wide := e.width / 2 + 1.0
		var reach := int(ceilf(wide / CELL))
		for k in int(e.length / 3.0) + 1:
			var p: Vector3 = e.at(k * 3.0)[0]
			var c := _cell(p.x, p.z)
			for x in range(-reach, reach + 1):
				for z in range(-reach, reach + 1):
					if Vector2((c.x + x + 0.5) * CELL - p.x, (c.y + z + 0.5) * CELL - p.z).length() < wide:
						_taken[c + Vector2i(x, z)] = true


func _land() -> void:
	var land := CityMap.LAND
	var nx := int(land.size.x / GRID) + 1
	var nz := int(land.size.y / GRID) + 1
	var high := PackedFloat32Array()
	high.resize(nx * nz)
	for z in nz:
		for x in nx:
			high[z * nx + x] = CityMap.ground(land.position.x + x * GRID, land.position.y + z * GRID)
	# Cut the roads into the land, blending out to the sides.
	var near := PackedFloat32Array()
	near.resize(high.size())
	near.fill(INF)
	var pull := PackedFloat32Array()
	pull.resize(high.size())
	var road_y := PackedFloat32Array()
	road_y.resize(high.size())
	var hole := PackedByteArray()
	hole.resize(high.size())
	for e in map.edges:
		var half := e.width / 2 + 7.0
		var reach := int((half + 26.0) / GRID) + 1
		for k in e.points.size():
			var p := e.points[k]
			var inside := e.tunnel.x >= 0 and e.along[k] > e.tunnel.x and e.along[k] < e.tunnel.y
			var mouth := e.tunnel.x >= 0 and minf(absf(e.along[k] - e.tunnel.x), absf(e.along[k] - e.tunnel.y)) < 14.0
			var cx := int((p.x - land.position.x) / GRID)
			var cz := int((p.z - land.position.y) / GRID)
			for z in range(maxi(cz - reach, 0), mini(cz + reach + 2, nz)):
				for x in range(maxi(cx - reach, 0), mini(cx + reach + 2, nx)):
					var i := z * nx + x
					var d := Vector2(land.position.x + x * GRID - p.x, land.position.y + z * GRID - p.z).length()
					if mouth and d < e.width / 2 + 7.0:
						hole[i] = 1
					if inside:
						continue
					var w := 1.0 - smoothstep(half, half + 26.0, d)
					pull[i] = maxf(pull[i], w)
					if d < near[i]:
						near[i] = d
						road_y[i] = p.y - (0.8 if e.kind == "hill" else 0.3)
	for i in high.size():
		high[i] = lerpf(high[i], road_y[i], pull[i])
	_high = high
	_across = nx

	var mat := ShaderMaterial.new()
	mat.shader = preload("res://city/land.gdshader")
	const PIECE := 34
	for pz in range(0, nz - 1, PIECE):
		for px in range(0, nx - 1, PIECE):
			var verts := PackedVector3Array()
			var normals := PackedVector3Array()
			var colors := PackedColorArray()
			var index := PackedInt32Array()
			var faces := PackedVector3Array()
			var w := mini(PIECE, nx - 1 - px) + 1
			var h := mini(PIECE, nz - 1 - pz) + 1
			for z in h:
				for x in w:
					var gx := px + x
					var gz := pz + z
					var i := gz * nx + gx
					var at := Vector3(land.position.x + gx * GRID, high[i], land.position.y + gz * GRID)
					verts.append(at)
					var dx := high[gz * nx + mini(gx + 1, nx - 1)] - high[gz * nx + maxi(gx - 1, 0)]
					var dz := high[mini(gz + 1, nz - 1) * nx + gx] - high[maxi(gz - 1, 0) * nx + gx]
					normals.append(Vector3(-dx, GRID * 2, -dz).normalized())
					var d := CityMap.district_at(at.x, at.z)
					var paved := CityMap.HARBOR.grow(4).has_point(Vector2(at.x, at.z)) or (d == "downtown" and absf(at.x) < 262 and absf(at.z) < 262) or d == "oldtown" or CityMap.RUNWAY.has_point(Vector2(at.x, at.z))
					colors.append(Color(1.0 if paved else 0.0, 0, 0))
			for z in h - 1:
				for x in w - 1:
					var i := (pz + z) * nx + px + x
					if hole[i] or hole[i + 1] or hole[i + nx] or hole[i + nx + 1]:
						continue
					var v := z * w + x
					for k: int in [v, v + 1, v + w, v + 1, v + w + 1, v + w]:
						index.append(k)
						faces.append(verts[k])
			if index.is_empty():
				continue
			_mesh(verts, normals, index, mat, colors)
			_collide(faces)


func _mesh(verts: PackedVector3Array, normals: PackedVector3Array, index: PackedInt32Array, mat: Material, colors := PackedColorArray(), uv := PackedVector2Array(), uv2 := PackedVector2Array()) -> MeshInstance3D:
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = verts
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_INDEX] = index
	if not colors.is_empty():
		data[Mesh.ARRAY_COLOR] = colors
	if not uv.is_empty():
		data[Mesh.ARRAY_TEX_UV] = uv
		data[Mesh.ARRAY_TEX_UV2] = uv2
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	add_child(node)
	return node


func _collide(faces: PackedVector3Array) -> void:
	var body := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = ConcavePolygonShape3D.new()
	c.shape.backface_collision = true
	c.shape.set_faces(faces)
	body.add_child(c)
	add_child(body)


func _node_size(n: int) -> float:
	var most := 0.0
	for i: int in map.links[n]:
		most = maxf(most, map.edges[i].width)
	return most / 2


func _roads() -> void:
	for e in map.edges:
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var colors := PackedColorArray()
		var uv := PackedVector2Array()
		var uv2 := PackedVector2Array()
		var index := PackedInt32Array()
		var faces := PackedVector3Array()
		var half := e.width / 2
		var distances := PackedFloat32Array()
		# Extra slices at the junctions keep the paint exact there.
		var ends := [_node_size(e.a) + 1.0, e.length - _node_size(e.b) - 1.0]
		for d in e.along:
			distances.append(d)
		for d: float in ends:
			distances.append(clampf(d, 0, e.length))
		distances.sort()
		for k in distances.size():
			var d := distances[k]
			var here := e.at(d)
			var ahead: Vector3 = e.at(minf(d + 2.0, e.length))[1]
			var side: Vector3 = (here[1] + ahead).cross(Vector3.UP).normalized()
			var near_a: bool = d < e.length / 2
			var gap: float = d - ends[0] if near_a else ends[1] - d
			var lit := map.signals.has(e.a if near_a else e.b)
			for s: float in [-1.0, 0.0, 1.0]:
				verts.append(here[0] + side * half * s + Vector3.UP * 0.02)
				normals.append(Vector3.UP)
				colors.append(Color(clampf(gap / 400.0 + 0.5, 0, 1), float(lit), 0))
				uv.append(Vector2(half * s, d))
				uv2.append(Vector2(half, STYLES[e.kind]))
			if k > 0:
				for j in 2:
					var v := k * 3 + j
					for i: int in [v - 3, v, v - 2, v - 2, v, v + 1]:
						index.append(i)
						faces.append(verts[i])
		_mesh(verts, normals, index, _road_mat, colors, uv, uv2)
		_collide(faces)
	# Junction plates hide where ribbons overlap.
	var plates: Array[Transform3D] = []
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.02
	disc.radial_segments = 24
	for n in map.nodes.size():
		if map.links[n].size() > 1:
			var r := _node_size(n) * 1.12 + 0.6
			plates.append(Transform3D(Basis.from_scale(Vector3(r, 1, r)), map.nodes[n] + Vector3.UP * 0.025))
	add_child(Scenery.scatter(disc, CarBody.material(Color(0.33, 0.328, 0.335), 0, 0.8), plates))


func _tunnels() -> void:
	var concrete := CarBody.material(Color("77716c"), 0, 0.9)
	var strip := ShaderMaterial.new()
	strip.shader = preload("res://world/lamp.gdshader")
	for e in map.edges:
		if e.tunnel.x < 0:
			continue
		var half := e.width / 2 + 1.0
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var index := PackedInt32Array()
		var lights: Array[Transform3D] = []
		var steps := int((e.tunnel.y - e.tunnel.x + 24.0) / 6.0)
		for k in steps + 1:
			var here := e.at(e.tunnel.x - 12.0 + k * 6.0)
			var side: Vector3 = here[1].cross(Vector3.UP)
			for j in 9:
				var a := PI * j / 8.0
				verts.append(here[0] + side * cos(a) * half + Vector3.UP * sin(a) * 7.5)
				normals.append(-side * cos(a) - Vector3.UP * sin(a))
				if k > 0 and j > 0:
					var v := k * 9 + j
					index.append_array([v - 10, v - 1, v - 9, v - 9, v - 1, v])
			for s: float in [-1.0, 1.0]:
				lights.append(Transform3D(Basis.looking_at(here[1]), here[0] + side * s * half * 0.78 + Vector3.UP * 4.5))
		var inside := CarBody.material(Color("59544f"), 0, 0.7)
		inside.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mesh(verts, normals, index, inside)
		add_child(Scenery.scatter(Scenery.box(Vector3(0.15, 0.08, 4.2)), strip, lights))
		for s in 2:
			# Concrete mouths cover the edge of the hillside. Walls keep cars on the road inside.
			var here := e.at(e.tunnel.x - 12.0 if s == 0 else e.tunnel.y + 12.0)
			var turn := Basis.looking_at(here[1])
			for side: float in [-1.0, 1.0]:
				_box("highway", Vector3(24, 17, 4), Transform3D(turn, here[0] + turn.x * side * (half + 12.0) + Vector3.UP * 7.5), concrete)
			_box("highway", Vector3(half * 2 + 48, 11, 4), Transform3D(turn, here[0] + Vector3.UP * 13.0), concrete, false)
		for k in range(0, steps):
			var here := e.at(e.tunnel.x - 9.0 + k * 6.0)
			for side: float in [-1.0, 1.0]:
				_box("highway", Vector3(0.6, 1.0, 6.4), Transform3D(Basis.looking_at(here[1]), here[0] + here[1].cross(Vector3.UP) * side * (half - 0.5) + Vector3.UP * 0.5), concrete)


# Building blocks

func _body_for(district: String) -> StaticBody3D:
	if not _solid.has(district):
		_solid[district] = StaticBody3D.new()
		_solid[district].collision_layer = 2
		add_child(_solid[district])
	return _solid[district]


func _shape(district: String, size: Vector3, at: Transform3D) -> void:
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	c.shape.size = size
	c.transform = at
	_body_for(district).add_child(c)


func _box(district: String, size: Vector3, at: Transform3D, mat: Material, solid := true) -> void:
	var m := MeshInstance3D.new()
	m.mesh = Scenery.box(size)
	m.material_override = mat
	m.transform = at
	add_child(m)
	if solid:
		_shape(district, size, at)


## Flat things wheels can drive onto.
func _slab(size: Vector3, at: Vector3, mat: Material) -> void:
	var m := MeshInstance3D.new()
	m.mesh = Scenery.box(size)
	m.material_override = mat
	m.position = at
	var body := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	c.shape.size = size
	body.add_child(c)
	m.add_child(body)
	add_child(m)


func _buildings(district: String, list: Array) -> void:
	# [transform with scale baked in]; the shader turns one cube into every building.
	if not _materials.has(district):
		_materials[district] = ShaderMaterial.new()
		_materials[district].shader = preload("res://world/building.gdshader")
	var spots: Array[Transform3D] = []
	var looks := PackedColorArray()
	for b: Array in list:
		var at: Transform3D = b[0]
		var size: Vector3 = b[1]
		spots.append(Transform3D(at.basis * Basis.from_scale(size), at.origin))
		looks.append(Color(_rng.randf(), b[2] if b.size() > 2 else _rng.randf(), _rng.randf(), size.y / 100.0))
		_shape(district, size, at)
	if not spots.is_empty():
		add_child(Scenery.scatter(Scenery.box(Vector3.ONE), _materials[district], spots, looks))


func _free(at: Transform3D, size: Vector2) -> bool:
	var nx := maxi(int(size.x / 1.9), 1)
	var nz := maxi(int(size.y / 1.9), 1)
	var cells := {}
	for x in nx + 1:
		for z in nz + 1:
			var p := at * Vector3((x / float(nx) - 0.5) * size.x, 0, (z / float(nz) - 0.5) * size.y)
			var c := _cell(p.x, p.z)
			if _taken.has(c):
				return false
			cells[c] = true
	_taken.merge(cells)
	return true


func _downtown() -> void:
	var curb := CarBody.material(Color("8d857c"), 0, 0.9)
	var grass := CarBody.material(Color("4b5a2e"), 0, 1)
	var towers := []
	for z in 4:
		for x in 4:
			var x0 := -240.0 + x * 120 + (10.0 if x == 2 else 6.5)
			var x1 := -240.0 + (x + 1) * 120 - (10.0 if x == 1 else 6.5)
			var z0 := -240.0 + z * 120 + (10.0 if z == 2 else 6.5)
			var z1 := -240.0 + (z + 1) * 120 - (10.0 if z == 1 else 6.5)
			var middle := Vector3((x0 + x1) / 2, 0, (z0 + z1) / 2)
			var size := Vector2(x1 - x0 - 1.5, z1 - z0 - 1.5)
			if Vector2i(x, z) == Vector2i(3, 2):
				_car_park(middle, size)
				continue
			_slab(Vector3(size.x, 0.3, size.y), middle + Vector3.UP * -0.03, curb)
			if Vector2i(x, z) == Vector2i(1, 2):
				# The park.
				_slab(Vector3(size.x - 12, 0.1, size.y - 12), middle + Vector3.UP * 0.1, grass)
				var spots: Array[Vector3] = []
				for i in 42:
					spots.append(middle + Vector3(_rng.randf_range(-0.43, 0.43) * size.x, 0.1, _rng.randf_range(-0.43, 0.43) * size.y))
				_trees(spots)
				continue
			# Lots get taller toward the center.
			var rows := 2
			var columns := _rng.randi_range(2, 3)
			for r in rows:
				for c in columns:
					var lot := Vector2((size.x - 10) / columns, (size.y - 10) / rows)
					var at := middle + Vector3((c + 0.5) * lot.x - (size.x - 10) / 2, 0, (r + 0.5) * lot.y - (size.y - 10) / 2)
					var near := 1.0 - clampf(Vector2(at.x, at.z).length() / 330.0, 0, 1)
					var tall := 14.0 + near * near * _rng.randf_range(40, 170) + _rng.randf_range(0, 14)
					var foot := Vector2(lot.x - _rng.randf_range(2, 6), lot.y - _rng.randf_range(2, 6))
					towers.append([Transform3D(Basis.IDENTITY, at + Vector3.UP * tall / 2), Vector3(foot.x, tall, foot.y)])
					if tall > 60:
						# A narrower upper part breaks the box silhouette.
						var extra := tall * 0.25
						towers.append([Transform3D(Basis.IDENTITY, at + Vector3.UP * (tall + extra / 2)), Vector3(foot.x * 0.6, extra, foot.y * 0.6)])
	_buildings("downtown", towers)


func _car_park(middle: Vector3, size: Vector2) -> void:
	var lines: Array[Transform3D] = []
	for row in 4:
		for i in int(size.x / 3.2) - 2:
			var at := middle + Vector3(-size.x / 2 + 4.0 + i * 3.2, 0.03, -size.y / 2 + 12 + row * (size.y - 24) / 3)
			lines.append(Transform3D(Basis.IDENTITY, at - Vector3(1.6, 0, 0)))
			parking.append(Transform3D(Basis.IDENTITY, at))
	add_child(Scenery.scatter(Scenery.box(Vector3(0.1, 0.02, 5.0)), CarBody.material(Color("cfc8ba"), 0, 0.8), lines))


## Puts buildings along both sides of a road wherever there's room.
func _frontage(e: CityMap.Edge, out: Array, wide: Vector2, deep: Vector2, high: Vector2, setback: float, spacing: float, tint := -1.0) -> void:
	for side: float in [-1.0, 1.0]:
		var d := 6.0
		while d < e.length - 6.0:
			var w := _rng.randf_range(wide.x, wide.y)
			var deepness := _rng.randf_range(deep.x, deep.y)
			var tall := _rng.randf_range(high.x, high.y)
			var here := e.at(d + w / 2)
			var turn := Basis.looking_at(here[1])
			var at := Transform3D(turn, here[0] + turn.x * side * (e.width / 2 + setback + deepness / 2))
			if d + w < e.length and _free(at, Vector2(deepness, w)):
				at.origin.y = minf(at.origin.y, height(at.origin.x, at.origin.z)) + tall / 2 - 1.0 if e.kind == "hill" else tall / 2
				out.append([at, Vector3(deepness, tall, w)] if tint < 0 else [at, Vector3(deepness, tall, w), tint])
			d += w + spacing * _rng.randf_range(0.6, 1.4)


func _old_town() -> void:
	var houses := []
	for e in map.edges:
		if e.kind == "lane":
			_frontage(e, houses, Vector2(8, 15), Vector2(8, 12), Vector2(7, 14), 2.2, 0.3, 0.1)
	# Pitched roofs.
	var roof := PrismMesh.new()
	roof.size = Vector3.ONE
	var roofs: Array[Transform3D] = []
	for h: Array in houses:
		var at: Transform3D = h[0]
		var size: Vector3 = h[1]
		roofs.append(Transform3D(at.basis * Basis.from_scale(Vector3(size.x + 0.8, size.x * 0.38, size.z + 0.3)), at.origin + Vector3.UP * (size.y / 2 + size.x * 0.19)))
	add_child(Scenery.scatter(roof, CarBody.material(Color("8c4a32"), 0, 0.9), roofs))
	_buildings("oldtown", houses)


func _hillside() -> void:
	var villas := []
	for e in map.edges:
		if e.kind == "hill":
			_frontage(e, villas, Vector2(10, 16), Vector2(8, 11), Vector2(6, 9), 6.0, 46.0, 0.3)
	_buildings("hillside", villas)
	# Low rails keep the drop scary but safe.
	var rails: Array[Transform3D] = []
	for e in map.edges:
		if e.kind != "hill":
			continue
		for k in range(0, int(e.length / 4.0)):
			var d := k * 4.0 + 2.0
			if d < 24 or d > e.length - 24 or map.nodes[e.a].distance_to(e.at(d)[0]) < 18 or map.nodes[e.b].distance_to(e.at(d)[0]) < 18:
				continue
			var here := e.at(d)
			var turn := Basis.looking_at(here[1])
			for side: float in [-1.0, 1.0]:
				var at := Transform3D(turn, here[0] + turn.x * side * (e.width / 2 + 0.4) + Vector3.UP * 0.35)
				rails.append(at)
				_shape("hillside", Vector3(0.2, 0.9, 4.3), at)
	add_child(Scenery.scatter(Scenery.box(Vector3(0.12, 0.3, 4.3)), CarBody.material(Color("b8b4ac"), 0.5, 0.5), rails))


func _harbor() -> void:
	var area := CityMap.HARBOR
	_slab(Vector3(area.size.x, 1, area.size.y), Vector3(area.get_center().x, -0.48, area.get_center().y), CarBody.material(Color("6f6b66"), 0, 0.85))
	var stacks: Array[Transform3D] = []
	var colors := PackedColorArray()
	var tints := [Color("a8482f"), Color("2f5d78"), Color("c99a3c"), Color("5f7350"), Color("8b8f92")]
	for row in 3:
		for i in 9:
			if (i + row * 2) % 5 == 3:
				continue # Gaps to drift through.
			var high := _rng.randi_range(1, 3)
			for h in high:
				stacks.append(Transform3D(Basis.IDENTITY, Vector3(area.position.x + 90 + i * 32, 1.35 + h * 2.62, area.position.y + 92 + row * 42)))
				colors.append(tints[_rng.randi() % 5])
			_shape("harbor", Vector3(12.2, high * 2.6, 2.5), Transform3D(Basis.IDENTITY, Vector3(area.position.x + 90 + i * 32, high * 1.3, area.position.y + 92 + row * 42)))
	var look := ShaderMaterial.new()
	look.shader = preload("res://city/container.gdshader")
	add_child(Scenery.scatter(Scenery.box(Vector3(12.2, 2.6, 2.5)), look, stacks, colors))
	var steel := CarBody.material(Color("c4532e"), 0.3, 0.6)
	for i in 2:
		var at := Vector3(area.position.x + 130 + i * 190, 0, area.end.y - 22)
		for x: float in [-9.0, 9.0]:
			for z: float in [-10.0, 10.0]:
				_box("harbor", Vector3(1.2, 30, 1.2), Transform3D(Basis.IDENTITY, at + Vector3(x, 15, z)), steel)
			_box("harbor", Vector3(1, 1, 20), Transform3D(Basis.IDENTITY, at + Vector3(x, 18, 0)), steel, false)
		_box("harbor", Vector3(3, 2.2, 74), Transform3D(Basis.IDENTITY, at + Vector3(0, 31, 16)), steel, false)
	var sheds := []
	for i in 4:
		var at := Vector3(area.position.x - 22, 5, area.position.y + 60 + i * 50)
		sheds.append([Transform3D(Basis.IDENTITY, at), Vector3(28, 10, 42)])
	_buildings("harbor", sheds)


func _trees(spots: Array[Vector3]) -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.12
	trunk.bottom_radius = 0.2
	trunk.height = 2.6
	trunk.radial_segments = 6
	trunk.rings = 0
	var crown := SphereMesh.new()
	crown.radius = 1.7
	crown.height = 3.6
	crown.radial_segments = 9
	crown.rings = 5
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	for p in spots:
		var s := _rng.randf_range(0.8, 1.5)
		trunks.append(Transform3D(Basis.from_scale(Vector3.ONE * s), p + Vector3.UP * 1.3 * s))
		crowns.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU) * Basis.from_scale(Vector3(s, s * _rng.randf_range(0.9, 1.3), s)), p + Vector3.UP * 3.7 * s))
	add_child(Scenery.scatter(trunk, CarBody.material(Color("4a3a2c"), 0, 1), trunks))
	var leaves := CarBody.material(Color("4f6b35"), 0, 1)
	add_child(Scenery.scatter(crown, leaves, crowns))


func _along_roads() -> void:
	var fillers := []
	var poles: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	for e in map.edges:
		var gap := 34.0 if e.kind != "highway" else 48.0
		var side := 1.0
		var spots: Array[Vector3] = []
		var d := gap / 2
		while d < e.length - 8.0:
			var here := e.at(d)
			var right: Vector3 = here[1].cross(Vector3.UP).normalized() * side
			var covered := e.tunnel.x >= 0 and d > e.tunnel.x - 20 and d < e.tunnel.y + 20
			if not covered:
				var foot: Vector3 = here[0] + right * (e.width / 2 + 0.9)
				var turn := Basis.looking_at(here[1])
				poles.append(Transform3D(turn, foot + Vector3.UP * 3.2))
				heads.append(Transform3D(turn, foot + Vector3.UP * 6.4 - right * 1.1))
				lamps.append(foot + Vector3.UP * 6.3 - right * 3.2)
				if e.kind in ["highway", "street", "avenue"] and CityMap.district_at(foot.x, foot.z) != "downtown":
					for k in 2:
						var away: Vector3 = here[0] + right * (k * 2 - 1) * (e.width / 2 + _rng.randf_range(6, 26)) + here[1] * _rng.randf_range(-12, 12)
						var c := _cell(away.x, away.z)
						if not _taken.has(c) and absf(CityMap.ground(away.x, away.z)) < 1.5 and not CityMap.HARBOR.grow(10).has_point(Vector2(away.x, away.z)):
							spots.append(away)
			side = -side
			d += gap
		if not spots.is_empty():
			_trees(spots)
		if e.kind in ["avenue", "street"] and not map.signals.has(e.a) and CityMap.district_at(e.points[e.points.size() / 2].x, e.points[e.points.size() / 2].z) == "highway":
			_frontage(e, fillers, Vector2(14, 28), Vector2(12, 20), Vector2(8, 26), 8.0, 22.0)
	add_child(Scenery.scatter(Scenery.box(Vector3(0.13, 6.5, 0.13)), CarBody.material(Color("25282d"), 0.7, 0.4), poles))
	var glow := ShaderMaterial.new()
	glow.shader = preload("res://city/street_lamp.gdshader")
	add_child(Scenery.scatter(Scenery.box(Vector3(2.3, 0.08, 0.24)), glow, heads))
	_buildings("highway", fillers)


func _signals() -> void:
	var poles: Array[Transform3D] = []
	var boxes: Array[Transform3D] = []
	var lights: Array[Transform3D] = []
	var looks := PackedColorArray()
	for n: int in map.signals:
		var size := _node_size(n)
		for i: int in map.links[n]:
			var e := map.edges[i]
			var toward := (e.at(e.length - 14.0)[1] as Vector3) if e.b == n else -(e.at(14.0)[1] as Vector3)
			var turn := Basis.looking_at(toward)
			# Far side of the junction on the driver's right, arm over the lane.
			var foot := map.nodes[n] + toward * (size + 1.6) + turn.x * (size + 1.2)
			poles.append(Transform3D(turn, foot + Vector3.UP * 2.9))
			var head := foot + Vector3.UP * 5.3 - turn.x * 2.6
			boxes.append(Transform3D(turn, head))
			poles.append(Transform3D(turn * Basis(Vector3.BACK, PI / 2) * Basis.from_scale(Vector3(0.7, 0.5, 0.7)), foot + Vector3.UP * 5.7 - turn.x * 1.3))
			var phase: float = map.signals[n] + (12.0 if absf(toward.x) > absf(toward.z) else 0.0)
			for k in 3:
				lights.append(Transform3D(turn, head + Vector3.UP * (k - 1) * 0.34 - toward * 0.16))
				looks.append(Color(phase, k, 0))
	add_child(Scenery.scatter(Scenery.box(Vector3(0.14, 5.8, 0.14)), CarBody.material(Color("2a2d31"), 0.6, 0.5), poles))
	add_child(Scenery.scatter(Scenery.box(Vector3(0.36, 1.1, 0.28)), CarBody.material(Color("17191c"), 0.2, 0.7), boxes))
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://city/signal.gdshader")
	var bulb := SphereMesh.new()
	bulb.radius = 0.12
	bulb.height = 0.24
	bulb.radial_segments = 10
	bulb.rings = 5
	add_child(Scenery.scatter(bulb, mat, lights, looks))


func _landmarks() -> void:
	var steel := CarBody.material(Color("b9b3a8"), 0.5, 0.5)
	for a in map.antennas:
		var foot := Vector3(a.x, height(a.x, a.z), a.z)
		_box("highway", Vector3(0.3, 14, 0.3), Transform3D(Basis.IDENTITY, foot + Vector3.UP * 7), steel, false)
		for k in 3:
			_box("highway", Vector3(2.4 - k * 0.6, 0.08, 0.08), Transform3D(Basis.IDENTITY, foot + Vector3.UP * (9 + k * 1.7)), steel, false)
	for s in map.scenic:
		_box("highway", Vector3(3.0, 0.1, 0.9), Transform3D(Basis.IDENTITY, Vector3(s.x, height(s.x, s.z) + 0.55, s.z)), steel, false)


func _sea() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(12000, 5000)
	var node := MeshInstance3D.new()
	node.mesh = plane
	node.material_override = ShaderMaterial.new()
	node.material_override.shader = preload("res://world/sea.gdshader")
	node.position = Vector3(0, -2.2, CityMap.COAST + 2490)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
