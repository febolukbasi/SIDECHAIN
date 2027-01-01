class_name Minimap
extends Control
## The roads around you, heading up. Dots are friends; diamonds are places.

const ZOOM := 0.32
const RADIUS := 105.0

var car: Node3D
var friends: Array[Node3D] = []
var route := PackedVector3Array() ## Line to follow, if any.
var marks := {} ## Position -> color.
var _lines: Array[PackedVector2Array] = []
var _widths := PackedFloat32Array()


func add_road(points: PackedVector3Array, width: float) -> void:
	var line := PackedVector2Array()
	for p in points:
		line.append(Vector2(p.x, p.z))
	_lines.append(line)
	_widths.append(maxf(width * ZOOM, 2.5))


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT)
	offset_left = 28
	offset_top = -28 - RADIUS * 2
	offset_right = 28 + RADIUS * 2
	offset_bottom = -28


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	var middle := Vector2.ONE * RADIUS
	draw_circle(middle, RADIUS, Color(0.05, 0.06, 0.08, 0.5))
	var at := Vector2(car.global_position.x, car.global_position.z)
	var turn := Transform2D(car.global_rotation.y, Vector2.ZERO).scaled(Vector2.ONE * ZOOM)
	var place := Transform2D(turn.x, turn.y, middle) * Transform2D(0, -at)
	var reach := RADIUS / ZOOM
	for i in _lines.size():
		_path(_lines[i], place, at, reach, Color(0.9, 0.88, 0.82, 0.5), _widths[i])
	if route.size() > 1:
		var line := PackedVector2Array()
		for p in route:
			line.append(Vector2(p.x, p.z))
		_path(line, place, at, reach, Color("ffb36b"), 4.0)
	for p: Vector3 in marks:
		var q := place * Vector2(p.x, p.z) - middle
		q = middle + q.limit_length(RADIUS - 9)
		draw_colored_polygon([q + Vector2(0, -6), q + Vector2(6, 0), q + Vector2(0, 6), q + Vector2(-6, 0)], marks[p])
	for f in friends:
		if is_instance_valid(f) and f.visible:
			var q := place * Vector2(f.global_position.x, f.global_position.z) - middle
			draw_circle(middle + q.limit_length(RADIUS - 6), 4.5, Color("7fe0c0"))
	draw_colored_polygon([middle + Vector2(0, -9), middle + Vector2(6, 7), middle + Vector2(0, 3), middle + Vector2(-6, 7)], Color.WHITE)


## Draws only the pieces of a line that fall inside the circle.
func _path(line: PackedVector2Array, place: Transform2D, at: Vector2, reach: float, color: Color, width: float) -> void:
	var run := PackedVector2Array()
	for p in line:
		if p.distance_squared_to(at) < reach * reach:
			run.append(place * p)
		elif not run.is_empty():
			if run.size() > 1:
				draw_polyline(run, color, width, true)
			run = PackedVector2Array()
	if run.size() > 1:
		draw_polyline(run, color, width, true)
