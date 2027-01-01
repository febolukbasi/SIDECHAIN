shader_type spatial;
// Asphalt with a 20 m grid and painted skidpad rings, all from world position.

varying vec3 world;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float line(float distance_to, float half_width) {
	float blur = fwidth(distance_to) + 0.001;
	return 1.0 - smoothstep(half_width - blur, half_width + blur, abs(distance_to));
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	float patches = noise(p * 0.07) * 0.6 + noise(p * 0.4) * 0.4;
	float grain = noise(p * 38.0) * (1.0 - smoothstep(10.0, 40.0, length(VERTEX)));
	vec3 color = vec3(0.075, 0.074, 0.078) * (0.8 + patches * 0.45 + grain * 0.35);
	float gloss = smoothstep(0.55, 0.8, patches);
	vec2 cell = abs(fract(p / 20.0 - 0.5) - 0.5) * 20.0;
	float paint = max(line(cell.x, 0.05), line(cell.y, 0.05)) * 0.3;
	float r = length(p);
	paint = max(paint, max(line(r - 14.0, 0.09), line(r - 26.0, 0.09)) * 0.9);
	paint *= 0.75 + 0.25 * noise(p * 6.0);
	ALBEDO = mix(color, vec3(0.82, 0.77, 0.68), paint);
	ROUGHNESS = mix(0.88 - gloss * 0.35, 0.6, paint);
}
