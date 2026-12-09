shader_type spatial;
// «Длинные тени Местии»: ground in two calm tones (meadow, road), no grit.
// Detail comes from light, shadows and tyre marks, not from texture noise.
render_mode cull_disabled;
#include "res://shaders/painterly.gdshaderinc"
uniform vec4 meadow:source_color=vec4(.545,.588,.341,1.);
uniform vec4 meadow_dry:source_color=vec4(.643,.631,.420,1.);
uniform vec4 road_tone:source_color=vec4(.522,.455,.376,1.);
uniform vec4 yard_tone:source_color=vec4(.643,.604,.525,1.);
uniform vec4 wet_tone:source_color=vec4(.380,.345,.290,1.);
uniform float road_half=4.7;
varying vec3 wp;
void vertex(){wp=VERTEX;}
float rand2(vec2 p){vec3 v=fract(p.xyx*.1031);v+=dot(v,v.yzx+33.33);return fract((v.x+v.y)*v.z);}
float field(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(rand2(i),rand2(i+vec2(1.,0.)),f.x),mix(rand2(i+vec2(0.,1.)),rand2(i+1.),f.x),f.y);}
void fragment(){
	vec2 p=wp.xz;
	float s=UV.y, bank=UV2.x, road=UV2.y;
	// Only large, slow tonal shapes: meadow patches tens of metres wide.
	float big=field(p*.021)-.5;
	float mid=field(p*.07)-.5;
	vec3 grass=mix(meadow.rgb,meadow_dry.rgb,smoothstep(-.18,.3,big+.35*mid));
	grass*=1.+.035*mid;
	// Road edge: a soft, slightly wavering line, no scatter.
	float edge=smoothstep(road_half-.25,road_half+.55,road+.45*mid);
	vec3 c=mix(road_tone.rgb*(1.+.03*big),grass,edge);
	// Worn wheel lines: two faint darker bands.
	float rut=1.-smoothstep(.12,.42,abs(road-.95));
	c*=1.-.07*rut*(1.-edge);
	// Yard at the start and the client's door: packed stone-dust tone.
	float yard=(1.-smoothstep(10.,18.,s))+smoothstep(226.,234.,s);
	c=mix(c,yard_tone.rgb*(1.+.025*mid),clamp(yard,0.,1.)*(1.-smoothstep(10.,16.,road)));
	// Wet dark band along the water.
	float wet=1.-smoothstep(.0,3.2,bank+.6*mid);
	c=mix(c,wet_tone.rgb,wet*.85);
	// Painterly strokes: grass blades flow along the slope, road gets dragged
	// brush marks along its length; both only shift value a few percent.
	float st=strokes(p,1.4)-.5;
	float along=pn(vec2(road*1.3,s*.18))-.5;
	c*=1.+mix(.18*st,.1*along,1.-edge);
	// Lit grass leans warm, patch hollows lean cool: colour, not grey.
	c=mix(c,c*vec3(1.05,1.01,.9),smoothstep(.1,.4,big)*edge);
	c=mix(c,c*vec3(.9,.95,1.06),smoothstep(.1,.45,-mid)*edge*.8);
	ALBEDO=c;
	ROUGHNESS=mix(1.,.55,wet);
	SPECULAR=.25;
}
