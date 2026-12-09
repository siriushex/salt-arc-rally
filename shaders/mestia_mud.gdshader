shader_type spatial;
// Logging-track mud patch for Mestia (offroad plan step 3). The mesh fills the
// 1 m terrain cells AlpineLand leaves open; the rut map (RutMap) pushes the
// vertices down into ruts and up into berms. Truckful painterly: flat warm
// mud planes with short strokes, lilac sky in the rut puddles, lit ochre
// berms; the outer ring repeats the meadow of mestia.gdshader exactly so the
// seam disappears (keep the grass block in sync with that file).
render_mode cull_disabled;
#include "res://shaders/painterly.gdshaderinc"
uniform vec4 meadow:source_color=vec4(.47,.64,.23,1.);
uniform vec4 meadow_dry:source_color=vec4(.72,.72,.29,1.);
uniform vec4 meadow_deep:source_color=vec4(.28,.46,.2,1.);
uniform vec4 dirt:source_color=vec4(.60,.45,.31,1.);
uniform vec4 mud:source_color=vec4(.40,.28,.20,1.);
uniform vec4 mud_dark:source_color=vec4(.26,.19,.15,1.);
uniform vec4 berm:source_color=vec4(.68,.52,.34,1.);
uniform vec4 puddle:source_color=vec4(.55,.60,.80,1.);
uniform sampler2D ruts:filter_linear,repeat_disable;
uniform vec4 rut_rect=vec4(0.,0.,1.,1.);
uniform float rut_cell=.25;
varying vec3 wp;
varying float rut_d;
varying float weight;
varying float wet;
varying float lane;
float rut_at(vec2 xz){
	vec2 uv=(xz-rut_rect.xy)/rut_rect.zw;
	if(uv.x<0. || uv.y<0. || uv.x>1. || uv.y>1.) return 0.;
	return texture(ruts,uv).r;
}
float rand2(vec2 p){vec3 v=fract(p.xyx*.1031);v+=dot(v,v.yzx+33.33);return fract((v.x+v.y)*v.z);}
vec2 rand22(vec2 p){return vec2(rand2(p),rand2(p+17.31));}
float field(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(rand2(i),rand2(i+vec2(1.,0.)),f.x),mix(rand2(i+vec2(0.,1.)),rand2(i+1.),f.x),f.y);}
float seg(vec2 p,vec2 a,vec2 b){vec2 pa=p-a,ba=b-a;float h=clamp(dot(pa,ba)/dot(ba,ba),0.,1.);return length(pa-ba*h);}
float dashes(vec2 p,float cell,float lean,float px){
	vec2 q=p/cell;
	vec2 i=floor(q);
	float r=0.;
	for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){
		vec2 g=i+vec2(float(x),float(y));
		vec2 h=rand22(g);
		vec2 c=g+h;
		float a=lean+(h.x-.5)*.9;
		vec2 dir=vec2(cos(a),sin(a))*(.35+.25*h.y);
		float d=seg(q,c-dir*.5,c+dir*.5);
		float w=.07+.03*h.x;
		float m=1.-smoothstep(w-px,w+px,d);
		float sgn=rand2(g+5.1)<.55?1.:-1.;
		r=abs(m)>abs(r)?m*sgn:r;
	}
	return r;
}
void vertex(){
	wp=VERTEX;
	weight=UV2.x;
	wet=UV2.y;
	lane=UV.x;
	rut_d=rut_at(wp.xz)*weight;
	float e=rut_cell;
	vec2 g=vec2(rut_at(wp.xz+vec2(e,0.))-rut_at(wp.xz-vec2(e,0.)),
		rut_at(wp.xz+vec2(0.,e))-rut_at(wp.xz-vec2(0.,e)))/(2.*e)*weight;
	VERTEX.y+=rut_d;
	wp.y+=rut_d;
	NORMAL=normalize(NORMAL+vec3(-g.x,0.,-g.y));
}
void fragment(){
	vec2 p=wp.xz;
	float px=length(fwidth(p));
	float big=field(p*.021)-.5;
	float mid=field(p*.07)-.5;
	// --- Meadow, identical to mestia.gdshader (grass far from the road). ---
	float t=smoothstep(-.2,.3,big+.4*mid);
	vec3 grass=mix(meadow_deep.rgb,meadow.rgb,smoothstep(-.35,-.05,big+.3*mid));
	grass=mix(grass,meadow_dry.rgb,t*.75);
	float near1=1.-smoothstep(.06,.16,px);
	float near2=1.-smoothstep(.12,.35,px);
	float d1=dashes(p,.32,.6,px/.32*1.2)*near1;
	float d2=dashes(p+3.7,.7,.4,px/.7*1.2)*near2;
	vec3 lit=mix(meadow_dry.rgb*1.12,vec3(.95,.90,.45),.4);
	vec3 dark=meadow_deep.rgb*.72;
	grass=mix(grass,lit,max(d1,0.)*.7+max(d2,0.)*.55);
	grass=mix(grass,dark,max(-d1,0.)*.55+max(-d2,0.)*.45);
	vec2 fc=floor(p/1.1);
	vec2 fo=(fc+.2+rand22(fc)*.6)*1.1;
	float fl=rand2(fc+9.3);
	float fr=.045+.03*rand2(fc+2.2);
	float flower=(1.-smoothstep(fr-px,fr+px,length(p-fo)))*step(fl,.16)*near1;
	vec3 fcol=fl<.05?vec3(.97,.96,.92):(fl<.09?vec3(.96,.62,.72):(fl<.13?vec3(.98,.86,.35):vec3(.62,.72,.98)));
	grass=mix(grass,fcol,flower);
	grass=mix(grass,grass*vec3(1.05,1.02,.9),smoothstep(.1,.4,big));
	// --- Track: two dirt lanes, grass crown on dry stretches, mud when wet. ---
	float a=abs(lane);
	float rag=.5*mid+.35*(field(p*2.3)-.5)+.3*max(d1,0.);
	float width=mix(1.55,2.45,wet);
	float track=1.-smoothstep(width-.15,width+.2,a+rag*.9);
	float crown=(1.-smoothstep(.25,.5,a+rag*.4))*(1.-smoothstep(.15,.45,wet));
	track*=1.-crown*.85;
	// Painted mud: big flat patches, strokes along the track.
	float st=strokes(p*vec2(1.,.6),2.2)-.5;
	vec3 m=mix(dirt.rgb,mud.rgb,smoothstep(.05,.45,wet+.25*mid));
	m=mix(m,mud_dark.rgb,smoothstep(.55,.95,wet+.3*big)*.6);
	m*=1.+.16*st+.08*(field(p*.9)-.5);
	// Old tyre lanes of the logging trucks (slightly darker, polished).
	float lanes=1.-smoothstep(.22,.45,abs(a-.85)+.1*mid);
	m=mix(m,m*.84,lanes*.6);
	// Fresh ruts and berms from the rut map.
	float depth=clamp(-rut_d/.3,0.,1.);
	float rise=clamp(rut_d/.05,0.,1.);
	m=mix(m,mud_dark.rgb*(1.+.2*st),smoothstep(.1,.6,depth));
	m=mix(m,berm.rgb*(1.+.25*st),rise*.7);
	// Tread chevrons pressed into the rut floor.
	float tread=step(.55,fract((p.y+abs(fract(p.x*1.6)-.5)*.6)*4.5));
	m*=1.-.12*tread*smoothstep(.15,.5,depth)*near1;
	// Puddles: lilac sky in deep, wet ruts, a darker rim, one glint stroke.
	float pool=smoothstep(.45,.75,depth*(.55+wet)+.18*(field(p*1.7)-.5));
	vec3 sky=puddle.rgb*(1.+.12*st);
	float glint=step(.86,strokes(p*vec2(.7,2.),3.))*pool;
	vec3 wetc=mix(mix(m,mud_dark.rgb*.8,smoothstep(.0,.25,pool)),sky,smoothstep(.3,.6,pool));
	wetc=mix(wetc,vec3(.93,.94,.98),glint*.6);
	m=mix(m,wetc,clamp(pool*1.4,0.,1.));
	float on_track=max(track,depth)*(1.-smoothstep(2.75,3.05,a));
	vec3 c=mix(grass,m,on_track);
	ALBEDO=c;
	ROUGHNESS=mix(1.,mix(.7,.15,pool),on_track);
	SPECULAR=mix(.2,mix(.3,.6,pool),on_track);
}
