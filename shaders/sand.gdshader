shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D diffuse_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dunes : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 surface_color : source_color = vec3(1.0);
uniform float surface_normal = 1.0;
uniform float gloss = 1.0;
uniform float uv_scale = 1.0;
varying vec3 world_position;

float shore(float x) {
	return -67.0 + 5.2 * sin(x * 0.045) + 2.4 * cos(x * 0.092);
}

float hash_at(vec2 p) {
	p = fract(p * vec2(0.1031, 0.11369));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}

float field(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_at(i), hash_at(i + vec2(1.0, 0.0)), f.x),
		mix(hash_at(i + vec2(0.0, 1.0)), hash_at(i + vec2(1.0)), f.x), f.y);
}

void vertex() {
	TANGENT = normalize(cross(NORMAL, vec3(0., 0., 1.)));
	BINORMAL = normalize(cross(TANGENT, NORMAL));
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_position.xz;
	float damp = 1.0 - smoothstep(0.28, 5.6, p.y - shore(p.x) + field(p * 0.85) - 0.5);
	float broad = 0.68 * field(p * 0.082) + 0.24 * field(p * 0.235) + 0.08 * field(p * 0.894);
	vec2 uv = p * uv_scale * 0.145;
	vec3 detail = texture(diffuse_map, uv).rgb;
	vec3 macro = texture(dunes, p * 0.022 + broad * 0.033).rgb;
	vec3 sand = mix(mix(detail, macro, 0.27), vec3(0.63,0.465,0.315), 0.47);
	sand *= vec3(1.05,1.0,0.93) * (0.74 + 0.48 * broad);
	ALBEDO = sand * mix(vec3(1.0), vec3(0.51,0.53,0.57),damp);
	NORMAL_MAP = texture(normal_map, uv).rgb;
	NORMAL_MAP_DEPTH = mix(0.70,0.31,damp);
	ROUGHNESS = mix(0.86,0.25,damp);
	SPECULAR = mix(0.26,0.6,damp);
	ALBEDO *= surface_color;
	NORMAL_MAP_DEPTH *= surface_normal;
	ROUGHNESS = clamp(ROUGHNESS*gloss,0.02,1.0);
}
