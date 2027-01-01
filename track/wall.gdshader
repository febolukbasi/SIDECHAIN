shader_type spatial;
// Concrete barrier with a thin light strip that runs with the beat.

global uniform float song_beat;
global uniform float song_pulse;
global uniform vec4 song_color : source_color;

varying vec4 info;

void vertex() {
	info = CUSTOM0;
}

void fragment() {
	ALBEDO = vec3(0.34, 0.32, 0.31) * (0.9 + 0.1 * step(0.03, fract(UV.y / 6.0)));
	ROUGHNESS = 0.8;
	float strip = 1.0 - smoothstep(0.02, 0.05, abs(info.w - 0.5));
	float run = pow(max(0.0, 1.0 - abs(fract((info.x - song_beat) / 4.0) - 0.5) * 2.0), 3.0);
	EMISSION = song_color.rgb * strip * (0.5 + song_pulse * 1.2 + run * 2.0);
}
