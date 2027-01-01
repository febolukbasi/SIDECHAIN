class_name Others
extends Node3D
## Shows everyone else's cars, smoothed and slightly predicted, with names. Fades cars that
## come between the camera and the road.

var rig: CameraRig
var me: Car
var send_rate := 20.0
## Whether friends' cars can be bumped here. Soft pushes gently instead of hitting.
var solid := false
var soft := true

var cars := {} ## id -> Car
var _bodies := {}
var _wait := 0.0


func _ready() -> void:
	process_physics_priority = 10
	Net.roster_changed.connect(_sync)
	Net.reacted.connect(func(id: int, kind: int) -> void:
		if Net.REACTIONS[kind] == "Honk":
			Game.sfx.play("horn", 1.0 + (id % 5) * 0.08)
		if cars.has(id):
			_tag(id, Net.REACTIONS[kind]))
	_sync()


func _sync() -> void:
	for id: int in cars.keys():
		if not Net.players.has(id):
			cars[id].queue_free()
			cars.erase(id)
			_bodies.erase(id)
	for id: int in Net.players:
		if id == Net.me() or cars.has(id):
			continue
		var c := Car.new()
		c.puppet = true
		c.build = CarBuild.from_dict(Net.players[id].build)
		c.spec = c.build.make_spec()
		c.visible = false
		add_child(c)
		var b := CarBody.new()
		b.headlights = false
		c.add_child(b)
		var tag := Label3D.new()
		tag.name = "Tag"
		tag.text = Net.players[id].name
		tag.position.y = 2.0
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.fixed_size = true
		tag.pixel_size = 0.0011
		tag.modulate = Color(1, 1, 1, 0.8)
		c.add_child(tag)
		cars[id] = c
		_bodies[id] = b


func _tag(id: int, text: String) -> void:
	var tag: Label3D = cars[id].get_node("Tag")
	tag.text = text
	await get_tree().create_timer(2.0).timeout
	if is_instance_valid(tag) and Net.players.has(id):
		tag.text = Net.players[id].name


func _physics_process(dt: float) -> void:
	_wait -= dt
	if _wait <= 0.0 and me and not Net.spectating:
		_wait = 1.0 / send_rate
		Net.send_car(me.state())
	for id: int in cars:
		cars[id].visible = Net.show_car(id, cars[id])
		if solid and cars[id].visible:
			_bump(cars[id])


## Each player works out their own side of a bump, so nobody waits for the network. Cars are treated as
## two circles; overlapping ones are pushed apart, harder when they close in fast.
func _bump(other: Car) -> void:
	if me.global_position.distance_to(other.global_position) > 6.0:
		return
	for a: float in [-1.1, 1.1]:
		for b: float in [-1.1, 1.1]:
			var mine := me.to_global(Vector3(0, 0.5, a))
			var away := mine - other.to_global(Vector3(0, 0.5, b))
			away.y = 0.0
			var deep := 1.9 - away.length()
			if deep <= 0.0 or away.length() < 0.05:
				continue
			var n := away.normalized()
			var closing := minf((me.linear_velocity - other.linear_velocity).dot(n), 0.0)
			var share := other.mass / (me.mass + other.mass)
			var push := deep * (14.0 if soft else 40.0) * share - closing * (0.12 if soft else 0.55) * share
			me.apply_impulse(n * minf(push * me.mass * (0.06 if soft else 0.3), me.mass * 5.0), mine - me.global_position)


func _process(_dt: float) -> void:
	if rig == null or me == null:
		return
	var eye := rig.global_position
	var to_me := me.global_position - eye
	for id: int in cars:
		var c: Car = cars[id]
		if not c.visible:
			continue
		# How far this car is from the line of sight to your own car and the road beyond it.
		var to := c.global_position - eye
		var along := clampf(to.dot(to_me.normalized()), 0.0, to_me.length() + 6.0)
		var near := to.distance_to(to_me.normalized() * along)
		_bodies[id].fade(Settings.fade_near_cars * (1.0 - smoothstep(1.5, 3.5, near)) if along > 0.0 and rig.car == me else 0.0)
