class_name Raceway
extends DrivePlace
## Halcyon Raceway: free laps, time trials against your own ghost, drift trials, and races with AI or friends.

enum Mode { FREE, TIME, DRIFT, RACE }

const NAMES := ["Free laps", "Time trial", "Drift trial", "Race"]
const RIVALS := ["Vesper", "Kit Moss", "Dr. Plum", "Ottoline", "Rook"]

static var reverse := false
static var laps := 3
static var skill := 1 ## 0 friendly, 1 fair, 2 fast.

var circuit := Circuit.new(reverse)
var map := Minimap.new()
var mode := Mode.FREE
var lap := 0
var lap_time := 0.0
var race_time := 0.0
var lap_style := 0
var lap_dirty := false
var done := false
var countdown := 0.0
var running := false
var results := {} ## name -> time or style
var rivals: Array[AiCar] = []
var _index := 0
var _gate := 0 ## Quarters of the lap passed, in order.
var _tape := Recording.new()
var _ghost: Recording
var _ghost_car: Car
var _board := Ui.label("", 20)
var _wait := 0.0
var _slide_before := 0
var _shared_start := 0.0
## For story missions: called with (place, total) when a race ends.
var on_result := Callable()
var rival_builds: Array = [] ## [name, CarBuild, skill] to race instead of the usual field.


func _init() -> void:
	title = "Halcyon Raceway"


func start_at() -> Transform3D:
	var slot: int = Net.players.get(Net.me(), {slot = 0}).slot if Net.online() else 0
	return _grid(slot)


func _grid(slot: int) -> Transform3D:
	return circuit.place(-3 - slot * 2, 2.4 if slot % 2 == 0 else -2.4)


func _build() -> void:
	_scene()
	map.add_road(circuit.points, 12)
	map.add_road([circuit.points[-1], circuit.points[0]], 12)
	map.car = car
	layer.add_child(map)
	_board.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_board.position = Vector2(30, 26)
	layer.add_child(_board)
	actions = {"Sessions": choose}
	Net.world_event.connect(_on_event)
	car.crashed.connect(func(_s: float, _p: Vector3) -> void: lap_dirty = true)


func _ready() -> void:
	super()
	_index = circuit.nearest(car.global_position)
	if others:
		map.friends.assign(others.cars.values())
		Net.roster_changed.connect(func() -> void: map.friends.assign(others.cars.values()))
	hud.say("Halcyon Raceway\nTab / Start, then Sessions: trials and races", 5)


func choose() -> void:
	var can := not Net.online() or Net.hosting()
	if not can:
		show_card(["The host starts sessions."], {"Back": func() -> void: pass})
		return
	var row := Ui.row([Ui.options(["Forward", "Reverse"], int(reverse), func(i: int) -> void: reverse = i == 1),
		Ui.options(["1 lap", "3 laps", "5 laps"], [1, 3, 5].find(laps), func(i: int) -> void: laps = [1, 3, 5][i])])
	if not Net.online():
		row.add_child(Ui.options(["Friendly rivals", "Fair rivals", "Fast rivals"], skill, func(i: int) -> void: skill = i))
	var what := {}
	if Net.online():
		what = {"Race": _announce.bind(Mode.RACE), "Drift battle": _announce.bind(Mode.DRIFT)}
	else:
		for m in [Mode.RACE, Mode.TIME, Mode.DRIFT, Mode.FREE]:
			what[NAMES[m]] = open.bind(m)
	what["Back"] = func() -> void: pass
	show_card([Ui.label("Sessions", 30), row], what)


## Starts again on a fresh track, in the chosen direction.
func open(what: Mode) -> void:
	var next := Raceway.new()
	next.mode = what
	next.on_result = on_result
	next.rival_builds = rival_builds
	next.ready.connect(next.begin.bind(what))
	Game.show_screen(next)


func begin(what: Mode) -> void:
	mode = what
	lap = 0
	race_time = 0.0
	done = false
	results = {}
	slide_total = 0
	_slide_before = 0
	lap_style = 0
	_gate = 0
	running = false
	countdown = 3.5
	if Net.online():
		car.reset(_grid(Net.players[Net.me()].slot))
	elif mode == Mode.RACE:
		_field()
		car.reset(_grid(rivals.size()))
	else:
		car.reset(_grid(0))
	_index = circuit.nearest(car.global_position)
	if mode == Mode.TIME:
		_load_ghost()
	rig.snap()


