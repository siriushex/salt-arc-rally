shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float turbulence : hint_range(0.0,2.5) = 1.0;
varying vec4 tint;
varying vec2 seed;
float noise2(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	vec4 h=fract(sin(dot(i,vec2(41.3,289.1))+vec4(0.,41.3,289.1,330.4))*43751.5);
	return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}

void vertex() {
	tint = COLOR;
	seed = MODEL_MATRIX[3].xz*0.64;
	MODELVIEW_MATRIX[0] = vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0);
	MODELVIEW_MATRIX[1] = vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0);
	MODELVIEW_MATRIX[2] = vec4(0.0, 0.0, 1.0, 0.0);
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	vec2 uv = p*2.15 + seed + vec2(0.0,TIME*0.43);
	float n = (noise2(uv) + noise2(uv*2.29)*0.5 + noise2(uv*5.62)*0.23)/1.73;
	float cloud = (n-0.5)*turbulence;
	float falloff = 1.0-smoothstep(0.08,1.0,length(p)+cloud*0.51);
	ALBEDO=tint.rgb*(0.87-p.y*0.115+cloud*0.51);
	ALPHA=falloff*tint.a*clamp(0.7+cloud*1.03,0.1,1.0);
}
