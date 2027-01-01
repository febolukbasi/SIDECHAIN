shader_type spatial;
// Grass, rock and paving, blended by slope and by COLOR.r (how paved).

global uniform float wetness;
varying vec3 world;
varying vec3 up;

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

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = NORMAL;
}

void fragment() {
	float n = noise(world.xz * 0.05) * 0.6 + noise(world.xz * 0.6) * 0.4;
	vec3 grass = mix(vec3(0.16, 0.2, 0.09), vec3(0.3, 0.29, 0.14), n);
	vec3 rock = vec3(0.3, 0.26, 0.23) * (0.7 + 0.6 * noise(world.xz * 0.3 + world.y));
	vec3 sand = vec3(0.55, 0.47, 0.35);
	vec3 c = mix(grass, rock, smoothstep(0.86, 0.7, up.y));
	c = mix(c, sand, smoothstep(930.0, 960.0, world.z + n * 14.0));
	vec2 slab = abs(fract(world.xz / 3.0) - 0.5);
	float seam = smoothstep(0.47, 0.49, max(slab.x, slab.y)) * (1.0 - smoothstep(20.0, 60.0, length(VERTEX)));
	vec3 paving = vec3(0.3, 0.285, 0.27) * (0.85 + 0.25 * n) * (1.0 - seam * 0.4);
	ALBEDO = mix(c, paving, COLOR.r) * (1.0 - 0.3 * wetness);
	ROUGHNESS = mix(0.95, 0.4, wetness * COLOR.r);
}
