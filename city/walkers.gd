class_name Walkers
extends MultiMeshInstance3D
## A few people on the sidewalks around you. They always get out of the way, and nothing can hit them.

const COUNT := 44
const RANGE := 130.0
const HIDDEN := Transform3D(Basis.IDENTITY, Vector3(0, -500, 0))

var city: City
var player: Car
var friends: Array[Node3D] = []
var crowd := 1.0 ## Story mode empties silent districts.
var _people := [] ## [edge, distance, side, direction, speed, hop, position]
var _rng := RandomNumberGenerator.new()
var _time := 0.0


func _ready() -> void:
	_rng.seed = 12
	var body := CapsuleMesh.new()
	body.radius = 0.24
	body.height = 1.72
	body.radial_segments = 10
	body.rings = 3
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = body
	multimesh.instance_count = COUNT
	material_override = ShaderMaterial.new()
	material_override.shader = preload("res://city/walker.gdshader")
	# Instances move every frame, so give it a box that is never culled wrongly.
	custom_aabb = AABB(Vector3.ONE * -3000, Vector3.ONE * 6000)
	for i in COUNT:
		multimesh.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()))
		_people.append(null)
		multimesh.set_instance_transform(i, HIDDEN)


func _place(i: int) -> void:
	_people[i] = null
	for attempt in 6:
		var n := _rng.randi() % city.map.edges.size()
		var e := city.map.edges[n]
		if e.kind not in ["avenue", "street", "lane"]:
			continue
		var d := _rng.randf_range(8, e.length - 8)
		var p: Vector3 = e.at(d)[0]
		var away := p.distance_to(player.global_position)
		if away < RANGE and away > 45.0 and _rng.randf() < crowd:
			_people[i] = [n, d, 1.0 if _rng.randf() < 0.5 else -1.0, 1.0 if _rng.randf() < 0.5 else -1.0, _rng.randf_range(1.0, 1.7), 0.0, p]
			return


func _process(dt: float) -> void:
	_time += dt
	for i in COUNT:
		var w: Variant = _people[i]
		if w == null or (w[6] as Vector3).distance_to(player.global_position) > RANGE + 20.0:
			_place(i)
			if _people[i] == null:
				multimesh.set_instance_transform(i, HIDDEN)
			continue
		var e := city.map.edges[w[0]]
		w[1] += w[3] * w[4] * dt * (1.0 + w[5])
		if w[1] < 7.0 or w[1] > e.length - 7.0:
			w[3] = -w[3]
			w[1] = clampf(w[1], 7.0, e.length - 7.0)
		var at := e.at(w[1])
		var out: Vector3 = at[1].cross(Vector3.UP).normalized() * w[2]
		# Step back from the curb, further the sooner a car would arrive.
		var fear := 0.0
		for c: Node3D in [player] + friends:
			if not is_instance_valid(c) or not c.visible:
				continue
			var v: Vector3 = c.linear_velocity
			var to: Vector3 = w[6] - c.global_position
			var soon := clampf(to.dot(v) / maxf(v.length_squared(), 1.0), 0, 1.6)
			fear = maxf(fear, 1.0 - smoothstep(2.0, 5.5, (to - v * soon).length()))
		w[5] = move_toward(w[5], fear, dt * (6.0 if fear > w[5] else 1.0))
		var p: Vector3 = at[0] + out * (e.width / 2 + 1.5 + w[5] * 2.2)
		# Anyone a car still reaches hops clear over it.
		var near: float = Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length()
		var hop: float = w[5] * absf(sin(_time * 9.0 + i)) * 0.25 + (1.0 - smoothstep(1.5, 2.8, near)) * 2.4
		w[6] = p + Vector3.UP * hop
		var step := absf(sin(_time * 4.4 * w[4] + i)) * 0.05
		var turn := Basis.looking_at(at[1] * w[3]) * Basis(Vector3.BACK, sin(_time * 4.4 * w[4] + i) * 0.05)
		multimesh.set_instance_transform(i, Transform3D(turn, p + Vector3.UP * (1.0 + step + hop)))
