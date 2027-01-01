class_name Road
extends Node3D
## Turns a Track into something to drive on: surface, lane glow, walls, and collision.

const CHUNK := 32 ## Samples per piece.
const WALL_HEIGHT := 0.7

var track: Track
## Builds a piece per frame instead of all at once, so the next song's road causes no hitch.
var gradual := false
var _start := 0


func _init(from: Track) -> void:
	track = from


func _ready() -> void:
	var surface := preload("res://track/road_material.tres")
	var wall := preload("res://track/wall_material.tres")
	for start in range(0, track.points.size() - 1, CHUNK):
		var end := mini(start + CHUNK, track.points.size() - 1)
		_start = start
		_ribbon(start, end, [-track.road_half, -4.5, 0.0, 4.5, track.road_half], [0, 0, 0, 0, 0], surface, 1)
		for side: float in [-1.0, 1.0]:
			var a := side * track.road_half
			var b := side * (track.road_half + 0.35)
			var across := [a, a, b, b]
			var up := [-0.3, WALL_HEIGHT, WALL_HEIGHT, -1.2]
			if side < 0:
				across.reverse()
				up.reverse()
			_ribbon(start, end, across, up, wall, 2)
		_fence(start, end)
		if gradual:
			await get_tree().process_frame


## Removes everything past a distance, where another road takes over.
func cut(distance: float) -> void:
	for n in get_children():
		if n.get_meta("start", 0) * Track.STEP >= distance - 1.0:
			n.queue_free()


## Extrudes a cross-section along the road. Layer 2 is solid to cars but invisible to wheels.
func _ribbon(start: int, end: int, across: Array, up: Array, mat: Material, layer: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var n := across.size()
	for i in range(start, end + 1):
		var right := Track.rightward(track.headings[i])
		for j in n:
			st.set_uv(Vector2(across[j], i * Track.STEP))
			st.set_uv2(Vector2(track.lane_offsets[i], track.lane_halves[i]))
			st.set_custom(0, Color(track.beat_at(track.times[i]), signf(track.curves[i]) * clampf(absf(track.curves[i]) * 120.0, 0, 1), track.times[i], float(up[j])))
			st.add_vertex(track.points[i] + right * across[j] + Vector3.UP * up[j])
	for i in end - start:
		for j in n - 1:
			var a := i * n + j
			for k: int in [a, a + n, a + 1, a + 1, a + n, a + n + 1]:
				st.add_index(k)
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = mat
	node.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	if layer == 1:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body(node.mesh.create_trimesh_shape(), 1)
	node.set_meta("start", _start)
	add_child(node)


## Invisible walls, taller than the barrier, so nobody flies into the sea.
func _fence(start: int, end: int) -> void:
	var faces := PackedVector3Array()
	for side: float in [-1.0, 1.0]:
		for i in range(start, end):
			var a := track.points[i] + Track.rightward(track.headings[i]) * side * track.road_half + Vector3.DOWN
			var b := track.points[i + 1] + Track.rightward(track.headings[i + 1]) * side * track.road_half + Vector3.DOWN
			var up := Vector3.UP * 7
			faces.append_array(PackedVector3Array([a, b, a + up, b, b + up, a + up]))
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	_body(shape, 2)


func _body(shape: Shape3D, layer: int) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.friction = 0.1
	var c := CollisionShape3D.new()
	c.shape = shape
	body.add_child(c)
	body.set_meta("start", _start)
	add_child(body)
