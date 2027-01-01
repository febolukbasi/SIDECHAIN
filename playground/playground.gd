class_name Playground
extends DrivePlace
## An abandoned airfield full of toys. Build your own layout, bend the rules of physics,
## bowl with your car, and play party games with friends.

enum Game_ { NONE, TAG, SUMO, FOOTBALL, BOWLING }

const GAMES := ["Free play", "Tag", "Sumo", "Car football", "Bowling"]
const TAG_TIME := 120.0
const ALLEY := Vector3(0, 0, 150) ## Foul line; pins are 70 m further toward -Z.
const RING_AT := Vector3(-150, 0, -120)
const PITCH_AT := Vector3(160, 0, -40)
const STOCK := [["Ramp", 40, 40, 0], ["Big ramp", 70, 40, 0], ["Loop", 40, -60, 0], ["Cone row", -40, 40, 0], ["Cone row", -52, 40, 0], ["Box stack", 20, 0, 0],
	["Bowl", -140, 60, 0], ["Moving platform", 90, 90, 0], ["Wet patch", -50, -50, 0], ["Ball", -20, -30, 0], ["Box stack", 70, 5, 0]]

static var gravity := 1.0
static var grip := 1.0
static var power := 1.0

var toys := [] ## [record, node]
var building := false
var pick := 0
var turn := 0.0
var playing := Game_.NONE
var score := {} ## name or id -> points
var it := 0
var left_time := 0.0
var _ghost: Node3D
var _board := Ui.label("", 20)
var _wait := 0.0
var _tag_rest := 0.0
var _ball: RigidBody3D
var _ball_goal := Vector3.ZERO
var _out := {}
var _frames := [] ## Bowling: pins per ball.
var _pins: Node3D
var _rolled := false
var _roll_wait := 0.0
var _painter := DriftPaint.new()


func _init() -> void:
	title = "Airfield playground"


func start_at() -> Transform3D:
	var slot: int = Net.players.get(Net.me(), {slot = 0}).slot if Net.online() else 0
	return Transform3D(Basis.IDENTITY, Vector3(slot * 5.0, 0.4, 80))


func _build() -> void:
	var ground := ShaderMaterial.new()
	ground.shader = preload("res://world/asphalt.gdshader")
	var base := Toys._solid(self, Scenery.box(Vector3(700, 2, 700)), Vector3(0, -1, 0), Color.WHITE, 1, null)
	(base.get_child(0) as MeshInstance3D).material_override = ground
	for i in 4:
		var spin := Basis(Vector3.UP, i * PI / 2)
		var wall := Toys._solid(self, Scenery.box(Vector3(700, 3, 1)), spin * Vector3(0, 1.5, 350), Color("b9aea4"), 2)
		wall.basis = spin
	_hangars()
	_alley()
	_fixed("Sumo ring", RING_AT, 0)
	_fixed("Ramp", RING_AT + Vector3(0, 0, Toys.RING + 8), 0).scale = Vector3(1, Toys.RING_HIGH / 1.6, 1.6)
	_fixed("Goal", PITCH_AT + Vector3(0, 0, -45), 180)
	_fixed("Goal", PITCH_AT + Vector3(0, 0, 45), 0)
	add_child(_painter)
	_painter.cars[car] = Color("ffb36b")
	load_layout(STOCK)
	_board.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_board.position = Vector2(30, 26)
	layer.add_child(_board)
	actions = {"Build": _start_building, "Games": _choose_game, "Layouts": _choose_layout}
	Net.world_event.connect(_on_event)
	_set_gravity()


func _ready() -> void:
	super()
	if others:
		others.solid = true
		Net.roster_changed.connect(_greet)
	hud.say("Airfield\nTab / Start: build, games, gravity and grip", 5)


func _exit_tree() -> void:
	super()
	PhysicsServer3D.area_set_param(get_world_3d().space, PhysicsServer3D.AREA_PARAM_GRAVITY, 9.8)


func _set_gravity() -> void:
	PhysicsServer3D.area_set_param(get_world_3d().space, PhysicsServer3D.AREA_PARAM_GRAVITY, 9.8 * gravity)


