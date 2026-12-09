shader_type spatial;
// Floor of the Mestia crop field (offroad step 5): the stalk bases and soil
// between clumps, and the flattened straw where the car went (CrushMap R; GB the
// push direction -> streaks along it). Vertex colour picks wheat or corn.
render_mode diffuse_burley, specular_disabled;
uniform sampler2D crush : filter_linear, repeat_disable;
uniform vec4 crush_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec3 flat_col : source_color = vec3(.99, .92, .62);
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float h2(vec2 a){vec3 v=fract(a.xyx*.1031);v+=dot(v,v.yzx+33.33);return fract((v.x+v.y)*v.z);}
float n2(vec2 a){vec2 i=floor(a),f=fract(a);f=f*f*(3.-2.*f);
	return mix(mix(h2(i),h2(i+vec2(1.,0.)),f.x),mix(h2(i+vec2(0.,1.)),h2(i+1.),f.x),f.y);}
void fragment() {
	vec4 c = texture(crush, (wp.xz - crush_rect.xy) / crush_rect.zw);
	vec2 dir = (c.gb - .5) * 2.;
	dir = length(dir) > .1 ? normalize(dir) : vec2(0., 1.);
	// Streaks along the push: stalks lying side by side.
	vec2 along = vec2(dot(wp.xz, dir), dot(wp.xz, vec2(-dir.y, dir.x)));
	float streak = n2(vec2(along.x * .6, along.y * 9.));
	float flat_k = smoothstep(.35, .7, c.r);
	vec3 floor_col = pow(COLOR.rgb, vec3(2.2)) * (.8 + .35 * n2(wp.xz * 1.3)) * (.9 + .2 * n2(wp.xz * 6.1));
	vec3 lying = mix(flat_col * vec3(.66, .58, .42), flat_col, smoothstep(.4, .6, streak));
	ALBEDO = mix(floor_col, lying, flat_k);
	ROUGHNESS = 1.;
}
