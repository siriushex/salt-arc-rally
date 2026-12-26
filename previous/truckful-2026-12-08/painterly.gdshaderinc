// Painterly light shared by the Mestia look (references/north_shore/ANALYSIS.md):
// warm sun, soft wrapped terminator, shadows take a cool violet-blue fill
// instead of going grey. Works in forward_plus and gl_compatibility.
uniform vec3 shade_cool:source_color=vec3(.36,.42,.66);
uniform float shade_fill=.30;
uniform float wrap=.32;

float ph(vec2 p){vec3 v=fract(p.xyx*.1031);v+=dot(v,v.yzx+33.33);return fract((v.x+v.y)*v.z);}
float pn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(ph(i),ph(i+vec2(1.,0.)),f.x),mix(ph(i+vec2(0.,1.)),ph(i+1.),f.x),f.y);}
// Directional brush strokes: noise stretched along one axis, rotated per patch.
float strokes(vec2 p,float scale){
	// Small per-patch tilt only: a full turn swirls the noise into rings.
	float a=.5+(pn(p*.03)-.5)*.7;
	mat2 r=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
	vec2 q=r*p*scale+vec2(0.,pn(p*.4)*.8);
	return pn(q*vec2(.35,3.2))*.65+pn(q*vec2(.7,6.1)+7.3)*.35;
}

void light(){
	float ndl=dot(NORMAL,LIGHT);
	float w=clamp((ndl+wrap)/(1.+wrap),0.,1.);
	// Soft two-step ramp: painted look without hard cel bands.
	float lit=smoothstep(.08,.62,w)*.82+w*.18;
	float sh=min(lit,ATTENUATION);
	DIFFUSE_LIGHT+=LIGHT_COLOR*sh/3.1416;
	// Cool fill where the sun does not reach (only from the main, shadowed light).
	DIFFUSE_LIGHT+=shade_cool*shade_fill*(1.-sh)*length(LIGHT_COLOR)/3.1416*.55;
}
