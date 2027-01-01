class_name StoryDrive
extends Cruise
## Story chapters that happen on Halcyon's streets.

const REACH := 15.0
const BOXED_IN := 4.0

var chapter := 0
var plan := {}
var line := PackedVector3Array()
var gates: Array[Vector3] = []
var at_gate := 0
var hits := 0
var left := 0.0
var over := false
var rival: AiCar
var rival_done := false
var boxed := 0.0
var _arches: Array[MeshInstance3D] = []
var _goal_text := Ui.label("", 20)
var _mix: AudioStreamSynchronized
var _mood := 0.0


func _build() -> void:
	plan = Story.CHAPTERS[chapter]
	look = plan.sky
	title = plan.title
	super()
	host.quiet = true
	_goose_wait = INF
	actions = {"Restart chapter": Story.start.bind(chapter), "Back to the story": func() -> void: Game.show_screen(StoryScreen.new())}
	for d: String in CityMap.DISTRICTS:
		city.set_life(d, 1.0 if Story.awake(d, chapter) else 0.08)
	if plan.has("stops"):
		line = city.map.line(plan.stops.map(city.map.nearest_node))
		map.route = line
		_set_gates()
	left = plan.get("time", 0.0)
	_goal_text.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_goal_text.position = Vector2(30, 26)
	layer.add_child(_goal_text)


## The player picks nothing here but the sound and the car's settings.
func _options() -> Control:
	return null


func start_at() -> Transform3D:
	if line.is_empty():
		return _on_road(plan.start)
	var from := _head_start()
	var ahead := (line[from + 2] - line[from]).normalized()
	return Transform3D(Basis.looking_at(ahead), line[from].lerp(line[from + 1], 0.5) + ahead.cross(Vector3.UP).normalized() * 2.6 + Vector3.UP * 0.4)


## In an escape you begin some way along the route, with the chasers on the road behind you.
func _head_start() -> int:
	var i := 0
	while plan.kind == "escape" and line[i].distance_to(line[0]) < 55.0:
		i += 1
	return i


func _ready() -> void:
	super()
	set_convoy(0, false)
	if plan.kind == "finale":
		_mix = AudioStreamSynchronized.new()
		_mix.stream_count = Story.ORDER.size()
		for i in Story.ORDER.size():
			var part: AudioStreamOggVorbis = load("res://music/stems/%s.ogg" % Story.ORDER[i]).duplicate()
			part.loop = true
			_mix.set_sync_stream(i, part)
			_mix.set_sync_stream_volume(i, -60.0)
		radio.play_only(plan.song, _mix, 116.0)
	else:
		radio.play_only(plan.song)
	radio.drift_only = plan.kind == "drift"
	if plan.has("rival"):
		rival = AiCar.new(CarBuild.stock(plan.car), plan.rival)
		add_child(rival)
		rival.driver.follow(line)
		rival.driver.skill = plan.skill
		rival.driver.lane = -2.4
		rival.driver.top = plan.get("top", 90.0)
		rival.driver.place(rival, 0)
		var with: Array[Node3D] = [rival]
		traffic.friends = with
		walkers.friends = with
		map.friends = with
	elif plan.kind == "escape":
		chase = plan.chase
		set_convoy(plan.chasers, false)
		_trail = line.slice(0, _head_start() + 1)
		for i in _convoy.size():
			_convoy[i].driver.follow(_trail)
			_convoy[i].driver.place(_convoy[i], i * 2)
	host.say(plan.lines)


