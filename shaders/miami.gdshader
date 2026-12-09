shader_type spatial;
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 surface_color : source_color = vec3(1.0);
uniform vec3 lawn : source_color = vec3(0.69,0.88,0.57);
uniform vec3 tarmac : source_color = vec3(0.61,0.65,0.70);
uniform float surface_normal = 1.0;
uniform float gloss = 1.0;
uniform float uv_scale = 1.0;
uniform float road_paint = 1.0;
varying vec3 w;

void vertex(){
	w = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	TANGENT = normalize(cross(NORMAL,vec3(0.,0.,1.)));
	BINORMAL = normalize(cross(TANGENT,NORMAL));
}

float line(float distance_to, float width) {
	float aa = clamp(fwidth(distance_to),0.012,0.27);
	return 1.-smoothstep(width-aa,width+aa,distance_to);
}
void fragment(){
	vec2 p=w.xz;
	vec2 uv=p*uv_scale;
	float d = p.y+67.-5.2*sin(p.x*.045)-2.4*cos(p.x*.092);
	float damp=1.-smoothstep(0.3,5.6,d);
	float block=abs(mod(p.x+40.,80.)-40.);
	float street=abs(mod(p.y+48.,64.)-32.);
	float h=p.y<140.?max(street,abs(p.x)-202.):999.;
	float v=max(block,max(-16.-p.y,p.y-112.));
	float city=min(v,h);
	float lane=min(max(abs(p.x)-176.,min(abs(p.y-176.),abs(p.y-240.))),max(min(abs(p.x),abs(abs(p.x)-160.)),max(112.-p.y,p.y-249.)));
	float forest=max(abs(p.x+80.-18.*sin((p.y-112.)*.076)),max(112.-p.y,p.y-240.));
	lane=min(lane,forest*1.54);
	float m=sin(p.x*.165+p.y*.089)*cos(p.y*.24-p.x*.033);
	vec3 grass_tex=texture(grass,uv*.215).rgb;
	float edge=texture(gravel,uv*.16).r-.23;
	vec3 base=grass_tex*lawn*1.78*(.91+.14*sin(p.x*.19)*cos(p.y*.29));
	float corn=step(13.,p.x)*step(p.x,147.)*step(127.,p.y)*step(p.y,229.)*step(8.,abs(p.y-176.));
	base=mix(base,texture(mud,uv*.18).rgb*vec3(1.16,1.,.71),corn*.78);
	float bog=smoothstep(.17,.56,m+edge*.6);
	vec3 path=mix(texture(gravel,uv*.17).rgb*vec3(.95,.77,.55),texture(mud,uv*.22).rgb*.66,bog);
	path*=1.-.39*(1.-smoothstep(.07,.54,abs(lane-.94)));
	float rural=1.-smoothstep(3.6,4.9,lane+edge*1.7);
	base=mix(base,path,rural);
	float coast=1.-smoothstep(-32.,-28.,p.y+edge*2.9);
	vec3 beach=mix(texture(sand,uv*.14).rgb,vec3(.61,.47,.33),.49)*surface_color;
	base=mix(base,beach*(1.-damp*.54),coast);
	float road=line(city,5.62);
	vec3 pavement=texture(asphalt,uv*.18).rgb*tarmac*1.3;
	float center=line(abs(city-.128),.055);
	float side=line(abs(city-5.04),.073);
	float stop=1.-smoothstep(5.62,6.1,max(v,h));
	float paint=(1.-stop)*road_paint;
	pavement=mix(pavement,vec3(.95,.56,.098),clamp(paint*center,0.,1.));
	pavement=mix(pavement,vec3(.81,.8,.71),clamp(paint*side,0.,1.));
	float zebra=step(6.15,max(v,h))*step(max(v,h),8.15)*step(city,4.8)*step(.42,fract(city*1.23));
	pavement=mix(pavement,vec3(.72,.73,.69),zebra*road_paint*.86);
	ALBEDO=mix(base,pavement,road);
	NORMAL_MAP=texture(normal_map,uv*.18).rgb;
	NORMAL_MAP_DEPTH=surface_normal*mix(.31,.19,road);
	ROUGHNESS=clamp((.88-.5*rural*bog-.25*road-.58*damp)*gloss,.06,1.);
}
