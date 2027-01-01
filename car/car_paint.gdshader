shader_type spatial;
// Car paint: finish, wraps, dents and scratches, all in the car's own space.

uniform vec3 base : source_color = vec3(0.8, 0.3, 0.15);
uniform vec3 accent : source_color = vec3(0.95, 0.93, 0.9);
uniform int wrap = 0;
uniform float metal = 0.3;
uniform float rough = 0.28;
uniform float coat = 1.0;
// Up to six dents: where, and how deep.
uniform vec4 dents[6];
uniform float wear = 0.0;

varying vec3 spot;
varying vec3 facing;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	spot = VERTEX;
	facing = NORMAL;
	for (int i = 0; i < 6; i++) {
		float near = 1.0 - smoothstep(0.0, 0.75, distance(VERTEX, dents[i].xyz));
		VERTEX -= normalize(dents[i].xyz * vec3(1.0, 0.0, 1.0) + vec3(0.0001)) * near * dents[i].w * (0.7 + 0.6 * hash(VERTEX.xz * 7.0));
	}
}

void fragment() {
	// Flat coordinates: from above on top surfaces, from the side on the flanks.
	vec2 flat_at = abs(facing.y) > 0.6 ? spot.xz : spot.yz;
	float mask = 0.0;
	if (wrap == 1) {
		mask = step(0.1, abs(spot.x)) * step(abs(spot.x), 0.3) * step(0.5, facing.y);
	} else if (wrap == 2) {
		mask = step(spot.y, 0.56);
	} else if (wrap == 3) {
		mask = step(0.52, noise(flat_at * 3.2) * 0.65 + noise(flat_at * 7.0 + 9.0) * 0.35);
	} else if (wrap == 4) {
		vec2 c = floor(flat_at * 5.0);
		mask = mod(c.x + c.y, 2.0) * step(0.2, spot.z);
	} else if (wrap == 5) {
		mask = smoothstep(-1.4, 1.6, spot.z);
	} else if (wrap == 6) {
		float tongue = noise(vec2(spot.y * 7.0 + spot.x * 5.0, spot.z * 1.2)) * 1.5;
		mask = step(spot.z + 1.5, tongue);
	} else if (wrap == 7) {
		mask = step(0.0, sin((spot.y + sin(spot.z * 2.6) * 0.12) * 32.0)) * step(spot.y, 0.75);
	}
	vec3 color = mix(base, accent, mask);
	float scratch = step(1.0 - wear * 0.35, noise(vec2(spot.z * 6.0, spot.y * 90.0 + spot.x * 60.0))) * step(0.01, wear);
	color = mix(color, vec3(0.42, 0.42, 0.43), scratch * 0.8);
	color *= 1.0 - wear * 0.25 * noise(flat_at * 5.0);
	ALBEDO = color;
	METALLIC = metal;
	ROUGHNESS = mix(rough, 0.75, max(scratch, wear * 0.4));
	CLEARCOAT = coat * (1.0 - wear * 0.7);
	CLEARCOAT_ROUGHNESS = 0.08;
}
