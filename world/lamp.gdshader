shader_type spatial;
// Plain glowing surface that breathes with the song.
render_mode unshaded;

global uniform float song_pulse;
global uniform vec4 song_color : source_color;

void fragment() {
	ALBEDO = mix(vec3(1.0, 0.86, 0.66), song_color.rgb, 0.6) * (1.4 + song_pulse * 1.6);
}
