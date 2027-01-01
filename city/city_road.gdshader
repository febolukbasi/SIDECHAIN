shader_type spatial;
// City asphalt with lane paint. UV: meters across and along. UV2: half width, kind.
// COLOR.r * 200: meters to the nearer junction's edge (negative inside it). COLOR.g: 1 where there's a signal.

global uniform float wetness;
global uniform float song_pulse;
global uniform float song_energy;
global uniform vec4 song_color : source_color;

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

float line(float d, float half_width) {
	float blur = fwidth(d) + 0.002;
	return 1.0 - smoothstep(half_width - blur, half_width + blur, abs(d));
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float x = UV.x;
	float y = UV.y;
	float half_width = UV2.x;
	float kind = floor(UV2.y + 0.5); // 0 avenue, 1 street, 2 lane, 3 highway, 4 hill
	float gap = (COLOR.r - 0.5) * 400.0;
	float patches = noise(world.xz * 0.07) * 0.6 + noise(world.xz * 0.4) * 0.4;
	vec3 color = vec3(0.085, 0.084, 0.088) * (0.8 + patches * 0.45);
	if (kind == 2.0) { // Old town is cobbled.
		vec2 c = vec2(x * 3.0 + step(1.0, mod(y * 4.5, 2.0)) * 0.5, y * 4.5);
		vec2 f = abs(fract(c) - 0.5);
		float seam = smoothstep(0.38, 0.48, max(f.x, f.y)) * (1.0 - smoothstep(0.2, 0.7, fwidth(c.y)));
		color = mix(vec3(0.19, 0.17, 0.155) * (0.75 + 0.5 * hash(floor(c))), vec3(0.07), seam * 0.7);
	}
	float open = smoothstep(0.0, 1.0, gap);
	float dash = step(fract(y / 9.0), 0.4);
	float paint = 0.0;
	if (kind == 0.0 || kind == 3.0) {
		paint = max(line(x - 0.18, 0.06), line(x + 0.18, 0.06));
		paint = max(paint, line(abs(x) - half_width * 0.5, 0.07) * dash);
	} else if (kind == 4.0) {
		paint = max(line(x - 0.12, 0.05), line(x + 0.12, 0.05));
	} else if (kind == 1.0) {
		paint = line(x, 0.07) * dash;
	}
	if (kind != 2.0) {
		paint = max(paint, line(abs(x) - half_width + 0.35, 0.06));
	}
	paint *= open;
	if (COLOR.g > 0.5) {
		// Stop line and crossing.
		paint = max(paint, step(3.6, gap) * step(gap, 4.0) * step(abs(x), half_width - 0.4));
		paint = max(paint, step(0.4, gap) * step(gap, 2.9) * step(fract(x * 0.9), 0.5) * step(abs(x), half_width - 0.5));
	}
	paint *= 0.7 + 0.3 * noise(world.xz * 5.0);
	float puddle = smoothstep(0.5, 0.75, noise(world.xz * 0.16 + 7.0)) * wetness;
	ALBEDO = mix(color * (1.0 - wetness * 0.35), vec3(0.78, 0.75, 0.68), paint * 0.85);
	ROUGHNESS = mix(mix(0.88 - patches * 0.15, 0.32, wetness), 0.04, puddle);
	SPECULAR = 0.5;
	EMISSION = song_color.rgb * song_pulse * song_energy * line(abs(x) - half_width + 0.12, 0.05) * open * 0.7;
}
