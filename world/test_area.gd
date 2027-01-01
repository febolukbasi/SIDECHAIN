extends Node3D
## Flat prototype area: skidpad rings, a slalom, a ramp, and walls to bump.

const SIZE := 400.0

var car := Car.new()
var rig := CameraRig.new()
var hud := Hud.new()


func _ready() -> void:
	_build_sky()
	_build_ground()
	car.spec = Settings.spec
	car.position = Vector3(0, 0.1, 60)
	add_child(car)
	car.add_child(CarBody.new())
	car.add_child(CarSound.new())
	rig.car = car
	add_child(rig)
	hud.car = car
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	var menu := TuningMenu.new()
	menu.car = car
	layer.add_child(menu)
	rig.view_changed.connect(func(title: String) -> void:
		hud.say(title)
		hud.speed_label.visible = not rig.photo)
	car.crashed.connect(_rumble_crash)
	hud.say("Hold the throttle, tap the handbrake, then steer into the slide.     Tab / Start: tuning and controls", 7)


func _rumble_crash(strength: float) -> void:
	for pad in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, 0.3 * Settings.vibration, clampf(strength / 12, 0.2, 1) * Settings.vibration, 0.25)


func _physics_process(_dt: float) -> void:
	# A light buzz as the rear tires let go.
	var slide := clampf((car.wheels[2].slip + car.wheels[3].slip) * 0.5 - 1.0, 0, 3) / 3.0 if car.speed > 3 else 0.0
	if slide > 0.05 and Engine.get_physics_frames() % 6 == 0:
		for pad in Input.get_connected_joypads():
			if Input.get_joy_vibration_duration(pad) < 0.2:
				Input.start_joy_vibration(pad, slide * 0.35 * Settings.vibration, 0, 0.1)


func _build_sky() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-16, -128, 0)
	sun.light_color = Color("ffc48a")
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140
	add_child(sun)
	var env := Environment.new()
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("35618f")
	sky.sky_horizon_color = Color("f0b48a")
	sky.ground_horizon_color = Color("d99a72")
	sky.ground_bottom_color = Color("3a3438")
	sky.sky_curve = 0.2
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("8fa3c4")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.ssao_enabled = true
	env.fog_enabled = true
	env.fog_light_color = Color("c9a596")
	env.fog_density = 0.0004
	env.fog_sky_affect = 0.0
	var node := WorldEnvironment.new()
	node.environment = env
	add_child(node)


func _solid(mesh: Mesh, shape: Shape3D, at: Transform3D, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.transform = at
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = mat
	body.add_child(visual)
	var c := CollisionShape3D.new()
	c.shape = shape
	body.add_child(c)
	add_child(body)


func _slab(box: Vector3, at: Transform3D, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = box
	var shape := BoxShape3D.new()
	shape.size = box
	_solid(mesh, shape, at, mat)


func _build_ground() -> void:
	var asphalt := ShaderMaterial.new()
	asphalt.shader = preload("res://world/asphalt.gdshader")
	_slab(Vector3(SIZE, 2, SIZE), Transform3D(Basis.IDENTITY, Vector3(0, -1, 0)), asphalt)
	var concrete := CarBody.material(Color("b9aea4"), 0, 0.85)
	for i in 4:
		var turn := Basis(Vector3.UP, i * PI / 2)
		_slab(Vector3(SIZE, 1.2, 0.8), Transform3D(turn, turn * Vector3(0, 0.6, SIZE / 2)), concrete)
	_slab(Vector3(8, 1, 16), Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(110, 0.6, 0)), concrete)

	for i in 9:
		_cone(Vector3(-110, 0, -100 + i * 22))
	for i in 12:
		_cone(Basis(Vector3.UP, TAU * i / 12) * Vector3(0, 0, 12))


func _cone(at: Vector3) -> void:
	var cone := RigidBody3D.new()
	cone.mass = 3.0
	cone.position = at
	cone.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	cone.center_of_mass = Vector3(0, 0.12, 0)
	# Wheel rays ignore cones, so a tire can't climb one.
	cone.collision_layer = 2
	cone.collision_mask = 3
	for part: Array in [[0.02, 0.16, 0.6, 0.33, Color("ff6a2b")], [0.085, 0.115, 0.14, 0.38, Color("f5efe6")], [0.24, 0.24, 0.04, 0.02, Color("2a2a2a")]]:
		var m := CylinderMesh.new()
		m.top_radius = part[0]
		m.bottom_radius = part[1]
		m.height = part[2]
		var v := MeshInstance3D.new()
		v.mesh = m
		v.position.y = part[3]
		v.material_override = CarBody.material(part[4], 0, 0.7)
		cone.add_child(v)
	var c := CollisionShape3D.new()
	c.shape = CylinderShape3D.new()
	c.shape.radius = 0.2
	c.shape.height = 0.62
	c.position.y = 0.31
	cone.add_child(c)
	add_child(cone)
