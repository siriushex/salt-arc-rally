shader_type spatial;
// Mestia water for the long road (offroad plan step 4). The lake part is
// lake.gdshader unchanged; the river band (UV = locate frame: x lateral,
// y station) gets the current: painted white flow dashes drifting +x,
// riffles and broken foam on the shallow ford, a cool darker channel on the
// deep old ford, and crisp white rings the car pushes out (MestiaWild.ring).
render_mode cull_disabled;
uniform vec4 shallow:source_color=vec4(.33,.74,.71,1.);
uniform vec4 deep:source_color=vec4(.137,.404,.537,1.);
uniform float wave_speed=1.;
uniform float wave_scale=1.;
uniform float foam_amount=1.;
uniform float current=0.;
uniform float river_s=386.;
uniform float flow=1.4;          // m/s along +x
uniform float deep_ford=-27.;
uniform float river_w=12.;
uniform vec4 stones[40];         // x, z, radius (0 = unused)
uniform vec4 rings[16];          // x, strength, z, birth (clock)
uniform float clock=0.;
uniform vec4 car_at=vec4(0.,0.,0.,-1.);   // x, z, forward x, forward z
uniform vec4 car_k=vec4(2.2,.95,0.,0.);   // half length, half width, wading 0..1, speed m/s
uniform int dbg=0;            // QA: 1 dash, 2 riffle, 4 boil, 8 halo, 16 light/spec off
varying vec2 p;
varying vec2 q;
float h2(vec2 a){vec3 v=fract(a.xyx*.1031);v+=dot(v,v.yzx+33.33);return fract((v.x+v.y)*v.z);}
float n2(vec2 a){vec2 i=floor(a),f=fract(a);f=f*f*(3.-2.*f);
	return mix(mix(h2(i),h2(i+vec2(1.,0.)),f.x),mix(h2(i+vec2(0.,1.)),h2(i+1.),f.x),f.y);}