func _set_gates() -> void:
	if plan.kind == "beat":
		var long := 0.0
		for i in line.size() - 1:
			long += line[i].distance_to(line[i + 1])
		var every: float = long / plan.gates
		var gone := 0.0
		for i in line.size() - 1:
			gone += line[i].distance_to(line[i + 1])
			if gone >= every * (gates.size() + 1) - 6.0 and gates.size() < plan.gates:
				gates.append(line[i])
	else:
		for s: Vector3 in plan.stops.slice(1):
			gates.append(city.map.nodes[city.map.nearest_node(s)])
	if plan.kind in ["duel", "escape"]:
		gates = [gates[-1]]
	for g in gates:
		var best := 0
		for i in line.size() - 1:
			if line[i].distance_squared_to(g) < line[best].distance_squared_to(g):
				best = i
		var arch := MeshInstance3D.new()
		arch.mesh = _arch()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		arch.material_override = mat
		# Where the route turns back on itself, the points either side are the same.
		var ahead := line[mini(best + 1, line.size() - 1)] - line[maxi(best - 1, 0)]
		if ahead.length() < 0.5:
			ahead = line[best] - line[maxi(best - 1, 0)] if best > 0 else Vector3.FORWARD
		arch.transform = Transform3D(Basis.looking_at(ahead), g)
		add_child(arch)
		_arches.append(arch)


static func _arch() -> ArrayMesh:
	var st := SurfaceTool.new()
	for part: Array in [[Vector3(0.3, 7, 0.3), Vector3(-8.5, 3.5, 0)], [Vector3(0.3, 7, 0.3), Vector3(8.5, 3.5, 0)], [Vector3(17.3, 0.3, 0.3), Vector3(0, 7, 0)]]:
		st.append_from(Scenery.box(part[0]), 0, Transform3D(Basis.IDENTITY, part[1]))
	return st.commit()


## Delivery windows: open for two beats, shut for two.
func window_open() -> bool:
	return fposmod(beat_now(), 4.0) < 2.0


func beat_now() -> float:
	return radio.beat


func _physics_process(dt: float) -> void:
	super(dt)
	if over:
		return
	if plan.kind == "drift":
		if slide_total >= plan.need:
			_end(true)
	else:
		_pass_gates()
	if left > 0.0 and not over:
		left -= dt
		if left <= 0.0:
			_end(false, "Out of time.")
	if rival and not over:
		_drive_rival(dt)
	if chase > 0.0 and not over:
		var close := _convoy.any(func(c: AiCar) -> bool: return c.global_position.distance_to(car.global_position) < 9.0)
		boxed = maxf(boxed + (dt if close else -dt * 0.7), 0.0)
		if boxed > BOXED_IN:
			_end(false, "Boxed in, very politely.")


func _pass_gates() -> void:
	# Any later gate counts too, so a missed one never sends you back. Collections and the finale need every one.
	var last := gates.size() if plan.kind == "beat" else at_gate + 1
	for i in range(at_gate, mini(last, gates.size())):
		if Vector2(car.global_position.x - gates[i].x, car.global_position.z - gates[i].z).length() > (REACH if plan.kind != "beat" else 9.0):
			continue
		at_gate = i + 1
		if plan.kind == "beat":
			var good := window_open()
			hits += int(good)
			Game.sfx.play("perfect" if good else "tick")
			hud.say("Delivered" if good else "Shut!", 1.0)
		else:
			hits += 1
			Game.sfx.play("perfect")
		if plan.kind == "finale":
			_mood = minf(_mood + 1.0 / gates.size(), 1.0)
			for d in Story.ORDER.size():
				if CityMap.district_at(gates[i].x, gates[i].z) == Story.ORDER[d] or i == gates.size() - 1:
					_join(d)
		if at_gate >= gates.size():
			_end(hits >= plan.get("need", 0), "%d of %d. Cold noodles." % [hits, gates.size()])
		return


## A district's sound joins the finale and its windows light up.
func _join(d: int) -> void:
	if _mix.get_sync_stream_volume(d) > -30.0:
		return
	create_tween().tween_method(func(v: float) -> void: _mix.set_sync_stream_volume(d, v), -24.0, 0.0, 1.5)
	city.set_life(Story.ORDER[d], 1.3)
	hud.say("%s joins in" % CityMap.DISTRICTS[Story.ORDER[d]].name, 2.0)


