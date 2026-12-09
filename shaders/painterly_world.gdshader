shader_type spatial;
// Vertex-coloured Mestia meshes painted (Truckful pass): flat colour planes,
// short strokes, warmer tops / cooler feet, aerial haze on far ridges, and
// foreground pieces between camera and car dissolve through a dither.
render_mode cull_disabled,specular_disabled;
#include "res://shaders/painterly.gdshaderinc"
uniform float stroke_amount=.085;
uniform float patch_amount=.05;
uniform float ridge=0.;
// 1 = never dissolved around the car (animals: they are the point of the shot).
uniform float keep=0.;
uniform float saturate=1.12;
uniform vec3 haze:source_color=vec3(.82,.75,.73);
varying vec3 wp;
varying vec3 wn;
void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=normalize((MODEL_MATRIX*vec4(NORMAL,0.)).xyz);
}
void fragment(){
	if(!IN_SHADOW_PASS && ridge<.5 && keep<.5){
		float cut=focus_cut(wp,CAMERA_POSITION_WORLD,SCREEN_UV,PROJECTION_MATRIX,VIEW_MATRIX,VIEWPORT_SIZE);
		if(cut*.8>bayer4(FRAGCOORD.xy/2.)) discard;
	}
	vec3 c=COLOR.rgb;
	c=mix(c/12.92,pow((c+.055)/1.055,vec3(2.4)),step(.04045,c));
	vec3 an=abs(wn);
	vec2 uvp=an.y>max(an.x,an.z)?wp.xz:(an.x>an.z?wp.zy:wp.xy);
	float sc=mix(1.,.08,ridge);
	float st=strokes(uvp*sc,1.6)-.5;
	float pa=pn(uvp*sc*.12)-.5;
	c*=1.+stroke_amount*2.*st*(1.-.6*ridge)+patch_amount*2.*pa;
	c*=mix(vec3(.94,.98,1.06),vec3(1.05,1.02,.93),clamp(wn.y*.5+.5,0.,1.));
	float l=dot(c,vec3(.2126,.7152,.0722));
	c=max(mix(vec3(l),c,mix(saturate,1.,ridge)),0.);
	float h=clamp((wp.y+20.)/220.,0.,1.);
	c=mix(c,c*mix(vec3(.82,.88,1.04),vec3(1.06,1.,.92),h),ridge);
	float far=smoothstep(240.,720.,length(wp-CAMERA_POSITION_WORLD));
	c=mix(c,haze*mix(.9,1.02,h),far*.42*ridge);
	ALBEDO=c;
	ROUGHNESS=1.;
}
