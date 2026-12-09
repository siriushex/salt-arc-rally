shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D diffuse_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 surface_color : source_color = vec3(1.0);
uniform float surface_normal = 1.0;
uniform float gloss = 1.0;
uniform float uv_scale = 1.0;
varying vec3 world_position;

void vertex() {
	TANGENT = normalize(cross(NORMAL, vec3(0., 0., 1.)));
	BINORMAL = normalize(cross(TANGENT, NORMAL));
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_position.xz;
	vec2 uv = p * uv_scale * 0.187;
	vec3 aggregate = texture(diffuse_map, uv).rgb;
	float wet = texture(diffuse_map, p * 0.039).g + texture(diffuse_map, p.yx * 0.061).r * 0.42;
	float pool = 1.0 - smoothstep(0.11, 0.24, wet);
	ALBEDO = aggregate * vec3(0.48,0.54,0.59) * (1.0 - 0.34 * pool);
	NORMAL_MAP = texture(normal_map, uv).rgb;
	NORMAL_MAP_DEPTH = mix(0.31,0.045,pool);
	ROUGHNESS = mix(0.39,0.159,pool);
	SPECULAR = 0.78;
	ALBEDO *= surface_color;
	NORMAL_MAP_DEPTH *= surface_normal;
	ROUGHNESS = clamp(ROUGHNESS*gloss,0.02,1.0);
}
