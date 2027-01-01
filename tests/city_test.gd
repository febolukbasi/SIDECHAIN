extends Node
## Checks Halcyon: every road is solid and clear, traffic flows and obeys signals, people dodge,
## and the AI driver can follow real city roads.

var failures: Array[String] = []
var verbose := "-v" in OS.get_cmdline_user_args()


func check(label: String, value: float, low: float, high: float) -> void:
	if verbose:
		print("%-44s %8.3f  (%s to %s)" % [label, value, low, high])
	if not (value >= low and value <= high):
		failures.append("%s: %.3f, expected %s to %s" % [label, value, low, high])


func _ready() -> void:
	Settings.path = "user://test_settings.json"
	Garage.path = "user://test_garage.json"
	Progress.path = "user://test_progress.json"
	seed(5)
	Cruise.traffic_level = 3
	var c := Cruise.new()
	add_child(c)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_roads(c.city)
	await _traffic(c)
	await _walkers(c)
	await _drive(c)
	_radio(c)
	print("city: OK" if failures.is_empty() else "city: FAILED\n  " + "\n  ".join(failures))
	get_tree().quit(0 if failures.is_empty() else 1)


func _roads(city: City) -> void:
	var space := city.get_world_3d().direct_space_state
	var wrong := 0
	for e in city.map.edges:
		for k in int(e.length / 5):
			for o: float in [-0.35, 0.0, 0.35]:
				var at := e.at(k * 5.0)
				var p: Vector3 = at[0] + at[1].cross(Vector3.UP).normalized() * o * e.width
				var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.5, p - Vector3.UP * 2, 1)
				var hit := space.intersect_ray(q)
				wrong += int(hit.is_empty() or absf(hit.position.y - p.y) > 0.45)
				q.collision_mask = 2
				hit = space.intersect_ray(q)
				wrong += int(not hit.is_empty() and hit.collider is StaticBody3D)
	check("road points blocked or missing", wrong, 0, 3)
	check("kilometers of road", city.map.edges_total() / 1000, 18, 40)
	for n in city.map.nodes.size():
		if city.map.route(0, n).is_empty():
			failures.append("node %d can't be reached" % n)
	# The tunnel needs real land over it, and the quay must not be under water.
	check("land over the tunnel", city.height(city.map.edges.filter(func(e: CityMap.Edge) -> bool: return e.tunnel.x >= 0)[0].at(700)[0].x, -920), 8, 120)


func _traffic(c: Cruise) -> void:
	var t := c.traffic
	var moved := 0.0
	var crossings := 0
	var overlaps := 0
	var last := t.cabs.map(func(k: Traffic.Cab) -> Vector3: return k.body.global_position)
	var turning := {}
	for frame in 120 * 30:
		await get_tree().physics_frame
		if frame % 20 != 0:
			continue
		for i in t.cabs.size():
			var k := t.cabs[i]
			var step := k.body.global_position.distance_to(last[i])
			moved += step if step < 8.0 else 0.0
			last[i] = k.body.global_position
			# Entering on a light that's been red for a second is the one thing they must never do.
			var inside := not k.turning.is_empty()
			if inside and not turning.get(i, false) and k.turning[4] < 2.0:
				var e := c.city.map.edges[k.edge]
				if c.city.map.light(e.a if k.forward else e.b, k.turning[5], t.time) == 2 and c.city.map.light(e.a if k.forward else e.b, k.turning[5], t.time - 1.0) == 2:
					crossings += 1
			turning[i] = inside
			for j in range(i + 1, t.cabs.size()):
				overlaps += int(k.body.global_position.distance_to(t.cabs[j].body.global_position) < 1.6)
	check("average traffic speed (m/s)", moved / 30.0 / t.cabs.size(), 3.0, 16.0)
	check("red lights run", crossings, 0, 1)
	check("cars inside each other (per car-minute)", overlaps / 1.5 / t.cabs.size(), 0, 1.0)
	# A hit makes a cab loose, and it comes back later.
	t.knock(0, Vector3(20, 0, 0))
	await get_tree().physics_frame
	check("knocked car is loose", float(not t.cabs[0].body.freeze), 1, 1)
	t.receive(1.0, PackedFloat32Array([1, 2, 3]))
	check("bad traffic packet ignored", t._shown.size(), 0, 0)


func _walkers(c: Cruise) -> void:
	var w := c.walkers
	for i in 200:
		w._process(0.05)
	var here := w._people.filter(func(p: Variant) -> bool: return p != null)
	check("people about", here.size(), 15, 44)
	# Charge straight at one.
	var who: Array = here[0]
	var at: Vector3 = who[6]
	var i := w._people.find(who)
	c.car.reset(Transform3D(Basis.IDENTITY, at + Vector3(0, 0.3, 30)))
	c.car.freeze = true
	var closest := INF
	for k in 60:
		c.car.global_position = at + Vector3(0, 0.3, 30 - k)
		c.car.linear_velocity = Vector3(0, 0, -20)
		w._process(0.05)
		if w._people[i] == null:
			break
		var p: Vector3 = w._people[i][6]
		closest = minf(closest, maxf(Vector2(p.x - c.car.global_position.x, p.z - c.car.global_position.z).length(), p.y))
	check("pedestrian kept clear by (m)", closest, 1.5, 100)
	c.car.freeze = false


func _drive(c: Cruise) -> void:
	c.traffic.set_amount(0)
	c.summon_goose()
	check("goose appears", float(c._goose != null), 1, 1)
	if c._goose == null:
		return
	var goose := c._goose
	var fastest := 0.0
	var won := false
	c.car.reset(Transform3D(Basis.IDENTITY, Vector3(0, 0.4, 150)))
	for frame in 120 * 150:
		await get_tree().physics_frame
		if not is_instance_valid(goose) or c._goose == null:
			won = true
			break
		fastest = maxf(fastest, goose.speed)
	check("goose finishes the race", float(won), 1, 1)
	check("goose top speed (m/s)", fastest, 15, 60)
	check("goose haunts the next song", float(RhythmRun.goose_remix), 1, 1)
	RhythmRun.goose_remix = false


func _radio(c: Cruise) -> void:
	c.radio.tune(1)
	check("radio plays", float(c.radio.clock != null and c.radio.key != ""), 1, 1)
	c.radio.follow(["nonsense", 1.0, 0.0, "Secret song"])
	check("unknown song falls back to an included one", float(Library.INCLUDED.has(c.radio.key)), 1, 1)
	c.radio.follow([5, "x"])
	c.radio.tune(0)
	check("radio off", float(c.radio.clock == null), 1, 1)
	for h in 48:
		c.air.set_hour(h / 2.0, h % 4)