func _field() -> void:
	var list := rival_builds
	if list.is_empty():
		for i in RIVALS.size():
			list.append([RIVALS[i], CarBuild.stock(["proto", "hatch", "sports", "sedan", "muscle"][i]), [0.72, 0.9, 1.1][skill] * (1.0 - i * 0.025)])
	for i in list.size():
		var r := AiCar.new(list[i][1], list[i][0])
		add_child(r)
		r.driver.follow(circuit.points, true)
		r.driver.skill = list[i][2]
		r.driver.lane = [-2.2, 2.2, -0.8, 1.4, 0.3][i % 5]
		r.reset(_grid(i))
		r.driver.index = posmod(-3 - i * 2, circuit.points.size())
		r.driver.laps = -1
		r.go = false
		rivals.append(r)
	map.friends.assign(rivals)


func _ghost_path() -> String:
	return "user://scores/raceway-%s.ghost" % ("reverse" if reverse else "forward")


func _key(what: String) -> String:
	return "%s_%s" % [what, "reverse" if reverse else "forward"]


func _load_ghost() -> void:
	_ghost = Recording.open(_ghost_path())
	if _ghost and _ghost_car == null:
		_ghost_car = Car.new()
		_ghost_car.puppet = true
		_ghost_car.build = CarBuild.from_dict(Garage.build.to_dict())
		add_child(_ghost_car)
		var shell := CarBody.new()
		shell.effects = false
		_ghost_car.add_child(shell)
		shell.fade(0.72)


func _physics_process(dt: float) -> void:
	super(dt)
	if countdown > 0.0:
		var before := ceili(countdown)
		countdown = countdown - dt if _shared_start == 0.0 else _shared_start - Net.now()
		car.linear_velocity = Vector3(0, minf(car.linear_velocity.y, 0.0), 0)
		if ceili(countdown) != before and countdown > 0.0:
			Game.sfx.play("count")
			hud.say(str(ceili(countdown)), 0.6)
		if countdown <= 0.0:
			countdown = 0.0
			_shared_start = 0.0
			running = true
			lap_time = 0.0
			Game.sfx.play("count", 2.0)
			hud.say("Go", 0.8)
			for r in rivals:
				r.go = true
		return
	_index = circuit.nearest(car.global_position, _index)
	var off := Vector2(car.global_position.x - circuit.points[_index].x, car.global_position.z - circuit.points[_index].z).length()
	if off > 60.0:
		_index = circuit.nearest(car.global_position)
	car.surface_grip = 1.0 if off < Circuit.HALF + 1.2 else 0.62
	if off > Circuit.HALF + 2.0:
		lap_dirty = true
		if mode == Mode.DRIFT:
			slide = 0.0 # Sliding on the grass earns nothing.
	lap_time += dt
	if running:
		race_time += dt
	_laps()
	if mode == Mode.TIME or mode == Mode.FREE:
		_tape.capture(lap_time, car)
		if _ghost and _ghost_car:
			_ghost_car.visible = lap > 0 and lap_time < _ghost.end()
			if _ghost_car.visible:
				_ghost.show(lap_time, _ghost_car)
	_run_rivals()
	_wait -= dt
	if _wait <= 0.0:
		_wait = 0.1
		_show_board()


## A lap counts when all four quarters are passed in order.
func _laps() -> void:
	var quarter := _index * 4 / circuit.points.size()
	if quarter == (_gate % 4) + 1 and quarter < 4:
		_gate += 1
	if quarter == 0 and (_gate == 3 or lap == 0 and _index < 10):
		if lap > 0:
			_lap_done()
		_gate = 0
		lap += 1
		lap_time = 0.0
		lap_dirty = false
		_tape = Recording.new()
		_slide_before = slide_total


func _lap_done() -> void:
	lap_style = slide_total - _slide_before
	var text := clock_text(lap_time)
	if mode == Mode.DRIFT:
		text = "%d style" % lap_style
		if lap_style > Progress.read(_key("drift"), 0):
			Progress.write(_key("drift"), lap_style)
			text += "   Best yet!"
	elif not done:
		var best: float = Progress.read(_key("lap"), 0.0)
		if best == 0.0 or lap_time < best:
			Progress.write(_key("lap"), lap_time)
			text += "   Best lap!"
			if mode == Mode.TIME or mode == Mode.FREE:
				DirAccess.make_dir_recursive_absolute("user://scores")
				_tape.save(_ghost_path())
				if mode == Mode.TIME:
					_load_ghost()
	hud.say(text, 3)
	if not done and (mode == Mode.RACE and lap >= laps or mode == Mode.DRIFT and Net.online() and lap >= laps):
		_finish()


