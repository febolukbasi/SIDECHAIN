shader_type spatial;
// Calm water: two scrolling wave sets, darker looking down, brighter at a glance.

varying vec3 world;

float wave(vec2 p) {
	return sin(p.x * 0.31 + p.y * 0.17) + sin(p.x * -0.13 + p.y * 0.37 + 1.7) + 0.5 * sin(p.x * 0.71 - p.y * 0.53);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz * 0.35;
	float far = smoothstep(60.0, 900.0, length(VERTEX));
	vec2 e = vec2(0.6, 0.0);
	float h = wave(p + TIME * 0.5) + wave(p.yx * 1.7 - TIME * 0.4);
	float hx = wave(p + e.xy + TIME * 0.5) + wave((p + e.xy).yx * 1.7 - TIME * 0.4);
	float hz = wave(p + e.yx + TIME * 0.5) + wave((p + e.yx).yx * 1.7 - TIME * 0.4);
	vec3 n = normalize(vec3(h - hx, 9.0 + far * 40.0, h - hz));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = mix(vec3(0.015, 0.05, 0.07), vec3(0.05, 0.1, 0.13), far);
	ROUGHNESS = 0.12 + far * 0.2;
	SPECULAR = 0.6;
}
