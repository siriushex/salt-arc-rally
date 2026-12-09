// Painterly light shared by the Mestia look. Truckful pass (docs/plans/
// 2026-12-08-truckful-look.md): warm-white sun, saturated cool-blue shadows,
// the shadow edge breaks into an ordered «print» dither instead of a blur.
// Works in forward_plus and gl_compatibility.
uniform vec3 shade_cool:source_color=vec3(.42,.51,.84);
uniform float shade_fill=.40;
uniform float wrap=.32;
uniform float print_px=2.;   // dither cell in screen pixels
uniform float print_amt=.9;  // 0 = soft edge (far ridges)
global uniform vec3 focus_pos;
// Where the car will be in ~1.3 s: the next bend stays clear too (Truckful report).
global uniform vec3 focus_ahead;

float ph(vec2 p){vec3 v=fract(p.xyx*.1031);v+=dot(v,v.yzx+33.33);return fract((v.x+v.y)*v.z);}
float pn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(ph(i),ph(i+vec2(1.,0.)),f.x),mix(ph(i+vec2(0.,1.)),ph(i+1.),f.x),f.y);}
float bayer2(vec2 a){a=floor(a);return fract(a.x*.5+a.y*a.y*.75);}
float bayer4(vec2 a){return bayer2(.5*a)*.25+bayer2(a);}
// Directional brush strokes: noise stretched along one axis, rotated per patch.
float strokes(vec2 p,float scale){
	float a=.5+(pn(p*.03)-.5)*.7;
	mat2 r=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
	vec2 q=r*p*scale+vec2(0.,pn(p*.4)*.8);
	return pn(q*vec2(.35,3.2))*.65+pn(q*vec2(.7,6.1)+7.3)*.35;
}

void light(){
	float ndl=dot(NORMAL,LIGHT);
	if(!LIGHT_IS_DIRECTIONAL){
		// Lamps and headlights (Truckful 11): a flat bright pool with a hard
		// dithered rim, no cool fill outside it.
		float b=bayer4(FRAGCOORD.xy/print_px);
		float rim=smoothstep(.015,.09,ATTENUATION);
		float pool=mix(rim,mix(rim,step(b*.92+.04,rim),step(.02,rim)*step(rim,.98)),print_amt);
		DIFFUSE_LIGHT+=LIGHT_COLOR*clamp(ndl*.7+.3,0.,1.)*pool*(.45+.55*ATTENUATION)/3.1416;
	}else{
	float w=clamp((ndl+wrap)/(1.+wrap),0.,1.);
	float lit=smoothstep(.08,.62,w)*.82+w*.18;
	// Shadow edge: penumbra turns into a 4x4 ordered dither (Truckful 01-road).
	float b=bayer4(FRAGCOORD.xy/print_px);
	float a=smoothstep(.06,.94,ATTENUATION);
	float band=smoothstep(.3,.7,ATTENUATION);
	a=mix(a,mix(band,step(b,band),step(.04,band)*step(band,.96)),print_amt);
	float sh=min(lit,a);
	DIFFUSE_LIGHT+=LIGHT_COLOR*sh/3.1416;
	DIFFUSE_LIGHT+=shade_cool*shade_fill*(1.-sh)*length(LIGHT_COLOR)/3.1416*.55;
	}
}

// 1 where a fragment sits between the camera and the car, near the car on
// screen: callers discard it through a dither so the car stays readable
// through foreground trees (Truckful 02-occlusion).
float _cut_at(vec3 f,float rad,vec3 wpos,vec3 cam,vec2 suv,mat4 proj,mat4 view,vec2 vp){
	if(f.y<-500.) return 0.;
	vec4 cp=proj*view*vec4(f,1.);
	if(cp.w<=0.) return 0.;
	vec2 fuv=cp.xy/cp.w*.5+.5;
	fuv.y=1.-fuv.y;
	vec2 d=(suv-fuv)*vec2(vp.x/vp.y,1.);
	float r=length(d);
	float fd=length(f-cam);
	float pd=length(wpos-cam);
	float before=1.-smoothstep(fd-3.,fd-1.,pd);
	return before*(1.-smoothstep(rad*.45,rad,r));
}
float focus_cut(vec3 wpos,vec3 cam,vec2 suv,mat4 proj,mat4 view,vec2 vp){
	return max(_cut_at(focus_pos,.30,wpos,cam,suv,proj,view,vp),
		_cut_at(focus_ahead,.2,wpos,cam,suv,proj,view,vp)*.85);
}