func _finish() -> void:
	done = true
	if Net.online():
		Net.tell("done", [race_time if mode == Mode.RACE else float(slide_total)])
		return
	results["You"] = race_time
	var place := results.size()
	Garage.earn(50.0 / place)
	var lines: Array = [Ui.label(["First!", "Second", "Third", "Fourth", "Fifth", "Sixth"][mini(place - 1, 5)], 48, Ui.WARM)]
	for named: String in results:
		lines.append("%d.  %s   %s" % [lines.size(), named, clock_text(results[named])])
	if on_result.is_valid():
		show_card(lines, {"Continue": on_result.bind(place, rivals.size() + 1)})
	else:
		show_card(lines, {"Again": open.bind(Mode.RACE), "Keep driving": func() -> void: pass, "Leave": Game.leave_screen})


func _run_rivals() -> void:
	for r in rivals:
		# Gentle catch-up keeps races close without feeling fake.
		var lead := r.driver.progress(circuit.length) - ((lap - 1) * circuit.length + _index * Circuit.STEP)
		r.hurry = clampf(1.0 - lead * 0.0006, 0.94, 1.05)
		if r.driver.laps >= laps and not results.has(r.title):
			results[r.title] = race_time
			r.hurry = 0.6


func _show_board() -> void:
	var lines := []
	if mode == Mode.RACE and not Net.online():
		var mine := (lap - 1) * circuit.length + _index * Circuit.STEP
		var ahead := rivals.filter(func(r: AiCar) -> bool: return r.driver.progress(circuit.length) > mine).size()
		lines.append("Position %d of %d" % [ahead + 1, rivals.size() + 1])
	if mode != Mode.FREE and mode != Mode.TIME:
		lines.append("Lap %d of %d" % [clampi(lap, 1, laps), laps])
	lines.append(clock_text(lap_time) if lap > 0 else "--:--.--")
	if mode == Mode.DRIFT:
		lines.append("Style %d" % (slide_total - _slide_before + int(slide)))
		lines.append("Best lap %d" % Progress.read(_key("drift"), 0))
	else:
		var best: float = Progress.read(_key("lap"), 0.0)
		if best > 0.0:
			lines.append("Best %s" % clock_text(best))
	_board.text = "\n".join(lines)


static func clock_text(t: float) -> String:
	return "%d:%05.2f" % [int(t) / 60, fmod(t, 60.0)]


# With friends

func _announce(what: Mode) -> void:
	Net.tell("session", [int(what), reverse, laps, Net.now() + 6.0])


func _on_event(id: int, kind: String, data: Array) -> void:
	if kind == "session" and id == 1 and data.size() == 4 and data[0] is int and data[1] is bool and data[2] is int and data[3] is float:
		laps = clampi(data[2], 1, 20)
		var what := clampi(data[0], 0, 3) as Mode
		if data[1] != reverse or circuit.points[1].distance_to(Circuit.new(data[1]).points[1]) > 1.0:
			# The other direction uses the same ground; only the line and grid flip.
			reverse = data[1]
			circuit = Circuit.new(reverse)
		close_card()
		begin(what)
		_shared_start = clampf(data[3], Net.now(), Net.now() + 10.0)
	elif kind == "done" and data.size() == 1 and data[0] is float and Net.players.has(id) and not results.has(Net.players[id].name):
		# Nobody can lap faster than the best car could, whatever their game says.
		var fair: bool = is_finite(data[0]) and (data[0] > circuit.length * laps / 75.0 if mode == Mode.RACE else data[0] >= 0.0 and data[0] < 60000.0 * laps)
		if not fair:
			return
		results[Net.players[id].name] = data[0]
		var order := results.keys()
		order.sort_custom(func(a: String, b: String) -> bool: return results[a] < results[b] if mode == Mode.RACE else results[a] > results[b])
		var lines: Array = [Ui.label("Results" if results.size() >= Net.players.size() else "Results so far", 30)]
		for named: String in order:
			lines.append("%d.  %s   %s" % [lines.size(), named, clock_text(results[named]) if mode == Mode.RACE else str(int(results[named]))])
		if done:
			show_card(lines, {"Close": func() -> void: pass})


