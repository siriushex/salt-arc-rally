shader_type spatial;
// Vertex-coloured Mestia meshes painted: large soft tonal patches, directional
// strokes, warmer tops / cooler feet, a height gradient on far ridges.
render_mode cull_disabled,specular_disabled;
#include "res://shaders/painterly.gdshaderinc"
uniform float stroke_amount=.075;
uniform float patch_amount=.06;
uniform float ridge=0.;   // 1 on the far mountain layer
uniform vec3 haze:source_color=vec3(.82,.75,.73);
varying vec3 wp;
varying vec3 wn;
void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=normalize((MODEL_MATRIX*vec4(NORMAL,0.)).xyz);
}
void fragment(){
	vec3 c=COLOR.rgb;
	c=mix(c/12.92,pow((c+.055)/1.055,vec3(2.4)),step(.04045,c));
	// Project on the dominant axis so walls get vertical strokes too.
	vec3 an=abs(wn);
	vec2 uvp=an.y>max(an.x,an.z)?wp.xz:(an.x>an.z?wp.zy:wp.xy);
	float sc=mix(1.,.08,ridge);
	float st=strokes(uvp*sc,1.6)-.5;
	float pa=pn(uvp*sc*.12)-.5;
	c*=1.+stroke_amount*2.*st*(1.-.6*ridge)+patch_amount*2.*pa;
	// Up-facing planes catch warm sky, down/side planes a touch cooler.
	c*=mix(vec3(.96,.98,1.04),vec3(1.04,1.01,.95),clamp(wn.y*.5+.5,0.,1.));
	// Far ridges: cool, darker valleys rising into warm lit peaks.
	float h=clamp((wp.y+20.)/220.,0.,1.);
	c=mix(c,c*mix(vec3(.82,.86,1.02),vec3(1.06,1.,.92),h),ridge);
	// Aerial perspective per ridge: each step back loses contrast into the
	// lilac haze, so the three rows separate (review #3).
	float far=smoothstep(240.,720.,length(wp-CAMERA_POSITION_WORLD));
	c=mix(c,haze*mix(.9,1.02,h),far*.62*ridge);
	ALBEDO=c;
	ROUGHNESS=1.;
}
