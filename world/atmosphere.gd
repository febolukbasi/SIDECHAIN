class_name Atmosphere
extends Node3D
## Sun, sky, haze and ambient light for a time of day.

const LOOKS := {
	sunset = {sun = Vector3(-16, -128, 0), light = "ffc48a", power = 1.5, top = "35618f", horizon = "f0b48a", ground = "3a3438", ambient = "8fa3c4", level = 0.55, fog = "c9a596"},
	noon = {sun = Vector3(-52, -150, 0), light = "fff3df", power = 1.5, top = "3f7fc4", horizon = "c4dcec", ground = "6b6e70", ambient = "b4c6dc", level = 0.7, fog = "bcd0de"},
	dusk = {sun = Vector3(-7, -35, 0), light = "ff9a76", power = 0.8, top = "1f2c52", horizon = "c77f86", ground = "262534", ambient = "7c83b4", level = 0.5, fog = "85708c"},
	night = {sun = Vector3(-38, 40, 0), light = "9db4e6", power = 0.28, top = "070b18", horizon = "22304e", ground = "0b0e16", ambient = "6c7fb4", level = 0.85, fog = "1b2740"},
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


const HOURS := [[0.0, "night"], [5.0, "night"], [6.5, "dawn"], [10.0, "noon"], [15.0, "noon"], [18.5, "sunset"], [20.0, "dusk"], [21.5, "night"], [24.0, "night"]]
enum Weather { CLEAR, CLOUDY, RAIN, FOG }

var _rain: GPUParticles3D


## Blends the looks above for any hour, 0 to 24. Returns how dark it is, 0 to 1.
func set_hour(hour: float, weather := Weather.CLEAR) -> float:
	hour = fposmod(hour, 24.0)
	var i := 0
	while hour >= HOURS[i + 1][0]:
		i += 1
	var a: Dictionary = LOOKS[HOURS[i][1]]
	var b: Dictionary = LOOKS[HOURS[i + 1][1]]
	var t := smoothstep(HOURS[i][0], HOURS[i + 1][0], hour)
	var mix := func(key: String) -> Color: return Color(a[key]).lerp(Color(b[key]), t)
	var grey: float = [0.0, 0.7, 0.85, 0.6][weather]
	var gloom := func(c: Color) -> Color: return c.lerp(Color(c.get_luminance(), c.get_luminance() * 1.02, c.get_luminance() * 1.06) * (0.9 if weather != Weather.RAIN else 0.7), grey)
	# The sun crosses from east to west; the moon takes over at night.
	var day := (hour - 6.0) / 13.5
	var up := clampf(sin(clampf(day, 0, 1) * PI), 0.0, 1.0)
	sun.rotation_degrees = Vector3(-8.0 - up * 46.0, lerpf(75.0, -100.0, clampf(day, 0, 1)), 0) if day > 0.0 and day < 1.0 else Vector3(-38, 40, 0)
	# Fade through zero where sun and moon swap places, so shadows never jump.
	var swap := clampf(minf(absf(day), absf(day - 1.0)) * 12.0, 0, 1)
	sun.light_color = mix.call("light")
	sun.light_energy = lerpf(a.power, b.power, t) * swap * (1.0 - grey * 0.75)
	_sky.sky_top_color = gloom.call(mix.call("top"))
	_sky.sky_horizon_color = gloom.call(mix.call("horizon"))
	_sky.ground_horizon_color = (_sky.sky_horizon_color as Color).darkened(0.15)
	_sky.ground_bottom_color = mix.call("ground")
	env.ambient_light_color = gloom.call(mix.call("ambient"))
	env.ambient_light_energy = lerpf(a.level, b.level, t) * (1.0 + grey * 0.15)
	env.fog_light_color = gloom.call(mix.call("fog"))
	env.fog_density = [0.0005, 0.0009, 0.0022, 0.011][weather]
	env.fog_sky_affect = [0.0, 0.1, 0.3, 0.75][weather]
	var dark := 1.0 - smoothstep(0.35, 0.9, lerpf(a.power, b.power, t) * (1.0 - grey * 0.35))
	env.tonemap_exposure = lerpf(1.1, 1.75, dark)
	RenderingServer.global_shader_parameter_set("night", dark)
	return dark


## Rain follows the camera.
func rain(on: bool, eye: Vector3) -> void:
	if on and _rain == null:
		_rain = GPUParticles3D.new()
		_rain.amount = 1600
		_rain.lifetime = 0.7
		_rain.local_coords = false
		_rain.visibility_aabb = AABB(Vector3.ONE * -30, Vector3.ONE * 60)
		var m := ParticleProcessMaterial.new()
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		m.emission_box_extents = Vector3(16, 1, 16)
		m.direction = Vector3.DOWN
		m.spread = 2.0
		m.initial_velocity_min = 17.0
		m.initial_velocity_max = 20.0
		_rain.process_material = m
		var drop := QuadMesh.new()
		drop.size = Vector2(0.012, 0.55)
		var look := StandardMaterial3D.new()
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.albedo_color = Color(0.75, 0.82, 0.95, 0.28)
		look.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		drop.material = look
		_rain.draw_pass_1 = drop
		add_child(_rain)
	if _rain:
		_rain.emitting = on
		_rain.global_position = eye + Vector3.UP * 10.0


func is_dark() -> bool:
	return look in ["night", "dusk"]