float river_mask(vec2 uv){
	float rb=abs(uv.y-river_s+5.*sin(uv.x*.045)+2.*sin(uv.x*.13))-river_w;
	return 1.-smoothstep(-.5,1.2,rb);
}
void vertex(){
	p=VERTEX.xz;
	q=UV;
	VERTEX.y+=.017*wave_scale*(sin(p.x*1.7+TIME*wave_speed)+sin(p.y*2.4-TIME*wave_speed))*smoothstep(.0,.22,UV2.y);
}
void fragment(){
	float depth=UV2.y;
	if(UV2.x>.02){discard;}
	float t=TIME*wave_speed;
	float riv=river_mask(q);
	// Lake (as lake.gdshader); in the river the ripples travel with the current.
	vec2 v=p-vec2(t*(current+riv*flow*.6)*.72,t*.04*(1.-riv));
	float ripple=sin(v.x*4.4+v.y*2.8+t*.66+sin(v.y*1.7-t*.51))*.6+cos(v.y*8.1-v.x*3.2+t)*.4;
	float light=pow(max(.0,ripple),7.);
	float fresnel=pow(1.-max(0.,dot(NORMAL,VIEW)),3.);
	float foam=(1.-smoothstep(.0,.105,depth))*(.62+.37*ripple)*foam_amount;
	vec3 c=mix(shallow.rgb,deep.rgb,smoothstep(.05,1.60,depth));
	vec3 pebbles=mix(vec3(.48,.36,.22),vec3(.28,.29,.24),smoothstep(.07,.22,depth));
	c=mix(pebbles,c,.55+.45*smoothstep(.0,.38,depth));
	if(riv>.01){
		float px=length(fwidth(p));
		float near=1.-smoothstep(.08,.3,px);
		// Flow dashes: noise stretched along the current, scrolled downstream.
		vec2 f=vec2((p.x-TIME*flow)*1.1,p.y*5.2);
		float dash=smoothstep(.74,.8,n2(f)+.25*n2(f*2.3+4.1)-.12)*near;
		// Riffles over the shallow bed: broken white in short chevrons.
		float shallow_k=1.-smoothstep(.18,.5,depth);
		vec2 r=vec2((p.x-TIME*flow*1.3)*1.4+abs(fract(p.y*.9)-.5)*1.2,p.y*2.2);
		float riffle=smoothstep(.55,.68,n2(r))*shallow_k*near;
		// The deep old ford: a darker cool channel with slow boils.
		float old=1.-smoothstep(7.,11.,abs(q.x-deep_ford));
		float boil=smoothstep(.62,.7,n2(vec2(p.x-TIME*flow*.5,p.y)*.7))*old;
		// Foam round the stones: a white collar and a broken tail downstream (+x).
		float halo=0.;
		for(int i=0;i<40;i++){
			vec4 st=stones[i];
			if(st.z<=0.) continue;
			vec2 d=p-st.xy;
			if(abs(d.x)>6. || abs(d.y)>3.) continue;
			float rr=length(d);
			float collar=1.-smoothstep(st.z+.04,st.z+.26,rr);
			// Tail: two thin broken streaks peeling off the stone's flanks, fading in ~3 m.
			float tail=clamp(d.x/3.2,0.,1.);
			float lane=abs(abs(d.y)-st.z*(.7+.5*tail));
			float wake=step(0.,d.x)*(1.-smoothstep(.05,.16+.1*tail,lane))*(1.-tail);
			wake*=smoothstep(.35,.55,n2(vec2((p.x-TIME*flow)*2.2,p.y*6.)));
			halo=max(halo,max(collar,wake*.8));
		}
		// The road ford's edge stones (MestiaLook): a foam line along both sides.
		float edge=(1.-smoothstep(.0,.9,abs(abs(q.x)-6.)))*(1.-step(river_w+4.,abs(q.y-river_s)));
		halo=max(halo,edge*smoothstep(.5,.66,n2(vec2((p.x-TIME*flow)*1.2,p.y*2.6)+7.)));
		c=mix(c,deep.rgb*.82,old*.35*smoothstep(.3,.7,depth));
		if((dbg&4)!=0) boil=0.;
		if((dbg&8)!=0) halo=0.;
		if((dbg&1)!=0) dash=0.;
		if((dbg&2)!=0) riffle=0.;
		c=mix(c,vec3(.94,.98,1.),halo*.85*riv);
		c=mix(c,vec3(.80,.90,.96),(dash*.4+riffle*.7)*riv);
		c=mix(c,c*1.18+vec3(.04,.06,.07),boil*.5*riv);
	}
	// The car in the water: a foam collar hugging the body, a bow wave that
	// grows with speed and two wake arms spreading behind.
	float hull=0.;
	if(car_k.z>.01){
		vec2 d=p-car_at.xy;
		vec2 fw=car_at.zw;
		vec2 l=vec2(dot(d,fw),dot(d,vec2(-fw.y,fw.x)));  // x forward, y side
		float sp=clamp(car_k.w/7.,0.,1.);
		vec2 o=abs(l)-(car_k.xy-.45);
		float box=length(max(o,0.))+min(max(o.x,o.y),0.)-.45;   // rounded hull outline
		vec2 fp=vec2(p.x-TIME*flow,p.y);
		float jag=n2(fp*2.4+TIME*2.1);
		float bow=smoothstep(.2,1.,l.x/car_k.x);
		float reach=(.12+.22*sp+(.25+.9*sp)*bow)*(.55+.9*jag);
		float collar=(1.-smoothstep(reach-.05,reach,box))*step(-.2,box);
		// Holes in the foam sheet, more of them away from the hull.
		float holes=smoothstep(.5,.56,n2(fp*4.3-TIME*1.3)+.45-box/max(reach,.05)*.5);
		hull=collar*holes;
		float back=-l.x-car_k.x;
		if(back>-.3 && sp>.05){
			// Stern wash: churned white right behind, two thin arms spreading ~20 deg.
			float wash=(1.-smoothstep(.0,.6+1.6*sp,back))*(1.-smoothstep(car_k.y*.6,car_k.y*1.,abs(l.y)));
			wash*=smoothstep(.42,.5,n2(fp*3.3+TIME*1.5));
			float arm=abs(abs(l.y)-car_k.y*.85-max(back,0.)*.36);
			float fade=1.-smoothstep(0.,2.5+8.*sp,back);
			float arms=(1.-smoothstep(.05,.1+back*.025,arm))*fade*smoothstep(.36,.46,n2(fp*5.+3.));
			hull=max(hull,max(wash*sp*1.4,arms*min(sp*2.,1.)));
		}
		hull*=car_k.z;
	}
	// Rings: crisp white crest lines on a slightly lit band.
	float ring=0.;
	for(int i=0;i<16;i++){
		vec4 rr=rings[i];
		float age=clock-rr.w;
		if(rr.y<=0. || age<0. || age>2.1) continue;
		float d=length(p-rr.xz);
		float front=age*1.9+.25*rr.y;
		float x=abs(d-front);
		float w=.07+.05*age;
		ring=max(ring,(1.-smoothstep(w*.5,w,x))*exp(-age*1.5)*min(rr.y,1.2));
	}
	if((dbg&16)!=0){light=0.;fresnel=0.;}
	c+=ripple*.023+light*.095*wave_scale+vec3(.085,.13,.17)*fresnel;
	c=mix(c,vec3(.93,.98,1.),clamp(ring,0.,1.)*.62);
	c=mix(c,vec3(.95,.99,1.),clamp(hull,0.,1.)*.9);
	ALBEDO=mix(c,vec3(.88,.98,1.),foam);
	ROUGHNESS=.31+light*.13;
	SPECULAR=.14;  // was .19: the sun path blew out on the wide river
}
