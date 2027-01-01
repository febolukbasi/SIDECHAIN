class_name Cruise
extends DrivePlace
## Drive freely through Halcyon, alone or with friends. Traffic, weather, time and radio are yours to set;
## in a room they're the host's.

const WEATHER := ["Clear", "Cloudy", "Rain", "Fog"]
const MEETS := {"Downtown park": Vector3(-20, 0, 8), "Harbor quay": Vector3(770, 0, 905), "Hilltop view": Vector3(-14, 0, -703), "Old Town gate": Vector3(-440, 0, 72), "Airfield road": Vector3(-1700, 0, 40)}

static var traffic_level := 2
static var start_hour := 17.5
static var start_weather := 0
static var time_flows := true
static var friends_ride := 0 ## AI convoy friends.

var city := City.new()
var traffic := Traffic.new()
var walkers := Walkers.new()
var radio := Radio.new()
var map := Minimap.new()
var paint := DriftPaint.new()
var hour := 17.5
var weather := 0
var dark := 0.0
var wet := 0.0
var midnight := false ## A relaxing drive along a scenic loop.
var district := ""
## [hour, weather, traffic] for outings with their own sky, instead of the player's choices.
var look := []
var chase := 0.0 ## Meters per second of a pursuit; 0 for friendly company.
var host := RadioHost.new()
var _sky_wait := 0.0
var _share_wait := 0.0
var _trail := PackedVector3Array()
var _convoy: Array[AiCar] = []
var _goose: AiCar
var _goose_wait := 240.0
var _goal := Vector3.ZERO
var _top_view: Camera3D
var _known := {}


func _init() -> void:
	title = "Halcyon"


func start_at() -> Transform3D:
	var slot: int = Net.players.get(Net.me(), {slot = 0}).slot if Net.online() else 0
	return _on_road(Vector3(5, 0, 150 + slot * 9.0))


## The nearest lane to a place, facing along it.
func _on_road(near: Vector3) -> Transform3D:
	var hit := city.map.nearest(near.x, near.z)
	var e := city.map.edges[hit[0]]
	var at := e.at(clampf(hit[1], 12.0, e.length - 12.0))
	var ahead: Vector3 = at[1]
	return Transform3D(Basis.looking_at(ahead), at[0] + ahead.cross(Vector3.UP).normalized() * e.width * 0.25 + Vector3.UP * 0.4)


func _build() -> void:
	hour = look[0] if look else start_hour
	weather = look[1] if look else start_weather
	add_child(city)
	traffic.city = city
	traffic.player = car
	traffic.follower = Net.online() and not Net.hosting()
	traffic.amount = look[2] if look else traffic_level
	walkers.city = city
	walkers.player = car
	radio.car = car
	radio.changed.connect(func(text: String) -> void: hud.say("♪  " + text, 3))
	add_child(radio)
	add_child(paint)
	paint.cars[car] = Garage.build.color("glow") if Garage.build.color("glow").v > 0.1 else Color("ffb36b")
	for e in city.map.edges:
		map.add_road(e.points, e.width)
	map.car = car
	layer.add_child(map)
	layer.add_child(host)
	drifted.connect(func(points: int) -> void: host.notice("drift" if points > 900 else "small drift"))
	car.crashed.connect(func(force: float, _push: Vector3) -> void:
		if force > 7.0:
			host.notice("crash"))
	actions = {"Places": _places, "View from above": _from_above, "Clear paint": paint.clear}
	Net.world_event.connect(_on_event)
	Net.traffic_moved.connect(traffic.receive)
	Net.roster_changed.connect(_on_roster)


func _ready() -> void:
	if midnight:
		look = [23.3, [0, 0, 2, 3].pick_random(), 1]
	super()
	add_child(traffic)
	add_child(walkers)
	if others:
		traffic.friends.assign(others.cars.values())
	if look.is_empty() or midnight:
		set_convoy(friends_ride)
	if not Net.online() or Net.hosting():
		radio.tune(1)
	if midnight:
		_scenic_route()
		rig.view = CameraRig.View.CINEMATIC
	hud.say("Halcyon     Tab / Start: traffic, weather, places", 5)
	_on_roster()


func _exit_tree() -> void:
	super()
	RenderingServer.global_shader_parameter_set("wetness", 0.0)
	RenderingServer.global_shader_parameter_set("night", 0.0)