func _fixed(kind: String, at: Vector3, degrees: float) -> Node3D:
	var n := Toys.make(kind)
	n.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(degrees)), at)
	add_child(n)
	return n


func _hangars() -> void:
	for i in 3:
		var at := Vector3(-270 + i * 10, 0, -240 + i * 150)
		var rows := []
		for k in 2:
			var row := []
			for j in 13:
				var a := PI * j / 12
				row.append(at + Vector3((k - 0.5) * 60, sin(a) * 15, cos(a) * 22))
			rows.append(row)
		Toys._solid(self, Toys._strip(rows), Vector3.ZERO, Color("8fa0a0"), 3)


func _alley() -> void:
	var wood := CarBody.material(Color("c08a52"), 0.05, 0.25)
	var lane := MeshInstance3D.new()
	lane.mesh = Scenery.box(Vector3(12, 0.04, 92))
	lane.material_override = wood
	lane.position = ALLEY + Vector3(0, 0.0, -36)
	add_child(lane)
	for x: float in [-7.0, 7.0]:
		Toys._solid(self, Scenery.box(Vector3(0.8, 1.0, 92)), ALLEY + Vector3(x, 0.5, -36), Color("3c4650"), 2)
	_set_pins()


func _set_pins() -> void:
	if _pins:
		_pins.queue_free()
	_pins = Toys.make("Bowling pins")
	_pins.position = ALLEY + Vector3(0, 0, -68)
	add_child(_pins)


func _options() -> Control:
	if Net.online() and not Net.hosting():
		return Ui.label("The host sets gravity, grip and games.", 18, Color(1, 1, 1, 0.6))
	var rows := []
	for what: Array in [["Gravity", 0.15, 2.0, gravity, func(v: float) -> void: gravity = v], ["Grip", 0.15, 1.6, grip, func(v: float) -> void: grip = v], ["Speed", 0.5, 3.0, power, func(v: float) -> void: power = v]]:
		var s := HSlider.new()
		s.min_value = what[1]
		s.max_value = what[2]
		s.step = 0.05
		s.value = what[3]
		s.custom_minimum_size = Vector2(260, 30)
		var number := Ui.label("%.2f" % what[3])
		s.value_changed.connect(func(v: float) -> void:
			what[4].call(v)
			number.text = "%.2f" % v
			_set_gravity()
			if Net.hosting():
				Net.tell("rules", [gravity, grip, power]))
		var l := Ui.label(what[0])
		l.custom_minimum_size.x = 90
		rows.append(Ui.row([l, s, number]))
	var paint := CheckButton.new()
	paint.text = "Drift painting"
	paint.toggled.connect(func(on: bool) -> void: _painter.on = on)
	rows.append(paint)
	return Ui.column(rows)


# Building

func place_toy(record: Array) -> void:
	if toys.size() >= Toys.LIMIT:
		hud.say("That's as many toys as fit")
		return
	var n := _fixed(record[0], Vector3(record[1], 0, record[2]), record[3])
	toys.append([record, n])


func load_layout(list: Array) -> void:
	for t: Array in toys:
		t[1].queue_free()
	toys = []
	for r: Array in Toys.clean(list):
		place_toy(r)


func layout() -> Array:
	return toys.map(func(t: Array) -> Array: return t[0])


func _start_building() -> void:
	pause.close()
	building = true
	_show_pick()
	hud.say("Camera buttons pick, gears turn, horn places, repair removes, menu ends", 6)


func _stop_building() -> void:
	building = false
	if _ghost:
		_ghost.queue_free()
		_ghost = null


func _show_pick() -> void:
	if _ghost:
		_ghost.queue_free()
	_ghost = Toys.make(Toys.KINDS[pick])
	# A preview only: nothing in it may touch anything.
	_ghost.process_mode = PROCESS_MODE_DISABLED
	for n in _ghost.find_children("*", "CollisionObject3D", true, false):
		n.collision_layer = 0
		n.collision_mask = 0
		if n is RigidBody3D:
			n.freeze = true
			n.remove_from_group("balls")
			n.remove_from_group("pins")
	for n in _ghost.find_children("*", "MeshInstance3D", true, false):
		n.transparency = 0.5
	add_child(_ghost)


