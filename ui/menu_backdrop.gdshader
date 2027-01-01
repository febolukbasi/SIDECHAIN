shader_type canvas_item;

void fragment() {
	vec2 p = UV;
	float horizon = 0.56;
	vec3 sky = mix(vec3(0.96, 0.6, 0.42), vec3(0.1, 0.13, 0.27), smoothstep(0.0, 0.62, horizon - p.y));
	vec2 sun = (p - vec2(0.72, horizon - 0.05)) * vec2(1.78, 1.0);
	sky += vec3(1.0, 0.62, 0.35) * (smoothstep(0.075, 0.07, length(sun)) * 0.7 + exp(-length(sun) * 6.0) * 0.5);
	float towers = 0.0;
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		float id = floor(p.x * (22.0 + k * 13.0) + k * 7.3);
		float h = fract(sin(id * 91.7 + k * 13.1) * 437.5) * (0.16 - k * 0.035);
		towers = max(towers, step(horizon - h, p.y) * (0.5 + k * 0.22));
	}
	vec3 color = mix(sky, vec3(0.1, 0.09, 0.15), towers * step(p.y, horizon));
	if (p.y > horizon) {
		float depth = 0.06 / (p.y - horizon + 0.004);
		float bend = sin(depth * 0.5 + TIME * 0.25) * 0.11 * min(depth * 0.25, 1.0);
		float x = (p.x - 0.72 - bend) * depth * 2.2;
		vec3 ground = mix(vec3(0.06, 0.065, 0.08), vec3(0.6, 0.38, 0.32), clamp(depth * 0.09, 0.0, 1.0));
		float edge = exp(-abs(abs(x) - 0.34) * 42.0);
		float beat = step(0.9, fract(depth * 1.1 + TIME * 1.1)) * step(abs(x), 0.34);
		color = ground + vec3(1.0, 0.62, 0.34) * (edge * 0.9 + beat * 0.35) * smoothstep(14.0, 2.0, depth);
	}
	color *= mix(0.5, 1.0, smoothstep(0.0, 0.62, p.x));
	COLOR = vec4(color, 1.0);
}