func _drive_rival(dt: float) -> void:
	var gap := rival.driver.index - _my_index()
	var catch_up := clampf(1.0 - gap * 0.008, 0.5, 1.15)
	match plan.style:
		"patient": # The same calm pace whatever you do.
			catch_up = lerpf(catch_up, 1.0, 0.3)
		"chaotic": # All over the road, sometimes brilliant.
			rival.driver.lane = sin(traffic.time * 0.9) * 3.2
			catch_up *= 1.0 + 0.22 * sin(traffic.time * 0.37)
		"perfect": # Always exactly beside you, until the end.
			catch_up = clampf(1.0 - gap * 0.02, 0.5, 1.25)
	rival.hurry = move_toward(rival.hurry, catch_up, dt)
	if plan.kind == "duel" and (rival.driver.finished() or rival.global_position.distance_to(gates[-1]) < REACH):
		_end(false, "%s got there first." % plan.rival)


var _mine := 0


func _my_index() -> int:
	while _mine < line.size() - 1 and line[_mine + 1].distance_squared_to(car.global_position) <= line[_mine].distance_squared_to(car.global_position):
		_mine += 1
	# After a shortcut, look further along the line.
	if line[_mine].distance_to(car.global_position) > 60.0:
		for i in line.size():
			if line[i].distance_squared_to(car.global_position) < line[_mine].distance_squared_to(car.global_position):
				_mine = i
	return _mine


func _end(won: bool, why := "") -> void:
	over = true
	chase = 0.0
	radio.drift_only = false
	for c in _convoy:
		c.go = false
	if won:
		for d: String in CityMap.DISTRICTS:
			if Story.awake(d, chapter + 1):
				city.set_life(d, 1.0)
		host.say(plan.after)
		Game.sfx.play("perfect", 0.75)
	hud.say("Chapter cleared" if won else why, 4)
	# Time to take it in, then a choice.
	await get_tree().create_timer(3.0 if not won else 6.0, false).timeout
	if not is_inside_tree():
		return
	var choices := {"Continue" if won else "Back to the story": Story.finish.bind(chapter, won), "Again": Story.start.bind(chapter)}
	if not won:
		choices = {"Try again": Story.start.bind(chapter), "Back to the story": Story.finish.bind(chapter, false)}
	show_card([Ui.label(plan.title, 30), "Chapter cleared" if won else why], choices)


func _process(dt: float) -> void:
	super(dt)
	walkers.crowd = city.life.get(district, 1.0)
	if plan.kind == "finale": # The sun comes up as the city wakes.
		hour = move_toward(hour, 4.9 + 2.6 * _mood, dt * 0.05)
	for i in _arches.size():
		var color := Color("ffb36b") if plan.kind != "beat" or window_open() else Color("55606e")
		_arches[i].visible = i >= at_gate and i < at_gate + (2 if plan.kind != "beat" else 3)
		(_arches[i].material_override as StandardMaterial3D).albedo_color = Color(color, 0.95 if i == at_gate else 0.4)
	if at_gate < gates.size():
		map.marks = {gates[at_gate]: Color("ffb36b")}
	var lines := [Story.goal_text(plan)]
	match plan.kind:
		"drift":
			lines.append("Style %d" % (slide_total + int(slide)))
		"beat":
			lines.append("Delivered %d     window %d of %d" % [hits, mini(at_gate + 1, gates.size()), gates.size()])
		"gates", "finale":
			lines.append("%d of %d" % [hits, gates.size()])
		"duel":
			lines.append("Ahead" if rival and _mine >= rival.driver.index else "Behind")
		"escape":
			if boxed > 0.3:
				lines.append("Boxed in %d%%" % (boxed / BOXED_IN * 100))
	if left > 0.0:
		lines.append("%d s left" % ceili(left))
	_goal_text.text = "\n".join(lines)