func _options() -> Control:
	var host := not Net.online() or Net.hosting()
	var rows: Array = []
	if host:
		rows.append(Ui.row([Ui.label("Traffic"), Ui.options(["None", "Low", "Normal", "Rush hour"], traffic.amount, func(i: int) -> void:
			traffic_level = i
			traffic.set_amount(i)
			_share()),
			Ui.label("Weather"), Ui.options(WEATHER, weather, func(i: int) -> void:
			weather = i
			start_weather = i
			_share())]))
		var slider := HSlider.new()
		slider.max_value = 24
		slider.step = 0.25
		slider.value = hour
		slider.custom_minimum_size = Vector2(260, 30)
		var flows := CheckButton.new()
		flows.text = "Time passes"
		flows.button_pressed = time_flows
		flows.toggled.connect(func(on: bool) -> void: time_flows = on)
		slider.value_changed.connect(func(v: float) -> void:
			hour = v
			start_hour = v
			_share())
		rows.append(Ui.row([Ui.label("Hour"), slider, flows]))
		var names: Array = Radio.stations().map(func(s: Dictionary) -> String: return s.name)
		rows.append(Ui.row([Ui.label("Radio"), Ui.options(names, mini(1, names.size() - 1), func(i: int) -> void: radio.tune(i))]))
	else:
		rows.append(Ui.label("The host sets traffic, weather and radio.", 18, Color(1, 1, 1, 0.6)))
	var painting := CheckButton.new()
	painting.text = "Drift painting"
	painting.button_pressed = paint.on
	painting.toggled.connect(func(on: bool) -> void:
		if Net.online():
			Net.tell("paint", [on])
		else:
			paint.on = on)
	rows.append(painting)
	if not Net.online():
		rows.append(Ui.row([Ui.label("Convoy friends"), Ui.options(["None", "2", "4"], friends_ride / 2, func(i: int) -> void: set_convoy(i * 2))]))
	return Ui.column(rows)


# Sharing the city

func _on_roster() -> void:
	var fresh := false
	for id: int in Net.players:
		fresh = fresh or not _known.has(id)
		_known[id] = true
	if not Net.online():
		return
	if others:
		traffic.friends.assign(others.cars.values())
		walkers.friends.assign(others.cars.values())
		map.friends.assign(others.cars.values())
		for id: int in others.cars:
			paint.cars[others.cars[id]] = CarBuild.from_dict(Net.players[id].build).color("glow") if Net.players.has(id) else Color.WHITE
	if Net.hosting() and fresh:
		# A moment later, so a friend who just joined has opened the city.
		get_tree().create_timer(2.5).timeout.connect(func() -> void:
			if is_inside_tree():
				_share()
				radio.share())


func _share() -> void:
	if Net.hosting():
		Net.tell("city", [hour, weather, traffic_level, traffic.time, paint.on])


func _on_event(id: int, kind: String, data: Array) -> void:
	match kind:
		"city":
			if id == 1 and not Net.hosting() and data.size() == 5 and data[0] is float and data[1] is int and data[2] is int and data[3] is float and data[4] is bool:
				hour = fposmod(data[0], 24.0) if is_finite(data[0]) else hour
				weather = clampi(data[1], 0, 3)
				traffic.time = data[3]
				paint.on = data[4]
				if data[2] != traffic.amount:
					traffic.set_amount(data[2])
		"radio":
			if id == 1 and not Net.hosting():
				radio.follow(data)
		"paint":
			if data.size() == 1 and data[0] is bool:
				paint.on = data[0]
				hud.say("Drift painting is %s" % ("on" if paint.on else "off"))
		"knock":
			if Net.hosting() and data.size() == 2 and data[0] is int and data[1] is Vector3:
				traffic.knock(data[0], data[1])
		"meet":
			if data.size() == 1 and data[0] is String and MEETS.has(data[0]):
				hud.say("%s calls a meet: %s" % [Net.players[id].name, data[0]], 6)
				map.marks = {MEETS[data[0]]: Color("7fe0c0")}


# Going places

func _places() -> void:
	var to := {}
	for named: String in MEETS:
		to[named] = func() -> void: travel(_on_road(MEETS[named]))
		if Net.online():
			to["Call a meet: " + named] = func() -> void: Net.tell("meet", [named])
	if others:
		for id: int in others.cars:
			if Net.players.has(id):
				to["Go to " + Net.players[id].name] = func() -> void:
					if is_instance_valid(others.cars.get(id)):
						travel(_on_road(others.cars[id].global_position))
	if not Net.online():
		to["Halcyon Raceway"] = func() -> void: Game.show_screen(Raceway.new())
		to["Airfield playground"] = func() -> void: Game.show_screen(Playground.new())
	to["Back"] = func() -> void: pass
	show_card([Ui.label("Places", 30)], to)


func travel(to: Transform3D) -> void:
	car.reset(to)
	rig.snap()
	_trail.clear()
	for c in _convoy.size():
		_convoy[c].reset(to.translated_local(Vector3(0, 0, 9.0 * (c + 1))))


