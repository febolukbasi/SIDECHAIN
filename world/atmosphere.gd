class_name Atmosphere
extends Node3D
## Sun, sky, haze and ambient light for a time of day.

const LOOKS := {
	sunset = {sun = Vector3(-16, -128, 0), light = "ffc48a", power = 1.5, top = "35618f", horizon = "f0b48a", ground = "3a3438", ambient = "8fa3c4", level = 0.55, fog = "c9a596"},
	noon = {sun = Vector3(-52, -150, 0), light = "fff3df", power = 1.5, top = "3f7fc4", horizon = "c4dcec", ground = "6b6e70", ambient = "b4c6dc", level = 0.7, fog = "bcd0de"},
	dusk = {sun = Vector3(-7, -35, 0), light = "ff9a76", power = 0.8, top = "1f2c52", horizon = "c77f86", ground = "262534", ambient = "7c83b4", level = 0.5, fog = "85708c"},
	night = {sun = Vector3(-38, 40, 0), light = "9db4e6", power = 0.28, top = "070b18", horizon = "22304e", ground = "0b0e16", ambient = "5a6c9c", level = 0.42, fog = "1b2740"},
	dawn = {sun = Vector3(-12, 100, 0), light = "ffd2b0", power = 1.1, top = "5a7fae", horizon = "f3cdbb", ground = "4c4850", ambient = "a7b0cc", level = 0.6, fog = "d3bfc0"},
}

var look := "sunset"
var sun := DirectionalLight3D.new()
var env := Environment.new()
var _sky := ProceduralSkyMaterial.new()


func _init(named := "sunset") -> void:
	look = named


func _ready() -> void:
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140
	add_child(sun)
	env.sky = Sky.new()
	env.sky.sky_material = _sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.1
	env.glow_enabled = true
	env.fog_enabled = true
	env.fog_sky_affect = 0.0
	var node := WorldEnvironment.new()
	node.environment = env
	add_child(node)
	apply(look)


func apply(named: String) -> void:
	look = named
	var l: Dictionary = LOOKS[look]
	sun.rotation_degrees = l.sun
	sun.light_color = Color(l.light)
	sun.light_energy = l.power
	_sky.sky_top_color = Color(l.top)
	_sky.sky_horizon_color = Color(l.horizon)
	_sky.ground_horizon_color = Color(l.horizon).darkened(0.15)
	_sky.ground_bottom_color = Color(l.ground)
	_sky.sky_curve = 0.2
	env.ambient_light_color = Color(l.ambient)
	env.ambient_light_energy = l.level
	env.fog_light_color = Color(l.fog)
	env.fog_density = 0.0006
	env.glow_intensity = 0.4 * Settings.glow
	env.ssao_enabled = Settings.detail > 0
	env.ssr_enabled = Settings.detail > 1
	sun.shadow_enabled = Settings.detail > 0


func is_dark() -> bool:
	return look in ["night", "dusk"]
