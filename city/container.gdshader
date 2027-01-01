shader_type spatial;
// Ribbed shipping container; INSTANCE_CUSTOM is its color.
varying flat vec4 tint;
varying vec3 at;

void vertex() {
	tint = INSTANCE_CUSTOM;
	at = VERTEX;
}

void fragment() {
	float rib = smoothstep(0.35, 0.5, abs(fract(at.x * 2.5) - 0.5));
	ALBEDO = tint.rgb * (0.75 + 0.25 * rib);
	ROUGHNESS = 0.7;
}