func _spot() -> Array:
	var ahead := -car.global_basis.z
	ahead.y = 0
	var far: float = {"Bowl": 48.0, "Sumo ring": 34.0, "Big ramp": 20.0, "Moving platform": 24.0, "Loop": 18.0}.get(Toys.KINDS[pick], 13.0)
	var at := car.global_position + ahead.normalized() * far
	return [Toys.KINDS[pick], snappedf(at.x, 1.0), snappedf(at.z, 1.0), snappedf(rad_to_deg(car.global_rotation.y) + turn, 15.0)]


func _unhandled_input(event: InputEvent) -> void:
	if not building:
		super(event)
		return
	var used := true
	if event.is_action_pressed("camera_next") or event.is_action_pressed("radio_next"):
		pick = (pick + 1) % Toys.KINDS.size()
		_show_pick()
		hud.say(Toys.KINDS[pick], 1.5)
	elif event.is_action_pressed("radio_back"):
		pick = posmod(pick - 1, Toys.KINDS.size())
		_show_pick()
		hud.say(Toys.KINDS[pick], 1.5)
	elif event.is_action_pressed("shift_up"):
		turn += 15
	elif event.is_action_pressed("shift_down"):
		turn -= 15
	elif event.is_action_pressed("horn"):
		if Net.online():
			Net.tell("place", _spot())
		else:
			place_toy(_spot())
		Game.sfx.play("clip")
	elif event.is_action_pressed("repair"):
		var near := _nearest_toy(_spot())
		if near >= 0:
			if Net.online():
				Net.tell("remove", toys[near][0])
			else:
				_remove(near)
	elif event.is_action_pressed("menu"):
		_stop_building()
	else:
		used = false
	if used:
		get_viewport().set_input_as_handled()


func _nearest_toy(spot: Array) -> int:
	var best := -1
	var close := 20.0
	for i in toys.size():
		var d := Vector2(toys[i][0][1] - spot[1], toys[i][0][2] - spot[2]).length()
		if d < close:
			close = d
			best = i
	return best


func _remove(i: int) -> void:
	toys[i][1].queue_free()
	toys.remove_at(i)


func _choose_layout() -> void:
	var saved: Dictionary = Progress.read("layouts", {})
	var what := {}
	for i in 5:
		var named := "Layout %d" % (i + 1)
		if saved.has(named):
			what["Load " + named] = func() -> void:
				if Net.online():
					_send_layout(Toys.clean(saved[named]))
				else:
					load_layout(saved[named])
		what["Save as " + named] = func() -> void:
			saved[named] = layout()
			Progress.write("layouts", saved)
			hud.say("Saved " + named)
	what["Original toys"] = func() -> void:
		if Net.online():
			_send_layout(STOCK)
		else:
			load_layout(STOCK)
	what["Back"] = func() -> void: pass
	show_card([Ui.label("Layouts", 30)], what)


# Party games

func _choose_game() -> void:
	var what := {"Bowling": func() -> void: _begin(Game_.BOWLING) if not Net.online() else Net.tell("game", [Game_.BOWLING])}
	if Net.hosting():
		for g: int in [Game_.TAG, Game_.SUMO, Game_.FOOTBALL]:
			what[GAMES[g]] = func() -> void: Net.tell("game", [g])
		what["Free play"] = func() -> void: Net.tell("game", [Game_.NONE])
	elif not Net.online():
		what["Kick the ball about"] = func() -> void: _begin(Game_.FOOTBALL)
		what["Free play"] = func() -> void: _begin(Game_.NONE)
	what["Back"] = func() -> void: pass
	show_card([Ui.label("Games", 30), Ui.label("Tag, sumo and team football need friends in a room." if not Net.online() else "The host picks tag, sumo or football.", 18, Color(1, 1, 1, 0.6))], what)


