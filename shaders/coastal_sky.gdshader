shader_type sky;
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;

void sky() {
	vec3 sky_color = texture(panorama, SKY_COORDS).rgb;
	if (AT_CUBEMAP_PASS) {
		COLOR = sky_color * 0.85;
	} else {
		// Keep the photographed lighting, but use an open horizon over the sea.
		float elevation = clamp(EYEDIR.y, 0.0, 1.0);
		vec3 blue = mix(vec3(0.70,0.85,0.98), vec3(0.08,0.32,0.66), pow(elevation, 0.48));
		vec3 high = texture(panorama, vec2(SKY_COORDS.x, 0.229 - elevation * 0.22)).rgb;
		float cloud = smoothstep(0.65, 1.68, high.r) * smoothstep(0.0, 0.23, elevation);
		COLOR = mix(blue, vec3(1.25,1.27,1.27), cloud * 0.80);
	}
}
