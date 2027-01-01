shader_type spatial;
render_mode unshaded;
// Dark by day, warm by night.
global uniform float night;

void fragment() {
	ALBEDO = mix(vec3(0.3), vec3(1.0, 0.82, 0.58) * 3.0, night);
}
