class_name Scenery
extends Node3D
## The dreamlike coast around a song road: sea, skyline, pillars, lamps, tunnels, drop gates.

var track: Track
var seed_value := 0
var gradual := false
var with_sea := true


func _init(from: Track, seed_number: int) -> void:
	track = from
	seed_value = seed_number


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	if with_sea:
		_sea()
	if gradual:
		await get_tree().process_frame
	_skyline(rng)
	if gradual:
		await get_tree().process_frame
	_along_road()
	for t: Array in track.tunnels:
		_tunnel(t[0], t[1])
		_gate(t[1] + 6.0)


func _sea() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(40000, 40000)
	var node := MeshInstance3D.new()
	node.mesh = plane
	node.material_override = ShaderMaterial.new()
	node.material_override.shader = preload("res://world/sea.gdshader")
	node.position = track.points[track.points.size() / 2] * Vector3(1, 0, 1)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


static func scatter(mesh: Mesh, mat: Material, spots: Array[Transform3D], colors := PackedColorArray()) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = not colors.is_empty()
	multi.mesh = mesh
	multi.instance_count = spots.size()
	for i in spots.size():
		multi.set_instance_transform(i, spots[i])
		if multi.use_custom_data:
			multi.set_instance_custom_data(i, colors[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = mat
	return node


static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _skyline(rng: RandomNumberGenerator) -> void:
	# Grouped by stretch of road so far-off groups are culled.
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/building.gdshader")
	var taken := {}
	for p in track.points:
		for x in range(-2, 3):
			for z in range(-2, 3):
				taken[Vector2i(int(floorf(p.x / 16)) + x, int(floorf(p.z / 16)) + z)] = true
	for start in range(0, track.points.size() - 1, 120):
		var spots: Array[Transform3D] = []
		var looks := PackedColorArray()
		for n in 34:
			var i := mini(start + rng.randi_range(0, 119), track.points.size() - 1)
			var side := 1.0 if rng.randf() < 0.5 else -1.0
			var away := rng.randf_range(38, 260)
			var at := track.points[i] + Track.rightward(track.headings[i]) * side * away
			var size := Vector3(rng.randf_range(12, 26), rng.randf_range(18, 60) + away * 0.3 * rng.randf(), rng.randf_range(12, 26))
			var cell := Vector2i(int(floorf(at.x / 16)), int(floorf(at.z / 16)))
			var free := true
			for x in range(-1, 2):
				for z in range(-1, 2):
					free = free and not taken.has(cell + Vector2i(x, z))
			if not free:
				continue
			taken[cell] = true
			at.y = size.y * 0.5 - 2.0
			spots.append(Transform3D(Basis.from_scale(size), at))
			looks.append(Color(rng.randf(), rng.randf(), rng.randf(), size.y / 100.0))
		if not spots.is_empty():
			add_child(scatter(box(Vector3.ONE), mat, spots, looks))


func _along_road() -> void:
	var concrete := CarBody.material(Color("6f6a68"), 0, 0.9)
	var metal := CarBody.material(Color("25282d"), 0.7, 0.4)
	var lamp := ShaderMaterial.new()
	lamp.shader = preload("res://world/lamp.gdshader")
	for start in range(0, track.points.size() - 1, 120):
		var pillars: Array[Transform3D] = []
		var poles: Array[Transform3D] = []
		var lights: Array[Transform3D] = []
		for i in range(start, mini(start + 120, track.points.size() - 1), 20):
			var p := track.points[i]
			var turn := Basis(Vector3.UP, -track.headings[i])
			pillars.append(Transform3D(turn * Basis.from_scale(Vector3(5, p.y + 6, 1.6)), Vector3(p.x, p.y * 0.5 - 4.2, p.z)))
			var side := 1.0 if (i / 20) % 2 == 0 else -1.0
			var foot := p + Track.rightward(track.headings[i]) * side * (track.road_half + 0.9)
			poles.append(Transform3D(turn, foot + Vector3.UP * 3.0))
			lights.append(Transform3D(turn, foot + Vector3.UP * 6.1 - Track.rightward(track.headings[i]) * side * 1.0))
		add_child(scatter(box(Vector3.ONE), concrete, pillars))
		add_child(scatter(box(Vector3(0.14, 6.4, 0.14)), metal, poles))
		add_child(scatter(box(Vector3(2.2, 0.08, 0.2)), lamp, lights))


func _tunnel(from: float, to: float) -> void:
	var a := track.index_at(from)
	var b := track.index_at(to)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	const SIDES := 12
	for i in range(a, b + 1):
		for j in SIDES + 1:
			var angle := PI * j / SIDES
			var out := Track.rightward(track.headings[i]) * cos(angle) * (track.road_half + 1.2) + Vector3.UP * (sin(angle) * 7.6 - 0.3)
			st.set_uv(Vector2(j / float(SIDES), i * Track.STEP))
			st.set_custom(0, Color(track.beat_at(track.times[i]), 0, 0, 0))
			st.add_vertex(track.points[i] + out)
	for i in b - a:
		for j in SIDES:
			var k := i * (SIDES + 1) + j
			for v: int in [k, k + 1, k + SIDES + 1, k + 1, k + SIDES + 2, k + SIDES + 1]:
				st.add_index(v)
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = ShaderMaterial.new()
	node.material_override.shader = preload("res://track/tunnel.gdshader")
	add_child(node)


func _gate(at: float) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = track.road_half + 2.0
	ring.outer_radius = track.road_half + 2.5
	ring.rings = 48
	var lamp := ShaderMaterial.new()
	lamp.shader = preload("res://world/lamp.gdshader")
	for n in 3:
		var place := track.place(minf(at + n * 9.0, track.total_length() - 4), 0.0)
		add_child(scatter(ring, lamp, [Transform3D(place.basis * Basis(Vector3.RIGHT, PI / 2), place.origin + Vector3.UP * 1.5)]))
