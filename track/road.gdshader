shader_type spatial;
// Road surface. UV is (meters from center, meters along). UV2 is (lane offset, lane half width).
// CUSTOM0 is (beat number, corner direction, song time, height).

global uniform float song_beat;
global uniform float song_pulse;
global uniform float song_energy;
global uniform vec4 song_color : source_color;
global uniform float lane_light;

varying vec4 info;

void vertex() {
	info = CUSTOM0;
}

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
	float blur = fwidth(d) + 0.01;
	return 1.0 - smoothstep(half_width - blur, half_width + blur, abs(d));
}

void fragment() {
	float patches = noise(UV * 0.11) * 0.6 + noise(UV * 0.5) * 0.4;
	float near = 1.0 - smoothstep(15.0, 50.0, length(VERTEX));
	float grain = noise(UV * 34.0) * near;
	float wet = smoothstep(0.5, 0.75, patches);
	ALBEDO = vec3(0.05, 0.052, 0.06) * (0.8 + patches * 0.4 + grain * 0.35);
	ROUGHNESS = mix(0.8, 0.22, wet);

	float from_lane = UV.x - UV2.x;
	float inside = abs(from_lane) / UV2.y;
	float away = info.x - song_beat; // Beats until the music gets here.
	float ahead = smoothstep(-1.0, 0.5, away) * (1.0 - smoothstep(14.0, 30.0, away));

	// Two edge lines, brighter on the outside of the coming corner.
	float left = line(from_lane + UV2.y, 0.1);
	float right = line(from_lane - UV2.y, 0.1);
	float halo = exp(-abs(abs(from_lane) - UV2.y) * 2.2) * 0.22;
	float edges = (left + right + halo) * (0.55 + song_pulse * 0.6);

	// A bar across the lane on each beat; every fourth is stronger.
	float beat = fract(info.x + 0.5) - 0.5;
	float per_meter = max(fwidth(info.x), 1e-5);
	float strong = step(0.5, 1.0 - mod(floor(info.x + 0.5), 4.0));
	float mark = (1.0 - smoothstep(0.0, per_meter + 0.03, abs(beat))) * step(inside, 1.0) * mix(0.22, 0.6, strong);

	// Chevrons drift forward and point the way the road turns.
	float lean = UV.y * 0.12 - song_beat * 0.25 - info.y * from_lane * 0.16;
	float chevron = smoothstep(0.72, 0.8, fract(lean)) * (1.0 - smoothstep(0.9, 0.98, fract(lean)));
	chevron *= step(inside, 0.94) * abs(info.y) * 0.16;

	float fill = step(inside, 1.0) * 0.035 * (1.0 + song_pulse);
	float glow = (edges + mark + chevron + fill) * mix(0.35, 1.0, ahead) * lane_light;
	EMISSION = song_color.rgb * glow * (1.6 + song_energy * 1.6);
}
