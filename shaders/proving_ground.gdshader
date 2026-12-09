shader_type spatial;
// Proving ground terrain. A baked splat map (1 px per metre) blends grass,
// gravel, mud, asphalt and wet sand. The mud patch is a finer mesh displaced
// by the rut map: ruts sink, berms rise, water pools in the rut bottoms.
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D splat : filter_linear, repeat_disable;
uniform vec4 splat_rect = vec4(-150.0, -150.0, 300.0, 300.0);
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ruts : filter_linear, repeat_disable;
uniform vec4 rut_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform float rut_cell = 0.25;
uniform bool mud_mesh = false;
uniform bool use_fixed = false;
uniform vec4 fixed_splat = vec4(0.0);
uniform vec3 grass_tint : source_color = vec3(0.56, 0.78, 0.34);
uniform vec3 mud_tint : source_color = vec3(0.42, 0.30, 0.20);

varying vec3 world_pos;
varying float rut_d;
varying vec2 rut_g;

float rut_at(vec2 xz) {
	vec2 uv = (xz - rut_rect.xy) / rut_rect.zw;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) return 0.0;
	return texture(ruts, uv).r;
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	rut_d = 0.0;
	rut_g = vec2(0.0);
	if (mud_mesh) {
		rut_d = rut_at(world_pos.xz);
		float e = rut_cell;
		rut_g = vec2(rut_at(world_pos.xz + vec2(e, 0)) - rut_at(world_pos.xz - vec2(e, 0)),
			rut_at(world_pos.xz + vec2(0, e)) - rut_at(world_pos.xz - vec2(0, e))) / (2.0 * e);
		VERTEX.y += rut_d;
		world_pos.y += rut_d;
		NORMAL = normalize(NORMAL + vec3(-rut_g.x, 0.0, -rut_g.y));
	}
}

void fragment() {
	vec2 xz = world_pos.xz;
	vec4 w = use_fixed ? fixed_splat : texture(splat, (xz - splat_rect.xy) / splat_rect.zw);
	float macro = noise(xz * 0.07) * 0.6 + noise(xz * 0.23) * 0.4;
	float grass_w = clamp(1.0 - w.r - w.g - w.b - w.a, 0.0, 1.0);
	vec3 grass = texture(grass_tex, xz * 0.31).rgb * grass_tint * (0.85 + 0.35 * macro) * 1.6;
	vec3 dirt = texture(dirt_tex, xz * 0.22).rgb * vec3(1.02, 0.94, 0.84);
	vec3 mud = texture(mud_tex, xz * 0.27).rgb * mud_tint * 1.5;
	vec3 sand = texture(sand_tex, xz * 0.25).rgb * vec3(0.82, 0.74, 0.62);
	vec3 asphalt = texture(asphalt_tex, xz * 0.18).rgb * 0.9;
	// Break the hard edges between materials with noise.
	float edge = noise(xz * 1.3) - 0.5;
	vec4 ww = clamp(w + vec4(edge) * 0.35 * w * (1.0 - w) * 4.0, 0.0, 1.0);
	float gw = clamp(1.0 - ww.r - ww.g - ww.b - ww.a, 0.0, 1.0);
	float sum = gw + ww.r + ww.g + ww.b + ww.a + 1e-4;
	vec3 col = (grass * gw + mud * ww.r + dirt * ww.g + asphalt * ww.b + sand * ww.a) / sum;
	float rough = (0.92 * gw + 0.55 * ww.r + 0.9 * ww.g + 0.78 * ww.b + 0.7 * ww.a) / sum;
	float spec = 0.3;
	if (mud_mesh) {
		// Fresh ruts: darker, wetter, glossy puddles in the deepest parts.
		float depth = clamp(-rut_d / 0.35, 0.0, 1.0);
		float berm = clamp(rut_d / 0.06, 0.0, 1.0);
		col = mix(col, col * vec3(0.55, 0.48, 0.42), depth);
		col = mix(col, col * 1.18 + vec3(0.03, 0.02, 0.0), berm * 0.6);
		float puddle = smoothstep(0.55, 0.9, depth + (noise(xz * 2.0) - 0.5) * 0.25);
		col = mix(col, vec3(0.16, 0.12, 0.08), puddle * 0.7);
		rough = mix(rough, 0.08, puddle);
		rough = mix(rough, 0.35, depth * 0.6);
		spec = mix(spec, 0.6, puddle);
		// Tread marks across the rut floor.
		float tread = step(0.5, fract(dot(xz, vec2(0.7, 0.7)) * 5.0));
		col *= 1.0 - 0.08 * tread * depth;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
