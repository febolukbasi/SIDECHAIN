class_name AiCar
extends Car
## A computer-driven car with a name over it.

var driver := PathDriver.new()
var title := ""
var go := true
var hurry := 1.0
var shell := CarBody.new()


func _init(what: CarBuild, named := "") -> void:
	build = what
	spec = what.make_spec(true)
	title = named
	player_controlled = false
	can_reverse = false


func _ready() -> void:
	super()
	shell.headlights = false
	add_child(shell)
	if title:
		var tag := Label3D.new()
		tag.text = title
		tag.position.y = 2.0
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.fixed_size = true
		tag.pixel_size = 0.0011
		tag.modulate = Color(1, 1, 1, 0.8)
		add_child(tag)


func _physics_process(dt: float) -> void:
	if go:
		driver.drive(self, dt, hurry)
	else:
		throttle = 0.0
		brake = 1.0
	super(dt)
