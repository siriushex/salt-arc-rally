shader_type spatial;
// Ground, Truckful pass (docs/plans/2026-12-08-truckful-look.md, кадры 01/17/18):
// saturated yellow-green meadow drawn with short strokes and flower dots,
// lilac-grey patched asphalt with cracks, worn white markings, a ragged edge
// where grass spills onto the road. Marks fade out before they alias.
render_mode cull_disabled;
#include "res://shaders/painterly.gdshaderinc"
uniform vec4 meadow:source_color=vec4(.47,.64,.23,1.);
uniform vec4 meadow_dry:source_color=vec4(.72,.72,.29,1.);
uniform vec4 meadow_deep:source_color=vec4(.28,.46,.2,1.);
uniform vec4 road_tone:source_color=vec4(.50,.49,.62,1.);
uniform vec4 road_dark:source_color=vec4(.39,.38,.52,1.);
uniform vec4 paint_tone:source_color=vec4(.92,.94,.97,1.);
uniform vec4 yard_tone:source_color=vec4(.66,.62,.66,1.);
uniform vec4 wet_tone:source_color=vec4(.30,.33,.30,1.);
uniform float road_half=4.7;
uniform float client_s=234.;
uniform float centre_line=1.;
// Forest stretch by station (route 1): floor in the canopy's shade (Truckful 07/08).
uniform vec2 forest_s=vec2(-1.,-1.);
varying vec3 wp;
void vertex(){wp=VERTEX;}
float rand2(vec2 p){vec3 v=fract(p.xyx*.1031);v+=dot(v,v.yzx+33.33);return fract((v.x+v.y)*v.z);}
vec2 rand22(vec2 p){return vec2(rand2(p),rand2(p+17.31));}
float field(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(rand2(i),rand2(i+vec2(1.,0.)),f.x),mix(rand2(i+vec2(0.,1.)),rand2(i+1.),f.x),f.y);}
float seg(vec2 p,vec2 a,vec2 b){vec2 pa=p-a,ba=b-a;float h=clamp(dot(pa,ba)/dot(ba,ba),0.,1.);return length(pa-ba*h);}
// Voronoi: x = distance to nearest seed, y = edge distance, zw = cell id.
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
// Short grass strokes: one dash per cell, leaning one way with jitter.
// Returns signed tone: >0 lit yellow dash, <0 dark green dash, 0 none.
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
	float s=UV.y, bank=UV2.x, road=UV2.y;
	float px=length(fwidth(p));
	float big=field(p*.021)-.5;
	float mid=field(p*.07)-.5;
	float fine=field(p*.6)-.5;
	// Meadow: three greens in big flat patches.
	float t=smoothstep(-.2,.3,big+.4*mid);
	vec3 grass=mix(meadow_deep.rgb,meadow.rgb,smoothstep(-.35,-.05,big+.3*mid));
	grass=mix(grass,meadow_dry.rgb,t*.75);
	// Short strokes in two sizes and flower dots; fade with distance.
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
	// Asphalt: patched lilac-grey slabs, dark cracks on some cell edges.
	vec4 v=vor(p*.42);
	float tone=rand2(v.zw);
	vec3 asph=mix(road_dark.rgb,road_tone.rgb,.45+.55*tone);
	asph*=1.+.05*fine;
	float crack=(1.-smoothstep(.015,.05+px*.4,v.y))*step(.55,rand2(v.zw+3.))*near2;
	asph=mix(asph,road_dark.rgb*.78,crack*.8);
	// Markings: dashed centre, worn edge lines.
	float wear=smoothstep(-.1,.25,field(p*1.7)-.5+.2);
	float cl=(1.-smoothstep(.07,.07+px,road))*step(fract(s/5.5),.45)*centre_line;
	float el=(1.-smoothstep(.07,.07+px,abs(road-(road_half-.45))));
	asph=mix(asph,paint_tone.rgb,max(cl,el)*wear*.9);
	// Ragged edge: grass spills over in clumps.
	float rag=.55*mid+.35*(field(p*2.3)-.5)+.25*max(d1,0.);
	float edge=smoothstep(road_half-.1,road_half+.15,road+rag);
	vec3 c=mix(asph,grass,edge);
	float yard=(1.-smoothstep(10.,18.,s))+smoothstep(client_s-8.,client_s,s)*(1.-smoothstep(client_s+22.,client_s+34.,s));  // Gomis road runs on past the client
	vec3 yc=yard_tone.rgb*(1.+.06*(rand2(floor(p*1.4))-.5));
	c=mix(c,yc,clamp(yard,0.,1.)*(1.-smoothstep(10.,16.,road)));
	float wet=1.-smoothstep(.0,3.2,bank+.6*mid);
	c=mix(c,wet_tone.rgb,wet*.85);
	c=mix(c,c*vec3(1.05,1.02,.9),smoothstep(.1,.4,big)*edge);
	float fm=forest_s.y>0.?smoothstep(forest_s.x-4.,forest_s.x+14.,s)*(1.-smoothstep(forest_s.y-14.,forest_s.y+4.,s)):0.;
	vec3 floorc=mix(vec3(.12,.24,.19),vec3(.2,.32,.2),smoothstep(-.2,.3,big+.4*mid));
	floorc=mix(floorc,vec3(.33,.4,.22),max(d1,0.)*.5);
	c=mix(c,floorc,fm*edge*.85);
	c=mix(c,c*vec3(.78,.8,.86),fm*(1.-edge));
	ALBEDO=c;
	ROUGHNESS=mix(1.,.55,wet);
	SPECULAR=.2;
}
