shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float wave_speed = 1.0;
uniform float foam_amount = 1.0;
uniform float wave_scale = 1.0;
uniform vec3 shallow : source_color = vec3(0.34,0.70,0.67);
uniform vec3 deep : source_color = vec3(0.08,0.35,0.49);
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
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_position.xz;
	float edge = shore(p.x) - p.y;
	float runup = dot(vec2(
		sin((TIME*wave_speed) * 1.24 + p.x * 0.17), field(vec2(p.x * 0.43, (TIME*wave_speed) * 0.42)) - 0.5
	), vec2(0.82, 0.94));
	if (edge + runup < -0.55) {
		discard;
	}
	float depth = max(0.0, edge + runup);
	float swell = sin(p.y * 1.36 + p.x * 0.27 + (TIME*wave_speed) * 1.42 + field(p * 0.25) * 3.2);
	vec2 flow = p * vec2(1.15, 2.6) + vec2((TIME*wave_speed) * 0.34, -(TIME*wave_speed) * 1.45);
	float chop = field(flow) - 0.5;
	float flecks = field(flow * 3.67 + chop * 1.25);
	float lace = smoothstep(0.37, 0.74, flecks * 0.57 + field(flow * 1.1) * 0.43);
	float foam = (1.0 - smoothstep(0.13, 1.48, depth + chop * 1.1)) * lace;
	float sweeping = depth - 2.35 + sin(p.x * 0.32 - (TIME*wave_speed) * 1.2) * 0.94 + chop;
	foam += (1.0 - smoothstep(0.05, 0.54, abs(sweeping))) * lace * 0.71;
	float breaker = sin(depth * 1.29 + (TIME*wave_speed) * 1.36 + 2.8 * field(p*0.34) + chop * 1.9);
	foam += smoothstep(0.69, 0.995, breaker) * (0.1 + 0.65 * lace) * (1.0 - smoothstep(3.0, 14.0, depth));
	vec3 aqua = mix(shallow, deep, smoothstep(1.0, 16.0, depth));
	aqua += swell * 0.014 + chop * 0.027 + smoothstep(0.76, 0.99, flecks) * 0.034;
	ALBEDO = mix(aqua, vec3(0.96, 1.0, 0.98), min(foam*foam_amount, 0.98));
	ROUGHNESS = 0.325 + foam * 0.43;
	SPECULAR = 0.29;
	NORMAL_MAP = vec3(0.5 + swell * 0.062 * wave_scale, 0.5 + chop * 0.23 * wave_scale, 1.0);
}
