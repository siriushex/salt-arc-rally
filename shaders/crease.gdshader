shader_type spatial;
render_mode cull_disabled;
uniform mat4 to_body;
uniform vec4 sites[13];
uniform vec4 response[13];
uniform vec4 paint : source_color;
uniform vec4 light_color : source_color;
uniform float light_energy;
uniform float gloss;
uniform float metal;
uniform bool glazing;
uniform bool lamp;
uniform bool pickup;
uniform float depth_scale = 1.0;
uniform float door_angle;
varying vec3 original;
varying float buckled;

void vertex() {
	vec3 p = (to_body*vec4(VERTEX,1.)).xyz;
	original = p;
	vec3 offset = vec3(0.);
	float peak = 0.;
	for(int i=0;i<13;i++) {
		float value = response[i].w;
		if(value<24.9) {continue;}
		vec3 q = p - sites[i].xyz;
		float d = length(q)/max(.01,sites[i].w);
		if (d>=1.) {continue;}
		float depth = value>=79.9 ? .25 : (value>=49.9 ? .12 : .04);
		if(i==8) {depth *= .41;}
		else if(i==3 || i==4 || i>=9) {depth *= .5;}
		float f = 1.-smoothstep(.05,1.,d);
		float seam = abs(sin(dot(q,vec3(19.,12.,16.))));
		float shift = depth*f*(1.15-.35*seam);
		offset += response[i].xyz*shift;
		if(i<3) {offset.y += depth*f*clamp(q.y*7.+.7,0.,1.)*(.5+seam*.29);}
		peak = max(peak, f);
	}
	p += offset*depth_scale;
	if(pickup && door_angle>0. && original.z>2.79 && abs(original.x)<.91 && original.y>-.09) {
		vec2 t=p.yz-vec2(-.09,2.79);
		p.yz=vec2(-.09,2.79)+mat2(vec2(cos(door_angle),sin(door_angle)),vec2(-sin(door_angle),cos(door_angle)))*t;
	}
	buckled=peak;
	VERTEX = (inverse(to_body)*vec4(p,1.)).xyz;
}

void fragment() {
	float scar=0.;
	float broken=0.;
	float scratch=0.;
	for(int i=0;i<13;i++) {
		float value=response[i].w;
		if(value<7.9) {continue;}
		vec3 q=original-sites[i].xyz;
		float r=sites[i].w;
		float d=length(q)/max(r,.01);
		if(d>1.15) {continue;}
		float f=1.-smoothstep(.35,1.11,d);
		float along = abs(response[i].x)>.6 ? q.z : q.x;
		float across = i==8 ? q.z : q.y;
		float grain = sin(along*43.+q.y*28.)*.005+sin(along*16.)*.008;
		float line = abs(across+grain+along*.085);
		float silver=(1.-smoothstep(.008,.016,line))*f;
		silver+=.85*(1.-smoothstep(.002,.005,abs(line-.032)))*f;
		scratch=max(scratch,silver);
		if(value>=25.) {
			float cut=abs(sin(atan(across+.0001,along+.0001)*5.+d*3.+grain*39.));
			scar=max(scar,f*(.34+.45*(1.-smoothstep(.02,.095,cut))));
			if (value>=50.) {broken=max(broken,1.-smoothstep(.67,1.1,d));}
		}
	}
	vec3 c = paint.rgb;
	c=mix(c,glazing ? vec3(.78,.88,.95) : vec3(.045,.052,.058),scar);
	c=mix(c,vec3(.84,.85,.82),clamp(scratch,0.,1.));
	if (lamp) {c=mix(c,vec3(.012,.017,.02),broken);}
	ALBEDO=c;
	METALLIC=metal*(1.-scar*.6);
	ROUGHNESS=clamp(gloss+scar*.51+scratch*.3,.04,1.);
	EMISSION=light_color.rgb*light_energy*(1.-broken);
	if (buckled>.001 || door_angle>.0) {
		vec3 face=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
		if(dot(face,NORMAL)<0.) {face=-face;}
		NORMAL=normalize(mix(NORMAL,face,clamp(buckled*5.+door_angle,0.,1.)));
	}
}
