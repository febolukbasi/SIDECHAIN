class_name DrivePlace
extends Node3D
## Anywhere you drive freely: your car, cameras, menus, friends, damage, style points and vibration.
## Places override _build() and start_at().

signal drifted(points: int)

const HIT_LAYER := 4 ## Friends' cars, so collisions can be switched off.

var car := Car.new()
var body := CarBody.new()
var rig := CameraRig.new()
var hud := Hud.new()
var layer := CanvasLayer.new()
var pause := TuningMenu.new()
var others: Others
var air: Atmosphere
var title := ""
var actions := {}
## Points for the slide going on right now.
var slide := 0.0
var slide_total := 0
var _quiet := 0.0
var _earned := 0.0


func _build() -> void:
	pass


## Controls for the pause menu, such as traffic and weather.
func _options() -> Control:
	return null


func start_at() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0, 0.3, 0))


func _ready() -> void:
	air = Atmosphere.new("sunset")
	add_child(air)
	_build()
	car.spec = Settings.spec
	car.build = Garage.build
	add_child(car)
	car.reset(start_at())
	car._spawn = start_at()
	car.add_child(body)
	car.add_child(CarSound.new())
	car.crashed.connect(_on_crash)
	rig.car = car
	add_child(rig)
	add_child(layer)
	hud.car = car
	layer.add_child(hud)
	pause.car = car
	pause.title = title
	pause.pauses = not Net.online()
	pause.actions = actions.duplicate()
	pause.extra = _options()
	pause.actions["Garage"] = func() -> void: Game.show_screen(GarageScreen.new())
	pause.actions["Leave"] = Game.leave_screen
	layer.add_child(pause)
	rig.view_changed.connect(func(text: String) -> void:
		hud.say(text)
		hud.visible = not rig.photo)
	if Net.online():
		others = Others.new()
		others.rig = rig
		others.me = car
		others.solid = Settings.collisions > 0.0
		others.soft = Settings.collisions < 1.5
		add_child(others)
		layer.add_child(RoomChat.new())


func _exit_tree() -> void:
	Garage.earn(_earned)


func _on_crash(strength: float, _push: Vector3) -> void:
	slide = 0.0
	Game.sfx.play("crash", clampf(1.3 - strength / 30.0, 0.7, 1.3))
	for pad in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, 0.3 * Settings.vibration, clampf(strength / 12, 0.2, 1) * Settings.vibration, 0.25)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("repair"):
		body.repair()
		hud.say("Good as new")
	elif event.is_action_pressed("reset_car"):
		body.repair()
	elif event.is_action_pressed("horn"):
		Game.sfx.play("horn")
		if Net.online():
			Net.react(Net.REACTIONS.find("Honk"))


func _physics_process(dt: float) -> void:
	# Style: angle times speed, banked when the car straightens up without hitting anything.
	var sliding := absf(car.drift_angle) > 0.22 and absf(car.drift_angle) < 1.9 and car.speed > 7.0 and car.wheels[2].grounded
	if sliding:
		slide += car.speed * absf(car.drift_angle) * 14.0 * dt
		_quiet = 0.0
	elif slide > 0.0:
		_quiet += dt
		if _quiet > 0.8:
			if slide > 150.0:
				slide_total += int(slide)
				_earned += slide / 800.0
				drifted.emit(int(slide))
				hud.say("%s   %d" % ["Ridiculous" if slide > 2500 else "Gorgeous" if slide > 1200 else "Smooth" if slide > 500 else "Nice", slide], 1.2)
			slide = 0.0
	_earned += car.speed * dt / 4000.0 # Cruising counts too: a level every few minutes of driving.
	if sliding and Engine.get_physics_frames() % 6 == 0:
		for pad in Input.get_connected_joypads():
			if Input.get_joy_vibration_duration(pad) < 0.2:
				Input.start_joy_vibration(pad, 0.2 * Settings.vibration, 0, 0.1)
	if car.global_position.y < -12.0:
		car.reset()
