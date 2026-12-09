shader_type spatial;
// Gomis Mta ground (docs/track_v1): the Mestia meadow (same strokes and flowers as
// shaders/mestia.gdshader) with a warm dirt mountain road: two darker tyre ruts,
// pebbles, a ragged grass verge; violet rock on steep faces; the Mestia lilac
// asphalt for the first metres past the seam.
// UV = (lateral right+, station), UV2 = (road half width, slope),
// COLOR = (yard gravel, mud, creek bed, lilac asphalt) masks.
render_mode cull_disabled;
#include "res://shaders/painterly.gdshaderinc"
uniform vec4 meadow:source_color=vec4(.47,.64,.23,1.);
uniform vec4 meadow_dry:source_color=vec4(.72,.72,.29,1.);
uniform vec4 meadow_deep:source_color=vec4(.28,.46,.2,1.);
uniform vec4 dirt:source_color=vec4(.80,.56,.38,1.);
uniform vec4 dirt_dark:source_color=vec4(.58,.38,.27,1.);
uniform vec4 rut:source_color=vec4(.52,.33,.25,1.);
uniform vec4 rock:source_color=vec4(.58,.55,.63,1.);
uniform vec4 rock_dark:source_color=vec4(.40,.38,.50,1.);
uniform vec4 road_tone:source_color=vec4(.50,.49,.62,1.);
uniform vec4 road_dark:source_color=vec4(.39,.38,.52,1.);
uniform vec4 mud:source_color=vec4(.30,.22,.18,1.);
uniform vec4 creek:source_color=vec4(.42,.50,.58,1.);
uniform float seam=710.;
varying vec3 wp;
varying vec4 mk;
varying vec3 wn;
void vertex(){wp=VERTEX;mk=COLOR;wn=NORMAL;}
float rand2(vec2 p){vec3 v=fract(p.xyx*.1031);v+=dot(v,v.yzx+33.33);return fract((v.x+v.y)*v.z);}
vec2 rand22(vec2 p){return vec2(rand2(p),rand2(p+17.31));}
float field(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(rand2(i),rand2(i+vec2(1.,0.)),f.x),mix(rand2(i+vec2(0.,1.)),rand2(i+1.),f.x),f.y);}
float seg(vec2 p,vec2 a,vec2 b){vec2 pa=p-a,ba=b-a;float h=clamp(dot(pa,ba)/dot(ba,ba),0.,1.);return length(pa-ba*h);}
vec4 vor(vec2 p){
	vec2 i=floor(p),f=fract(p);
	float d1=9.,d2=9.;vec2 id=vec2(0.);
	for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){
		vec2 g=vec2(float(x),float(y));
		vec2 o=g+rand22(i+g)*.85-f;
		float d=dot(o,o);
		if(d<d1){d2=d1;d1=d;id=i+g;}else if(d<d2){d2=d;}
	}
	return vec4(sqrt(d1),sqrt(d2)-sqrt(d1),id);
}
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
void fragment(){
	vec2 p=wp.xz;
	float lat=UV.x, s=UV.y, half_w=UV2.x, slope=UV2.y;
	float px=length(fwidth(p));
	float big=field(p*.021)-.5;
	float mid=field(p*.07)-.5;
	float fine=field(p*.6)-.5;
	// Meadow (identical recipe to Mestia).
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
	float flower=(1.-smoothstep(fr-px,fr+px,length(p-fo)))*step(fl,.2)*near1;
	vec3 fcol=fl<.12?vec3(.98,.80,.25):(fl<.16?vec3(.97,.96,.92):vec3(.96,.62,.72));
	grass=mix(grass,fcol,flower);
	// Rock faces on steep slopes (concept: grey-violet crags painted in big flat
	// planes). Facets: 9 m Voronoi cells on the face, each with its own tilt, lit
	// by the low sun in three flat steps; warm on the sun side, violet in shade.
	// Horizontal strata and downhill streaks; grass holds on the ledges.
	vec3 n=normalize(wn);
	vec2 hz=normalize(n.xz+vec2(1e-4));
	vec2 fq=vec2(dot(p,vec2(-hz.y,hz.x)),wp.y*1.35);  // across the face, up the face
	vec4 fv=vor(fq*.075);
	vec2 tilt=(rand22(fv.zw)-.5)*1.1;
	vec3 fn=normalize(n+vec3(tilt.x,0.,tilt.y)+vec3(0.,.25*(rand2(fv.zw+7.)-.5),0.));
	vec3 sun=normalize(vec3(-.8977,.4067,-.1583));
	float l=dot(fn,sun)*.5+.5;
	l=floor(l*3.)/3.;
	vec3 rk=mix(rock_dark.rgb*vec3(.86,.86,1.06),rock.rgb,l);
	rk=mix(rk,rk*vec3(1.08,1.,.9),step(.66,l));                 // warm sunlit planes
	float strata=smoothstep(.45,.5,fract(wp.y*.42+field(p*.04)*1.6))*(1.-smoothstep(.5,.62,fract(wp.y*.42+field(p*.04)*1.6)));
	rk=mix(rk,rock_dark.rgb*.82,strata*.12*near2);
	float streak=field(vec2(fq.x*.9,fq.y*.06))-.5;
	rk*=1.+streak*.06;
	float seam_l=(1.-smoothstep(.0,.05+px*.25,fv.y))*step(.62,rand2(fv.zw+3.));
	rk=mix(rk,rock_dark.rgb*.7,seam_l*.55*near2);
	float rockm=smoothstep(1.05,1.35,slope+.35*mid);
	float ledge=smoothstep(.62,.9,n.y+.25*mid+.15*(field(p*.3)-.5));  // flatter bits stay green
	rockm*=1.-ledge*.85;
	vec3 ground=mix(grass,rk,rockm);
	// Scree at the foot of the faces.
	float scree=smoothstep(.85,1.05,slope)*(1.-rockm)*step(.55,rand2(floor(p*1.3)));
	ground=mix(ground,mix(rock.rgb,rock_dark.rgb,rand2(floor(p*1.3)+2.)),scree*.6*near1);
	// Dirt road: warm, two ruts, pebbles, crown lighter.
	float al=abs(lat);
	vec3 rd=mix(dirt_dark.rgb,dirt.rgb,.55+.45*smoothstep(-.3,.3,big+mid*.6));
	rd*=1.+.06*fine;
	float wob=.12*sin(s*.31)+.06*sin(s*1.3);
	float ruts=1.-smoothstep(.22,.42,abs(al-.95-wob));
	rd=mix(rd,rut.rgb,ruts*.65);
	rd=mix(rd,dirt.rgb*1.08,(1.-smoothstep(.0,.35,al))*.35);
	vec2 pc=floor(p*2.2);
	vec2 po=(pc+.2+rand22(pc)*.6)/2.2;
	float peb=(1.-smoothstep(.035-px,.035+px,length(p-po)))*step(rand2(pc+4.4),.3)*near1;
	rd=mix(rd,vec3(.86,.80,.74),peb*.8);
	// Lilac asphalt where the Mestia road runs out (first metres past the seam).
	vec4 v=vor(p*.42);
	vec3 asph=mix(road_dark.rgb,road_tone.rgb,.45+.55*rand2(v.zw));
	rd=mix(rd,asph,mk.a*(1.-smoothstep(seam+25.,seam+40.,s)));
	float rag=.55*mid+.35*(field(p*2.3)-.5)+.25*max(d1,0.);
	float edge=smoothstep(half_w-.15,half_w+.35,al+rag*.8);
	// The yard (beyond the road end): gravel.
	float yardm=mk.r;
	vec3 c=mix(rd,ground,edge);
	vec3 grav=mix(dirt_dark.rgb,vec3(.78,.70,.62),.5+.5*rand2(floor(p*1.6)));
	c=mix(c,grav,yardm*.8);
	// Mud puddle and the creek bed.
	float mudm=mk.g;
	c=mix(c,mud.rgb*(1.+.15*fine),mudm*.9);
	float cr=mk.b;
	c=mix(c,creek.rgb*(1.+.2*fine),cr*.85);
	ALBEDO=c;
	ROUGHNESS=mix(1.,.35,max(mudm,cr)*.9);
	SPECULAR=mix(.2,.45,max(mudm,cr));
}
