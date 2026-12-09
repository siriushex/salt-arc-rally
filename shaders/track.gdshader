shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float tread_strength = 1.0;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	float across = abs(UV.x - 0.5) * 2.0;
	float tyre_edge = 1.0 - smoothstep(0.55, 1.0, across);
	float tread = 0.78 + 0.22 * tread_strength * sin(UV.y * 32.0 - across * 4.8);
	float lip = smoothstep(0.48,0.79,across) * step(0.5, UV.x);
	ALBEDO = tint.rgb * (0.62 + across * 0.52) + vec3(0.28,0.21,0.11) * lip;
	ALPHA = tint.a * tyre_edge * tread;
}
