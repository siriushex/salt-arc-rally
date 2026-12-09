shader_type spatial;
// Lake and river surface. Colour from the depth (baked terrain height map),
// foam where it meets the shore, flow-scrolled ripples, and up to 24 ring
// waves started by the car (bow wave, wake, splashes).
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D heights : filter_linear, repeat_disable;
uniform vec4 height_rect = vec4(-150.0, -150.0, 300.0, 300.0);
uniform float level = 0.0;
uniform vec2 flow = vec2(0.0);
uniform float time_s = 0.0;
uniform vec4 rings[24];
uniform vec3 shallow : source_color = vec3(0.36, 0.62, 0.58);
uniform vec3 deep : source_color = vec3(0.05, 0.20, 0.27);
uniform vec3 muddy : source_color = vec3(0.45, 0.38, 0.24);
uniform float murk = 0.25;

varying vec3 wp;
varying float ring_h;
varying vec2 ring_n;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

// Sum of travelling rings: x,z centre, w start time, y strength.
void ring_field(vec2 p, out float h, out vec2 g) {
	h = 0.0; g = vec2(0.0);
	for (int i = 0; i < 24; i++) {
		vec4 r = rings[i];
		float age = time_s - r.w;
		if (r.y <= 0.0 || age < 0.0 || age > 3.5) continue;
		vec2 d = p - r.xz;
		float dist = length(d) + 1e-3;
		float front = age * 2.2 + 0.2;
		float x = dist - front;
		float env = exp(-x * x * 1.6) * exp(-age * 1.1) * r.y / (1.0 + dist * 0.35);
		float wave = sin(x * 5.0);
		h += wave * env * 0.09;
		g += d / dist * cos(x * 5.0) * 5.0 * env * 0.09;
	}
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h; vec2 g;
	ring_field(wp.xz, h, g);
	float swell = sin(wp.x * 0.45 + time_s * 1.3) * cos(wp.z * 0.38 - time_s * 1.1) * 0.025;
	VERTEX.y += h + swell;
	wp.y += h + swell;
	ring_h = h;
	ring_n = g;
}

void fragment() {
	vec2 uv = (wp.xz - height_rect.xy) / height_rect.zw;
	float ground = texture(heights, uv).r;
	float depth = max(level - ground, 0.0);
	// Two flow-scrolled noise layers for small ripples.
	vec2 p1 = wp.xz * 0.9 - flow * time_s * 0.9 + vec2(time_s * 0.05, 0.0);
	vec2 p2 = wp.xz * 1.7 - flow * time_s * 1.3 - vec2(0.0, time_s * 0.07);
	float e = 0.08;
	float n1 = noise(p1), n2 = noise(p2);
	vec2 grad = vec2(noise(p1 + vec2(e, 0)) - n1, noise(p1 + vec2(0, e)) - n1) / e * 0.06
		+ vec2(noise(p2 + vec2(e, 0)) - n2, noise(p2 + vec2(0, e)) - n2) / e * 0.035;
	grad *= 1.0 + length(flow) * 0.8;
	grad += ring_n;
	vec3 n = normalize(vec3(-grad.x, 1.0, -grad.y));
	NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
	float d01 = clamp(depth / 2.6, 0.0, 1.0);
	vec3 col = mix(shallow, deep, d01);
	col = mix(col, muddy, murk * (1.0 - d01) + clamp(ring_h * 3.0, 0.0, 0.3));
	// Shore foam and wave crests.
	float foam_line = 1.0 - smoothstep(0.02, 0.22 + 0.1 * noise(wp.xz * 0.6 + time_s * 0.3), depth);
	float foam_tex = smoothstep(0.45, 0.75, noise(wp.xz * 3.2 - flow * time_s * 2.0 + time_s * 0.2));
	float crest = smoothstep(0.035, 0.08, ring_h) * (0.6 + 0.4 * foam_tex);
	float rapids = smoothstep(1.2, 2.4, length(flow)) * foam_tex * 0.35;
	float foam = clamp(foam_line * (0.45 + 0.55 * foam_tex) + crest + rapids, 0.0, 1.0);
	col = mix(col, vec3(0.93, 0.96, 0.95), foam);
	ALBEDO = col;
	ROUGHNESS = mix(0.04, 0.5, foam);
	SPECULAR = 0.55;
	METALLIC = 0.0;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALPHA = clamp(mix(0.45, 0.93, d01) + fres * 0.4 + foam, 0.0, 1.0) * smoothstep(0.0, 0.05, depth + 0.02);
}
