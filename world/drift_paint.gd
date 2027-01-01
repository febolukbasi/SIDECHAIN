class_name DriftPaint
extends MeshInstance3D
## Glowing lines painted by sliding tires. Everyone in a room paints on the same ground.

const LIMIT := 9000 ## Segments; the oldest are forgotten.
const WIDTH := 0.28

var on := false
var cars := {} ## Car -> color.
var _mesh := ImmediateMesh.new()
var _lines := [] ## [from a, from b, to a, to b, color]
var _last := {}
var _dirty := false


func _ready() -> void:
	mesh = _mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(1.8, 1.8, 1.8)
	material_override = m


func clear() -> void:
	_lines.clear()
	_last.clear()
	_dirty = true


func _physics_process(_dt: float) -> void:
	if not on:
		return
	for car: Car in cars:
		if not is_instance_valid(car) or not car.visible:
			continue
		for w in [2, 3]:
			var key := [car, w]
			var slide: bool = absf(car.drift_angle) > 0.16 and car.speed > 4.0 and car.wheels[w].grounded
			if not slide:
				_last.erase(key)
				continue
			var side: Vector3 = car.linear_velocity.cross(Vector3.UP).normalized() * WIDTH / 2
			var at: Vector3 = car.wheels[w].point + Vector3.UP * 0.04
			var now := [at - side, at + side]
			if _last.has(key):
				if at.distance_to((_last[key][0] + _last[key][1]) / 2) < 0.7:
					continue
				_lines.append([_last[key][0], _last[key][1], now[0], now[1], cars[car]])
				_dirty = true
			_last[key] = now
	if _lines.size() > LIMIT:
		_lines = _lines.slice(1000)


func _process(_dt: float) -> void:
	# Rebuilding is only needed while someone is painting, and a few times a second is enough.
	if not _dirty or Engine.get_process_frames() % 4 != 0:
		return
	_dirty = false
	_mesh.clear_surfaces()
	if _lines.is_empty():
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for l: Array in _lines:
		_mesh.surface_set_color(l[4])
		for k: int in [0, 1, 2, 1, 3, 2]:
			_mesh.surface_add_vertex(l[k])
	_mesh.surface_end()