func _begin(what: int) -> void:
	playing = clampi(what, 0, 4) as Game_
	_stop_building()
	close_card()
	score = {}
	_out = {}
	it = 0
	left_time = 0.0
	if _ball:
		_ball.get_parent().queue_free()
		_ball = null
	var slot: int = Net.players[Net.me()].slot if Net.online() else 0
	match playing:
		Game_.BOWLING:
			_frames = []
			_set_pins()
			_to_alley()
		Game_.TAG:
			left_time = TAG_TIME
			hud.say("Tag! Don't be it.", 3)
			if Net.hosting():
				Net.tell("it", [Net.players.keys().pick_random()])
		Game_.SUMO:
			var a := TAU * slot / maxf(Net.players.size(), 1)
			var at := RING_AT + Vector3(cos(a), 0, sin(a)) * 13.0 + Vector3.UP * (Toys.RING_HIGH + 0.4)
			var inward := (RING_AT - at) * Vector3(1, 0, 1)
			car.reset(Transform3D(Basis.looking_at(inward.normalized()), at))
			hud.say("Sumo! Last car on the ring wins.", 3)
		Game_.FOOTBALL:
			var team := slot % 2
			var at := PITCH_AT + Vector3((slot / 2) * 6.0 - 6.0, 0.4, 30.0 if team == 0 else -30.0)
			car.reset(Transform3D(Basis(Vector3.UP, 0.0 if team == 0 else PI), at))
			score = {0: 0, 1: 0}
			var toy := _fixed("Ball", PITCH_AT, 0)
			_ball = toy.get_child(0)
			_ball.freeze = Net.online() and not Net.hosting()
			_ball.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			hud.say("Car football! First to 5." if Net.online() else "Kick about", 3)
	rig.snap()


func _to_alley() -> void:
	car.reset(Transform3D(Basis.IDENTITY, ALLEY + Vector3(0, 0.4, 60)))
	rig.snap()
	_rolled = false
	_roll_wait = 0.0
	hud.say("Frame %d, ball %d\nBrake at the line and let the car slide!" % [_frame_number(), _ball_number()], 3)


## Ten pins, two balls, ordinary bowling scores, five frames.
static func bowling_score(balls: Array) -> int:
	var total := 0
	var i := 0
	for frame in 5:
		if i >= balls.size():
			break
		var a: int = balls[i]
		var b: int = balls[i + 1] if i + 1 < balls.size() else 0
		var c: int = balls[i + 2] if i + 2 < balls.size() else 0
		if a == 10:
			total += 10 + b + c
			i += 1
		else:
			total += a + b + (c if a + b == 10 else 0)
			i += 2
	return total


func _frame_number() -> int:
	return _walk_frames()[0]


func _ball_number() -> int:
	return _walk_frames()[1]


## [frame, ball] about to be rolled.
func _walk_frames() -> Array:
	var i := 0
	var frame := 1
	while i < _frames.size():
		if _frames[i] == 10:
			i += 1
		elif i + 1 < _frames.size():
			i += 2
		else:
			return [frame, 2]
		frame += 1
	return [frame, 1]


func _pins_down() -> int:
	var down := 0
	for p in _pins.get_children():
		down += int(p.global_basis.y.y < 0.75 or p.global_position.y < -0.5)
	return down


func _run_bowling(dt: float) -> void:
	if not _rolled and car.global_position.z < ALLEY.z - 45.0 and absf(car.global_position.x - ALLEY.x) < 9.0:
		_rolled = true
	if not _rolled:
		return
	_roll_wait += dt
	if _roll_wait < 5.0:
		return
	var second := _ball_number() == 2
	var before: int = _frames[-1] if second else 0
	var down := _pins_down() - before
	_frames.append(maxi(down, 0))
	Game.sfx.play("perfect" if down + before == 10 else "clip")
	hud.say("Strike!" if down == 10 and not second else "Spare!" if down + before == 10 else "%d down" % down, 2)
	if Net.online():
		Net.tell("bowl", [bowling_score(_frames)])
	if second or down == 10:
		_set_pins()
	if _frame_number() > 5:
		var total := bowling_score(_frames)
		playing = Game_.NONE
		Garage.earn(total / 4.0)
		var best: int = Progress.read("bowling", 0)
		if total > best:
			Progress.write("bowling", total)
		show_card([Ui.label("Bowling", 30), "%d points%s" % [total, "   New best!" if total > best else "   Best %d" % best]], {"Again": func() -> void: _begin(Game_.BOWLING), "Done": func() -> void: pass})
	else:
		_to_alley()


