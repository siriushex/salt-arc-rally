shader_type spatial;
// Crops, tall grass and reeds as MultiMesh clumps. Each blade bends with
// height²: wind gusts, a live push away from the car's hull, and the
// persistent crush map (R amount, GB direction). Wheat and corn stay flat once
// crushed past 0.7; grass springs back halfway.
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D crush : filter_linear, repeat_disable;
uniform vec4 crush_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec3 car_pos = vec3(0.0, -100.0, 0.0);
uniform vec3 car_fwd = vec3(0.0, 0.0, -1.0);
uniform vec3 car_vel = vec3(0.0);
uniform vec2 car_half = vec2(1.0, 2.2);
uniform float height = 1.0;
uniform float stiffness = 1.0;
uniform float springback = 0.0;
uniform float time_s = 0.0;
uniform vec3 base_col : source_color = vec3(0.85, 0.70, 0.32);
uniform vec3 tip_col : source_color = vec3(0.98, 0.88, 0.52);
uniform vec3 crushed_col : source_color = vec3(0.62, 0.52, 0.28);

varying float tip;
varying float flat_amt;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h01 = clamp(VERTEX.y / height, 0.0, 1.0);
	tip = h01;
	float bendw = h01 * h01;
	// Wind: two travelling gusts.
	float gust = sin(root.x * 0.11 + time_s * 1.7) * 0.5 + sin(root.z * 0.17 + time_s * 2.3 + root.x * 0.05) * 0.5;
	vec2 wind = vec2(0.6, 0.25) * (0.12 + 0.1 * gust) / stiffness;
	// Persistent crush.
	vec2 cuv = (root.xz - crush_rect.xy) / crush_rect.zw;
	vec4 c = texture(crush, cuv);
	float crushed = c.r * (1.0 - springback);
	vec2 cdir = (c.gb - 0.5) * 2.0;
	if (length(cdir) < 0.1) cdir = vec2(0.0, 1.0);
	cdir = normalize(cdir);
	// Live push from the car hull (an oriented box in xz).
	vec2 rel = root.xz - car_pos.xz;
	vec2 fwd = normalize(car_fwd.xz + vec2(1e-4));
	vec2 side = vec2(-fwd.y, fwd.x);
	vec2 local = vec2(dot(rel, side), dot(rel, fwd));
	vec2 q = abs(local) - car_half;
	float outside = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
	float near = (1.0 - smoothstep(0.0, 1.4, outside)) * step(abs(root.y - car_pos.y), 2.5);
	vec2 away = normalize(side * sign(local.x) * 0.7 + normalize(car_vel.xz + fwd * 0.1) * 0.6);
	float push = near * clamp(0.4 + length(car_vel) * 0.12, 0.0, 1.0) / stiffness;
	flat_amt = max(crushed, push);
	vec2 dir = normalize(wind + cdir * crushed * 3.0 + away * push * 3.0 + vec2(1e-4));
	float lean = clamp(length(wind) + crushed * 1.45 + push * 1.2, 0.0, 1.45);
	// Rotate the blade about its root towards dir by lean (radians), in model
	// space (instances only carry yaw and scale, so the transpose maps the axis).
	float ang = lean * mix(bendw, h01, 0.5);
	vec3 axis_w = normalize(vec3(dir.y, 0.0, -dir.x));
	vec3 axis = normalize(transpose(mat3(MODEL_MATRIX)) * axis_w);
	float ca = cos(ang), sa = sin(ang);
	vec3 off = VERTEX;
	VERTEX = off * ca + cross(axis, off) * sa + axis * dot(axis, off) * (1.0 - ca);
}

void fragment() {
	vec3 col = mix(base_col, tip_col, tip);
	col = mix(col, crushed_col, clamp(flat_amt, 0.0, 1.0) * 0.6);
	ALBEDO = col * (0.75 + 0.25 * tip);
	BACKLIGHT = col * 0.35;
	ROUGHNESS = 0.85;
}