func _from_above() -> void:
	pause.close()
	if _top_view == null:
		_top_view = Camera3D.new()
		_top_view.projection = Camera3D.PROJECTION_ORTHOGONAL
		_top_view.size = 150
		_top_view.far = 400
		_top_view.rotation.x = -PI / 2
		_top_view.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_top_view)
	_top_view.position = car.global_position + Vector3.UP * 200
	_top_view.current = true
	hud.say("C / Y: back to the car", 3)


func _unhandled_input(event: InputEvent) -> void:
	super(event)
	if event.is_action_pressed("camera_next") and _top_view and _top_view.current:
		_top_view.current = false
		rig.snap()
	elif event.is_action_pressed("radio_next") or event.is_action_pressed("radio_back"):
		if not Net.online() or Net.hosting():
			radio.tune(radio.station + (1 if event.is_action_pressed("radio_next") else -1))
		else:
			hud.say("The host has the radio")


# The goose, the convoy, and the scenic route

func set_convoy(count: int, remember := true) -> void:
	if remember:
		friends_ride = count
	while _convoy.size() > count:
		_convoy.pop_back().queue_free()
	var names := ["Mika", "Odd", "Juno", "Tamsin"]
	while _convoy.size() < count:
		var rng := RandomNumberGenerator.new()
		rng.seed = 900 + _convoy.size()
		var c := AiCar.new(CarBuild.shuffled(rng) if chase == 0.0 else _patrol(), names[_convoy.size()] if chase == 0.0 else "Stillwater")
		c.spec = CarBuild.stock(["sports", "coupe", "hatch", "muscle"][_convoy.size()]).make_spec(true)
		add_child(c)
		_convoy.append(c)
		c.reset(car.global_transform.translated_local(Vector3(0, 0.2, 9.0 * _convoy.size() + (25.0 if chase > 0.0 else 0.0))))
	_extras()


## Stillwater's cars: white, silent, and terribly polite.
static func _patrol() -> CarBuild:
	var b := CarBuild.stock("proto")
	b.colors.merge({paint = "eef2f4", glow = "7fd4ff"}, true)
	return b


func _extras() -> void:
	var list: Array[Node3D] = []
	list.assign(_convoy)
	if _goose:
		list.append(_goose)
	if not Net.online():
		traffic.friends = list
		walkers.friends = list
		map.friends = list


func _run_convoy() -> void:
	if _convoy.is_empty():
		return
	if _trail.is_empty() or _trail[-1].distance_to(car.global_position) > 3.0:
		_trail.append(car.global_position)
		if _trail.size() > 220:
			_trail = _trail.slice(60)
		for c in _convoy:
			c.driver.follow(_trail)
			var best := 0
			for i in _trail.size():
				if _trail[i].distance_squared_to(c.global_position) < _trail[best].distance_squared_to(c.global_position):
					best = i
			c.driver.index = best
	for i in _convoy.size():
		var c := _convoy[i]
		var gap := c.global_position.distance_to(car.global_position) - 11.0 * (i + 1)
		c.driver.top = maxf(car.speed + gap * 0.5, 0.0)
		c.go = gap > 1.0
		if chase > 0.0:
			var away := c.global_position.distance_to(car.global_position)
			c.driver.top = chase + maxf(away - 45.0, 0.0) * 0.35
			c.go = true
		if gap > 130.0 and _trail.size() > 30:
			c.driver.place(c, _trail.size() - 12 - i * 3)


func summon_goose() -> void:
	var b := CarBuild.stock("trike")
	b.colors.merge({paint = "f4f2ea", glow = "ff8a1e"}, true)
	_goose = AiCar.new(b, "GOOSE")
	add_child(_goose)
	var here := city.map.nearest(car.global_position.x, car.global_position.z)
	var from: CityMap.Edge = city.map.edges[here[0]]
	# Somewhere a minute away, by whatever roads the goose thinks best.
	var far := -1
	for attempt in 40:
		var n := randi() % city.map.nodes.size()
		var d := city.map.nodes[n].distance_to(car.global_position)
		if d > 500.0 and d < 1100.0:
			far = n
			break
	var way := city.map.line([from.b, maxi(far, 0)])
	if far < 0 or way.size() < 2:
		_goose.queue_free()
		_goose = null
		_goose_wait = 30.0
		return
	var line := PackedVector3Array()
	var at := 0
	while at < from.points.size() and from.along[at] < here[1] + 8.0:
		at += 1
	line.append_array(from.points.slice(at))
	line.append_array(way)
	_goose.driver.lane = 2.5
	_goose.driver.skill = 1.15
	_goose.driver.follow(line)
	_goose.driver.place(_goose, 0)
	_goal = line[-1]
	map.route = line
	map.marks = {_goal: Color("ff8a1e")}
	host.notice("goose")
	Game.sfx.play("honk")
	hud.say("HONK.\nThe goose wants to race. Follow the orange line.", 5)
	_extras()