func _run_ball() -> void:
	if _ball == null:
		return
	if Net.online() and not Net.hosting():
		_ball.global_position = _ball.global_position.lerp(_ball_goal, 0.2)
		return
	# Cars kick the ball the same way for everyone: by overlap, so friends' cars count too.
	for c: Car in [car] + (others.cars.values() if others else []):
		if not c.visible:
			continue
		var d := _ball.global_position - c.global_position - Vector3.UP * 0.5
		if c != car and d.length() < 1.8 + 1.9:
			var n := (d * Vector3(1, 0.3, 1)).normalized()
			var closing := maxf((c.linear_velocity - _ball.linear_velocity).dot(n), 0.0)
			_ball.apply_central_impulse(n * (closing * 1.3 + 0.5) * _ball.mass)
	var at := _ball.global_position - PITCH_AT
	if absf(at.z) > 46.0 and absf(at.x) < 7.0 and at.y < 5.5:
		var team := 0 if at.z < 0 else 1
		_ball.linear_velocity = Vector3.ZERO
		_ball.angular_velocity = Vector3.ZERO
		_ball.global_position = PITCH_AT + Vector3.UP * 3
		if Net.online():
			Net.tell("goal", [team])
		else:
			_goal(team)
	elif absf(at.x) > 90 or absf(at.z) > 90 or at.y < -3:
		_ball.linear_velocity = Vector3.ZERO
		_ball.global_position = PITCH_AT + Vector3.UP * 3


func _goal(team: int) -> void:
	score[team] = score.get(team, 0) + 1
	Game.sfx.play("horn")
	hud.say("GOAL\n%d : %d" % [score.get(0, 0), score.get(1, 0)], 2.5)
	if Net.online() and score[team] >= 5:
		playing = Game_.NONE
		show_card([Ui.label("%s team wins" % ["South", "North"][team], 36, Ui.WARM), "%d : %d" % [score[0], score[1]]], {"Close": func() -> void: pass})


func _physics_process(dt: float) -> void:
	super(dt)
	var wet := 1.0
	for t: Array in toys:
		if t[1].has_meta("wet") and t[1].global_position.distance_to(car.global_position) < t[1].get_meta("wet"):
			wet = 0.3
	car.surface_grip = grip * wet
	car.pace = (power - 1.0) * 7.0 * car.throttle
	if building and _ghost:
		var s := _spot()
		_ghost.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(s[3])), Vector3(s[1], 0, s[2]))
	match playing:
		Game_.BOWLING:
			_run_bowling(dt)
		Game_.FOOTBALL:
			_run_ball()
		Game_.SUMO:
			if Net.online() and not _out.has(Net.me()) and car.global_position.y < Toys.RING_HIGH - 1.2:
				_out[Net.me()] = true
				Net.tell("fell")
		Game_.TAG:
			_run_tag(dt)
	_wait -= dt
	if _wait <= 0.0:
		_wait = 0.1
		_show_board()
		if playing == Game_.FOOTBALL and Net.hosting() and _ball:
			Net.tell("ball", [_ball.global_position])


func _run_tag(dt: float) -> void:
	left_time -= dt
	_tag_rest -= dt
	if it != 0:
		score[it] = score.get(it, 0.0) + dt
	if Net.me() == it and _tag_rest <= 0.0 and others:
		for id: int in others.cars:
			if others.cars[id].visible and others.cars[id].global_position.distance_to(car.global_position) < 4.2:
				_tag_rest = 2.0
				Net.tell("tagged", [id])
				break
	if left_time <= 0.0:
		playing = Game_.NONE
		var order := Net.players.keys()
		order.sort_custom(func(a: int, b: int) -> bool: return score.get(a, 0.0) < score.get(b, 0.0))
		var lines: Array = [Ui.label("Tag", 30)]
		for id: int in order:
			lines.append("%d.  %s   it for %d s" % [lines.size(), Net.players[id].name, score.get(id, 0.0)])
		show_card(lines, {"Close": func() -> void: pass})


