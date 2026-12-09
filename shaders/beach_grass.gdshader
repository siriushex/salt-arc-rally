shader_type spatial;
render_mode cull_disabled;
uniform sampler2D leaf : source_color, filter_linear_mipmap_anisotropic;
void fragment() {
	vec3 sample_color = texture(leaf, UV).rgb;
	float brightness = max(sample_color.r, sample_color.g);
	ALPHA = smoothstep(0.004, 0.026, brightness);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALBEDO = sample_color * vec3(1.7, 1.36, 0.78);
	ROUGHNESS = 0.91;
}
