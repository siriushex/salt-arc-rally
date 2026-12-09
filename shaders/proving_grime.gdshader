shader_type spatial;
// Mud on the body as a material overlay. Low panels, wheel arches and the rear
// catch it first; splatter shape from noise in car space. `wet` darkens and
// glosses fresh mud; washing lowers `amount` below the water line.
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley;

uniform mat4 to_car;
uniform float amount = 0.0;
uniform float wet = 0.0;
uniform float wash_line = -10.0;
uniform float height = 1.4;
uniform vec3 mud_col : source_color = vec3(0.30, 0.22, 0.14);
uniform vec3 dry_col : source_color = vec3(0.55, 0.45, 0.33);

varying vec3 cp;

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float noise(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), u.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), u.x), u.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), u.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), u.x), u.y), u.z);
}

void vertex() {
	cp = (to_car * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += NORMAL * 0.004;
}

void fragment() {
	float low = 1.0 - smoothstep(-0.55, height * 0.55, cp.y);
	float rear = smoothstep(-0.5, 2.0, cp.z) * 0.25;
	float splat = noise(cp * 3.1) * 0.6 + noise(cp * 9.0) * 0.3 + noise(cp * 22.0) * 0.1;
	float drip = noise(vec3(cp.x * 14.0, cp.y * 1.5, cp.z * 14.0));
	float cover = amount * (0.08 + 1.35 * low + rear) - (1.0 - splat) * 0.9 + drip * 0.15 * amount;
	if (cp.y < wash_line) cover *= 0.0;
	float a = smoothstep(0.0, 0.25, cover);
	if (a < 0.01) discard;
	vec3 col = mix(dry_col, mud_col, clamp(wet + low * 0.4, 0.0, 1.0)) * (0.8 + 0.3 * splat);
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.35, wet);
	SPECULAR = mix(0.2, 0.5, wet);
	ALPHA = a * 0.97;
}