func _show_board() -> void:
	match playing:
		Game_.BOWLING:
			_board.text = "Frame %d of 5     %d points     %s" % [mini(_frame_number(), 5), bowling_score(_frames), " ".join(_frames.map(func(n: int) -> String: return "X" if n == 10 else str(n)))]
			for id: Variant in score:
				_board.text += "\n%s  %d" % [Net.players.get(id, {name = "?"}).name, score[id]]
		Game_.TAG:
			_board.text = "%d s     %s is it" % [left_time, Net.players.get(it, {name = "Nobody"}).name]
		Game_.FOOTBALL:
			_board.text = "%d : %d" % [score.get(0, 0), score.get(1, 0)]
		Game_.SUMO:
			_board.text = "%d still on" % (Net.players.size() - _out.size())
		_:
			_board.text = Toys.KINDS[pick] if building else ""


# With friends

func _send_layout(list: Array) -> void:
	var clean := Toys.clean(list)
	Net.tell("layout", [true] + clean.slice(0, 35))
	for i in range(35, clean.size(), 35):
		Net.tell("layout", [false] + clean.slice(i, i + 35))


func _greet() -> void:
	if Net.hosting():
		get_tree().create_timer(2.5).timeout.connect(func() -> void:
			if is_inside_tree():
				_send_layout(layout())
				Net.tell("rules", [gravity, grip, power]))


func _on_event(id: int, kind: String, data: Array) -> void:
	match kind:
		"place":
			for r: Array in Toys.clean([data]):
				place_toy(r)
		"remove":
			for r: Array in Toys.clean([data]):
				var near := _nearest_toy(r)
				if near >= 0:
					_remove(near)
		"layout":
			if id == 1 and not data.is_empty() and data[0] is bool:
				if data[0]:
					load_layout(data.slice(1))
				else:
					for r: Array in Toys.clean(data.slice(1)):
						place_toy(r)
		"rules":
			if id == 1 and data.size() == 3 and data.all(func(v: Variant) -> bool: return v is float and is_finite(v)):
				gravity = clampf(data[0], 0.15, 2.0)
				grip = clampf(data[1], 0.15, 1.6)
				power = clampf(data[2], 0.5, 3.0)
				_set_gravity()
		"game":
			if (id == 1 or data == [Game_.BOWLING] and id == Net.me()) and data.size() == 1 and data[0] is int:
				_begin(data[0])
		"it":
			if id == 1 and data.size() == 1 and Net.players.has(data[0]):
				it = data[0]
				_tag_rest = 2.0
				Game.sfx.play("honk")
				hud.say("You're it!" if it == Net.me() else "%s is it" % Net.players[it].name, 2)
		"tagged":
			# Only the host decides, and only if whoever claims it really is it.
			if Net.hosting() and id == it and playing == Game_.TAG and data.size() == 1 and Net.players.has(data[0]):
				Net.tell("it", [data[0]])
		"fell":
			if playing == Game_.SUMO:
				_out[id] = true
				hud.say("%s is off!" % Net.players[id].name, 2)
				var on := Net.players.keys().filter(func(p: int) -> bool: return not _out.has(p))
				if on.size() <= 1:
					playing = Game_.NONE
					show_card([Ui.label("%s wins the ring" % (Net.players[on[0]].name if on.size() == 1 else "Nobody"), 32, Ui.WARM)], {"Close": func() -> void: pass})
		"ball":
			if id == 1 and data.size() == 1 and data[0] is Vector3 and data[0].is_finite():
				_ball_goal = data[0]
		"goal":
			if id == 1 and data.size() == 1 and data[0] is int and playing == Game_.FOOTBALL:
				_goal(clampi(data[0], 0, 1))
		"bowl":
			if data.size() == 1 and data[0] is int and data[0] >= 0 and data[0] <= 150:
				score[id] = data[0]
