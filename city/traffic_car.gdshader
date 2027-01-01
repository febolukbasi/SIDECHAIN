shader_type spatial;
// Traffic cars: one mesh, parts told apart by vertex color.

global uniform float night;
global uniform float city_time;
instance uniform vec3 paint : source_color = vec3(0.85, 0.87, 0.88);
instance uniform float brake = 0.0;
instance uniform float blink = 0.0; // -1 left, 1 right, 2 both.

varying flat float part;

void vertex() {
	part = floor(COLOR.r * 10.0 + 0.5);
}

void fragment() {
	ROUGHNESS = 0.35;
	METALLIC = 0.1;
	if (part == 0.0) {
		ALBEDO = paint;
	} else if (part == 1.0) {
		ALBEDO = vec3(0.03, 0.04, 0.05);
		ROUGHNESS = 0.08;
	} else if (part == 2.0) {
		ALBEDO = vec3(0.03);
		ROUGHNESS = 0.9;
	} else if (part == 3.0) {
		ALBEDO = vec3(0.9);
		EMISSION = vec3(1.0, 0.93, 0.8) * (0.4 + night * 4.0);
	} else if (part == 4.0) {
		ALBEDO = vec3(0.4, 0.02, 0.01);
		EMISSION = vec3(1.0, 0.08, 0.04) * (0.1 + night * 0.9 + brake * 4.0);
	} else {
		float mine = part == 5.0 ? step(blink, -0.5) + step(1.5, blink) : step(0.5, blink);
		ALBEDO = vec3(0.5, 0.25, 0.05);
		EMISSION = vec3(1.0, 0.5, 0.05) * mine * step(fract(city_time * 1.4), 0.5) * 5.0;
	}
}
