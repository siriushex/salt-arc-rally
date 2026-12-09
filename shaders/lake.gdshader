shader_type spatial;
render_mode cull_disabled;
uniform vec4 shallow:source_color=vec4(.33,.74,.71,1.);
uniform vec4 deep:source_color=vec4(.137,.404,.537,1.);
uniform float wave_speed=1.;
uniform float wave_scale=1.;
uniform float foam_amount=1.;
uniform float current=0.;
varying vec2 p;
void vertex(){
	p=VERTEX.xz;
	VERTEX.y+=.017*wave_scale*(sin(p.x*1.7+TIME*wave_speed)+sin(p.y*2.4-TIME*wave_speed))*smoothstep(.0,.22,UV2.y);
}
void fragment(){
	float depth=UV2.y;
	if(UV2.x>.02){discard;}
	float t=TIME*wave_speed;
	vec2 v=p-vec2(t*current*.72,t*.04);
	float ripple=sin(v.x*4.4+v.y*2.8+t*.66+sin(v.y*1.7-t*.51))*.6+cos(v.y*8.1-v.x*3.2+t)*.4;
	float light=pow(max(.0,ripple),7.);
	float fresnel=pow(1.-max(0.,dot(NORMAL,VIEW)),3.);
	float foam=(1.-smoothstep(.0,.105,depth))*(.62+.37*ripple)*foam_amount;
	vec3 c=mix(shallow.rgb,deep.rgb,smoothstep(.05,1.60,depth));
	vec3 pebbles=mix(vec3(.48,.36,.22),vec3(.28,.29,.24),smoothstep(.07,.22,depth));
	c=mix(pebbles,c,.55+.45*smoothstep(.0,.38,depth));
	c+=ripple*.023+light*.095*wave_scale+vec3(.085,.13,.17)*fresnel;
	ALBEDO=mix(c,vec3(.88,.98,1.),foam);
	ROUGHNESS=.31+light*.13;
	SPECULAR=.19;
}
