shader_type spatial;
// Mestia spray droplet: two flat tones like the painted water (lit white,
// a teal belly away from the sun). No outline: drops are stretched along
// their speed into strokes, big faint ones make the mist sheet.
render_mode blend_mix, unshaded, depth_draw_never, cull_back;
uniform vec3 sun_dir = vec3(.45, .8, .35);
uniform vec4 lit : source_color = vec4(.96, .99, 1., 1.);
uniform vec4 shade : source_color = vec4(.55, .82, .86, 1.);
void fragment() {
	vec3 sv = normalize((VIEW_MATRIX * vec4(sun_dir, 0.)).xyz);
	float l = dot(NORMAL, sv);
	vec3 c = mix(shade.rgb, lit.rgb, step(-.25, l));
	ALBEDO = c * mix(vec3(1.), COLOR.rgb / max(.001, max(COLOR.r, max(COLOR.g, COLOR.b))), .15);
	ALPHA = COLOR.a > .02 ? min(1., COLOR.a * 1.25) : 0.;
}
