shader_type spatial;
render_mode unshaded;
// One lamp of a traffic light. INSTANCE_CUSTOM: phase, which lamp (0 green, 1 yellow, 2 red).
// Must agree with CityMap.light().

global uniform float city_time;
varying flat float on;
varying flat float lamp;

void vertex() {
	float t = mod(city_time + INSTANCE_CUSTOM.r, 24.0);
	float now = t < 9.0 ? 0.0 : t < 11.0 ? 1.0 : 2.0;
	lamp = INSTANCE_CUSTOM.g;
	on = abs(now - lamp) < 0.5 ? 1.0 : 0.0;
}

void fragment() {
	vec3 c = lamp < 0.5 ? vec3(0.25, 1.0, 0.6) : lamp < 1.5 ? vec3(1.0, 0.72, 0.15) : vec3(1.0, 0.18, 0.1);
	ALBEDO = c * mix(0.06, 3.0, on);
}
