shader_type spatial;
render_mode cull_disabled;
// Dark tunnel with ribs of light that race toward the drop.

global uniform float song_beat;
global uniform float song_pulse;
global uniform vec4 song_color : source_color;

varying float beat;

void vertex() {
	beat = CUSTOM0.x;
}

void fragment() {
	ALBEDO = vec3(0.09);
	ROUGHNESS = 0.55;
	float half_beat = abs(fract(beat * 2.0) - 0.5) * 2.0;
	float rib = 1.0 - smoothstep(0.05, 0.11, half_beat);
	float wave = exp(-abs(beat - song_beat - 1.5) * 0.7);
	EMISSION = song_color.rgb * rib * (0.35 + wave * 2.6 + song_pulse * 0.5);
}
