shader_type spatial;
// Race asphalt: a darker groove, white edges, red and cream curbs, and a checkered line.

float line(float d, float w) {
	float blur = fwidth(d) + 0.002;
	return 1.0 - smoothstep(w - blur, w + blur, abs(d));
}

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	float x = UV.x;
	float y = UV.y;
	vec3 c = vec3(0.085) * mix(0.72, 1.05, smoothstep(0.5, 4.5, abs(x + sin(y * 0.012) * 2.0))) * (0.94 + 0.12 * hash(floor(UV * 9.0)));
	c = mix(c, vec3(0.8, 0.78, 0.72), line(abs(x) - 6.35, 0.08));
	if (abs(x) > 6.5) {
		c = mix(vec3(0.6, 0.08, 0.05), vec3(0.8, 0.77, 0.7), step(0.5, fract(y / 4.0)));
	}
	if (y < 2.4 && abs(x) < 6.3) {
		vec2 k = floor(vec2(x, y) / 0.8);
		c = mix(vec3(0.03), vec3(0.85), mod(k.x + k.y, 2.0));
	}
	ALBEDO = c;
	ROUGHNESS = 0.85;
}
