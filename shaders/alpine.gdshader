shader_type spatial;
render_mode cull_disabled;
uniform vec4 surface_color:source_color=vec4(1.);
uniform vec4 dry:source_color=vec4(.851,.686,.439,1.);
uniform vec4 wet_earth:source_color=vec4(.38,.27,.20,1.);
uniform vec4 shadow_snow:source_color=vec4(.66,.77,.88,1.);
uniform float surface_normal=1.;
uniform float gloss=1.;
uniform float uv_scale=1.;
uniform float wetness=1.;
uniform float belt=4.35;
uniform float snowline=37.;
uniform float chapter=1.;
varying vec3 wp;
void vertex(){wp=VERTEX;}
float rand2(vec2 p){vec3 v=fract(p.xyx*.1031);v+=dot(v,v.yzx+33.33);return fract((v.x+v.y)*v.z);}
float field(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(rand2(i),rand2(i+vec2(1.,0.)),f.x),mix(rand2(i+vec2(0.,1.)),rand2(i+1.),f.x),f.y);}
void fragment(){
	vec2 p=wp.xz*uv_scale;
	float d=UV.x, s=UV.y, bank=UV2.x, road=UV2.y;
	float n=field(p*.26)-.5;
	float grit=field(p*7.)-.5;
	float fleck=field(p*31.)-.5;
	float grass=smoothstep(5.15,6.47,road+n*.8);
	float rough=.82;
	vec3 gravel=vec3(.348,.23,.126)*(1.+.21*n+.17*grit);
	vec3 c=mix(gravel,vec3(.089,.241,.043)*(1.+n*.6),grass);
	float rut=1.-smoothstep(.09,.29,abs(road-.96)+grit*.052);
	c*=1.-.119*rut;
	if(s<18. || (chapter<.5 && s>224.) || (chapter==1. && s>449.)){
		vec2 brick=p/vec2(.62,.32);
		brick.x+=mod(floor(brick.y),2.)*.5;
		vec2 cell=abs(fract(brick)-.5);
		float edge=smoothstep(.434,.5,max(cell.x,cell.y));
		c=mix(vec3(.46,.386,.304)*(.88+rand2(floor(brick))*.22-edge*.2),c,smoothstep(11.,14.,road));
		rough=.78;
	}
	if(chapter==1. && s>207. && s<455.){
		float beach=smoothstep(207.,222.,s)*(1.-smoothstep(445.,455.,s))*smoothstep(-11.,-7.,d+n);
		float damp=(1.-smoothstep(belt-.35,belt+.32,bank+.13*n))*wetness;
		vec3 sand=dry.rgb*(1.+.15*n+.075*grit+.087*fleck);
		sand*=mix(1.,.54,damp);
		sand*=1.-.065*sin(p.y*2.9+field(p*.6)*4.)*smoothstep(5.,9.,bank);
		c=mix(c,sand,beach);
		rough=mix(rough,mix(.91,.39,damp),beach);
	}
	if(chapter>1.5){
		if(s>55. && s<111.){ c=mix(c,vec3(.32,.265,.19),.72); rough=.43; }
		if(s>126. && s<298.){
			float mud=smoothstep(-.9,-.2,d)*(1.-smoothstep(4.4,5.2,d))*smoothstep(-.43,-.04,sin(s*.098)+.28*sin(s*.51)+n*.12);
			c=mix(c,wet_earth.rgb*(.98+.24*grit-.21*rut),mud*wetness);
			rough=mix(.83,.26,mud);
		}
		if(s>359. && s<481.){ c=mix(c,mix(vec3(.28,.29,.30),dry.rgb,1.-smoothstep(5.4,6.1,abs(d))),1.-grass); }
		if(s>495.){c=mix(vec3(.145,.153,.17)*(1.+grit*.17),c,grass);rough=.68;}
		float snow=smoothstep(snowline-4.,snowline+1.,wp.y+n*2.+grass*3.);
		c=mix(c,mix(vec3(.91,.955,1.),shadow_snow.rgb,.28+.29*rut+.2*grit),snow);
		rough=mix(rough,.88-.39*rut,snow);
	}
	ALBEDO=c*surface_color.rgb*(1.+surface_normal*(.048*fleck+.077*grit));
	ROUGHNESS=clamp(rough*gloss,.07,1.);
}