# The place itself

func _scene() -> void:
	var land := CarBody.material(Color("65703f"), 0, 1)
	var grid := 5.0
	var nx := int(Circuit.AREA.size.x / grid) + 1
	var nz := int(Circuit.AREA.size.y / grid) + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in nz:
		for x in nx:
			var p := Circuit.AREA.position + Vector2(x, z) * grid
			st.add_vertex(Vector3(p.x, Circuit.height(p.x, p.y), p.y))
	for z in nz - 1:
		for x in nx - 1:
			var v := z * nx + x
			for i: int in [v, v + 1, v + nx, v + 1, v + nx + 1, v + nx]:
				st.add_index(i)
	st.generate_normals()
	var mesh := st.commit()
	_node(mesh, land)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	ground.add_child(shape)
	add_child(ground)

	var road := ShaderMaterial.new()
	road.shader = preload("res://raceway/track_surface.gdshader")
	_ribbon([-Circuit.HALF - 1.2, -Circuit.HALF, -Circuit.HALF / 2, 0.0, Circuit.HALF / 2, Circuit.HALF, Circuit.HALF + 1.2], road)
	_walls()
	_gantry()
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var spots: Array[Transform3D] = []
	var crown := SphereMesh.new()
	crown.radius = 2.2
	crown.height = 5.5
	crown.radial_segments = 9
	crown.rings = 5
	for i in 420:
		var x := rng.randf_range(-460, 460)
		var z := rng.randf_range(-320, 320)
		var p := Vector3(x, Circuit.height(x, z), z)
		if p.distance_to(circuit.points[circuit.nearest(p)]) > 24.0:
			spots.append(Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(0.7, 1.6)), p + Vector3.UP * 2.0))
	add_child(Scenery.scatter(crown, CarBody.material(Color("4f6b35"), 0, 1), spots))


func _node(mesh: Mesh, mat: Material) -> void:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	add_child(m)


func _ribbon(across: Array, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := circuit.points.size()
	var w := across.size()
	for i in n + 1:
		var s := circuit.side(i % n)
		for x: float in across:
			var p := circuit.points[i % n] + s * x
			p.y = Circuit.height(p.x, p.z) + 0.05
			st.set_uv(Vector2(x, i * Circuit.STEP))
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
	for i in n:
		for j in w - 1:
			var v := i * w + j
			for k: int in [v, v + w, v + 1, v + 1, v + w, v + w + 1]:
				st.add_index(k)
	_node(st.commit(), mat)


## Tire walls well back from the road, left out where another part of the track is too close.
func _walls() -> void:
	var spots: Array[Transform3D] = []
	var body := StaticBody3D.new()
	body.collision_layer = 2
	add_child(body)
	var size := Vector3(0.9, 1.1, Circuit.STEP * 1.25)
	for i in circuit.points.size():
		for side: float in [-1.0, 1.0]:
			var at := circuit.place(i, side * 17.0)
			if at.origin.distance_to(circuit.points[circuit.nearest(at.origin)]) < 15.5:
				continue
			at.origin.y = Circuit.height(at.origin.x, at.origin.z) + 0.45
			spots.append(at)
			var c := CollisionShape3D.new()
			c.shape = BoxShape3D.new()
			c.shape.size = size
			c.transform = at
			body.add_child(c)
	add_child(Scenery.scatter(Scenery.box(size), CarBody.material(Color("d8d2c6"), 0, 0.9), spots))


func _gantry() -> void:
	var steel := CarBody.material(Color("2a2d31"), 0.6, 0.5)
	var at := circuit.place(0)
	for x: float in [-9.0, 9.0]:
		var post := MeshInstance3D.new()
		post.mesh = Scenery.box(Vector3(0.4, 7, 0.4))
		post.material_override = steel
		post.transform = at.translated_local(Vector3(x, 3.1, 0))
		add_child(post)
	var beam := MeshInstance3D.new()
	beam.mesh = Scenery.box(Vector3(18.4, 1.0, 0.6))
	beam.material_override = ShaderMaterial.new()
	beam.material_override.shader = preload("res://world/lamp.gdshader")
	beam.transform = at.translated_local(Vector3(0, 6.4, 0))
	add_child(beam)
