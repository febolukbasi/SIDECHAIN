shader_type spatial;
// One capsule, dressed: shoes, trousers, top, skin, hair.
varying vec3 at;
varying flat vec4 who;

void vertex() {
	who = INSTANCE_CUSTOM;
	at = VERTEX;
	// Shoulders and waist.
	VERTEX.xz *= mix(0.75, 1.0, smoothstep(-0.9, 0.3, VERTEX.y)) * (1.0 - 0.45 * smoothstep(0.42, 0.52, VERTEX.y));
	VERTEX.z *= 0.75;
}

vec3 pick(float v) {
	return 0.4 + 0.3 * cos(6.283 * (v + vec3(0.0, 0.15, 0.3)));
}

void fragment() {
	vec3 skin = mix(vec3(0.85, 0.65, 0.5), vec3(0.3, 0.19, 0.13), who.a);
	vec3 c = at.y < -0.78 ? vec3(0.08) : at.y < -0.05 ? mix(vec3(0.12, 0.14, 0.2), vec3(0.35, 0.3, 0.25), who.g) : at.y < 0.45 ? pick(who.r) * 0.9 : skin;
	if (at.y > 0.72 || (at.y > 0.56 && at.z > 0.04)) {
		c = mix(vec3(0.06, 0.05, 0.04), vec3(0.5, 0.36, 0.2), who.b * who.b);
	}
	ALBEDO = c;
	ROUGHNESS = 0.9;
}
