shader_type spatial;
// One unit cube becomes any building: size from its transform, style from INSTANCE_CUSTOM.

global uniform float song_pulse;
global uniform float song_energy;
global uniform vec4 song_color : source_color;
uniform float lights = 0.55;

varying vec3 local;
varying vec3 face;
varying vec3 size;
varying flat vec4 style;

void vertex() {
	size = vec3(length(MODEL_MATRIX[0]), length(MODEL_MATRIX[1]), length(MODEL_MATRIX[2]));
	local = (VERTEX + 0.5) * size;
	face = NORMAL;
	style = INSTANCE_CUSTOM;
}

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 wall = abs(face.x) > 0.5 ? local.zy : local.xy;
	vec2 cell = vec2(mix(2.2, 4.0, style.r), 3.4);
	vec2 id = floor(wall / cell);
	vec2 in_cell = fract(wall / cell);
	float window = step(0.12, in_cell.x) * step(in_cell.x, 0.88) * step(0.22, in_cell.y) * step(in_cell.y, 0.84);
	window *= step(abs(face.y), 0.5);
	float soft = 1.0 - smoothstep(0.25, 0.9, fwidth(wall.x / cell.x) + fwidth(wall.y / cell.y));
	vec3 stone = mix(vec3(0.3, 0.28, 0.27), vec3(0.2, 0.22, 0.26), style.g) * (0.8 + 0.4 * style.b);
	ALBEDO = mix(stone, vec3(0.05, 0.07, 0.09), window * mix(0.6, 1.0, soft));
	ROUGHNESS = mix(0.85, 0.15, window * soft);
	float lit = step(1.0 - lights, hash(id + style.rg * 91.0));
	vec3 warm = mix(vec3(1.0, 0.72, 0.42), vec3(1.0, 0.9, 0.75), hash(id * 1.7 + 3.0));
	EMISSION = warm * lit * mix(lights * 0.3, window, soft) * (0.35 + 0.3 * lights);
	// A slim crown of light that pulses with the bass on some towers.
	float crown = step(size.y - 0.9, local.y) * step(abs(face.y), 0.5) * step(0.6, style.b);
	EMISSION += song_color.rgb * crown * (0.4 + song_pulse * 2.0 * song_energy);
}