func _run_goose() -> void:
	if _goose == null:
		return
	# Alarmingly good, but it likes a close race.
	var lead := _goose.global_position.distance_to(_goal) - car.global_position.distance_to(_goal)
	_goose.hurry = clampf(1.0 + lead * 0.004, 0.72, 1.25)
	if randf() < 0.003:
		Game.sfx.play("honk", randf_range(0.9, 1.3))
	var mine := car.global_position.distance_to(_goal) < 16.0
	var theirs := _goose.global_position.distance_to(_goal) < 14.0 or _goose.driver.finished()
	if mine or theirs:
		if mine:
			Garage.earn(40)
			_earned += 1
			if not Progress.read("goose_car", false):
				Progress.write("goose_car", true)
				Garage.builds.append(CarBuild.from_dict(_goose.build.to_dict()))
				Garage.save()
				hud.say("You beat the goose.\nIt hands over the keys without breaking eye contact.", 6)
			else:
				hud.say("You beat the goose. It will remember this.", 5)
		else:
			RhythmRun.goose_remix = true
			hud.say("The goose wins.\nYour next song will have some... additions.", 6)
		Game.sfx.play("honk", 0.8)
		_goose.queue_free()
		_goose = null
		_goose_wait = 400.0
		map.route = []
		map.marks = {}
		_extras.call_deferred()


func _scenic_route() -> void:
	var stops: Array = city.map.scenic.map(func(p: Vector3) -> int:
		var e: CityMap.Edge = city.map.edges[city.map.nearest(p.x, p.z)[0]]
		return e.b)
	stops.shuffle()
	var here: CityMap.Edge = city.map.edges[city.map.nearest(car.global_position.x, car.global_position.z)[0]]
	map.route = city.map.line([here.b] + stops + [here.b])


func _physics_process(dt: float) -> void:
	super(dt)
	traffic.time += dt
	car.surface_grip = lerpf(1.0, 0.78, wet)
	_run_convoy()
	_run_goose()
	if not Net.online() and not midnight and _goose == null and car.speed > 5.0:
		_goose_wait -= dt
		if _goose_wait <= 0.0:
			summon_goose()
	if Net.hosting():
		_share_wait -= dt
		if _share_wait <= 0.0:
			_share_wait = 0.1
			Net.send_traffic(traffic.snapshot())


func _process(dt: float) -> void:
	var eye := get_viewport().get_camera_3d().global_position
	if time_flows and look.is_empty():
		hour = fposmod(hour + dt / 90.0, 24.0) # A day takes 36 minutes.
	wet = move_toward(wet, 1.0 if weather == 2 else 0.0, dt * 0.15)
	_sky_wait -= dt
	if _sky_wait <= 0.0:
		_sky_wait = 0.2
		dark = air.set_hour(hour, weather)
		city.update_lamps(eye, maxf(dark, 0.5 if weather == 3 else 0.0))
		RenderingServer.global_shader_parameter_set("wetness", wet)
		_look_around()
	air.rain(weather == 2 and radio.echo < 0.5, eye)
	RenderingServer.global_shader_parameter_set("city_time", traffic.time)


## Slow checks: district names, tunnels, antennas, scenic stops.
func _look_around() -> void:
	var p := car.global_position
	var now := CityMap.district_at(p.x, p.z)
	if now != district:
		district = now
		hud.say(CityMap.DISTRICTS[now].name, 2.5)
		host.notice(now)
	radio.echo = 0.0
	for e in city.map.edges:
		if e.tunnel.x >= 0.0:
			var near := city.map.nearest(p.x, p.z)
			var on: CityMap.Edge = city.map.edges[near[0]]
			if on == e and near[1] > e.tunnel.x and near[1] < e.tunnel.y and p.y < 8.0:
				radio.echo = 1.0
	var found: Array = Progress.read("antennas", [])
	for i in city.map.antennas.size():
		if float(i) not in found and i not in found and Vector2(p.x, p.z).distance_to(Vector2(city.map.antennas[i].x, city.map.antennas[i].z)) < 16.0:
			Progress.write("antennas", found + [i])
			Game.sfx.play("perfect")
			hud.say("Pirate antenna found: %s\n%d of %d" % [Radio.PIRATES[i][2], found.size() + 1, city.map.antennas.size()], 5)
			break
