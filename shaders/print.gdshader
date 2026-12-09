shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float amount = 1.0;
uniform float bands = 6.0;
uniform float feather = .13;
uniform float contour = .65;
uniform float thickness = 1.3;
uniform float threshold = .16;
uniform float chroma = 1.13;
uniform float contrast = 1.08;
uniform float lift = .0;
uniform float wash = .0;
uniform float bloom = .0;
uniform float halftone = 0.;
uniform float pitch = 5.;
uniform float noise = .0;
uniform float shade = .0;
uniform float vignette = .15;
uniform float edge_glow = .0;
uniform float offset_rgb = .0;
uniform vec4 ink : source_color;
uniform vec4 low : source_color;
uniform vec4 high : source_color;
uniform bool compare = false;
uniform float temperature = 0.;
uniform float tint = 0.;
uniform float gamma = 1.;
uniform float exposure = 0.;

float luma(vec3 c) {return dot(c,vec3(.245,.665,.09));}
vec3 tap(vec2 p,float mip) {return textureLod(scene,p,mip).rgb;}
float paper(vec2 p) {
	vec3 n=fract(vec3(p.xyx)*.1031);
	n+=dot(n,n.yzx+33.33);
	return fract((n.x+n.y)*n.z);
}
void fragment() {
	vec2 uv=SCREEN_UV, pix=SCREEN_PIXEL_SIZE;
	vec3 src=tap(uv,0.);
	vec2 k=thickness*pix;
	vec3 x0=tap(uv-vec2(k.x,0.),wash), x1=tap(uv+vec2(k.x,0.),wash);
	vec3 y0=tap(uv-vec2(0.,k.y),wash), y1=tap(uv+vec2(0.,k.y),wash);
	vec3 base=tap(uv,wash);
	float delta=length(vec2(luma(x1-x0),luma(y1-y0)))+.42*length(base*4.-x0-x1-y0-y1);
	float edge=smoothstep(threshold,threshold+.19,delta);
	vec3 c=mix(base,(x0+x1+y0+y1)*.25,min(wash*.38,.7));
	if(offset_rgb>.01) {
		vec2 split=(uv-.5)*pix*offset_rgb;
		c.r=tap(uv+split,wash).r;
		c.b=tap(uv-split,wash).b;
	}
	float y=luma(c);
	c=mix(vec3(y),c,chroma);
	if(bands>=2.) {
		float b=y*bands+.5;
		float q=(floor(b)+smoothstep(.5-feather,.5+feather,fract(b))-.5)/bands;
		c *= (max(q,.0)+.05)/(y+.05);
	}
	c*=exp2(exposure);
	c*=vec3(1.+.12*temperature,1.-.06*tint,1.-.12*temperature)*vec3(1.+.04*tint,1.,1.+.04*tint);
	c=pow(max(c,vec3(0.)),vec3(1./gamma));
	c=(c-.45)*contrast+.45+lift;
	c=mix(c,c*mix(low.rgb,high.rgb,smoothstep(.1,.9,y))*1.24+low.rgb*.085,shade);
	if(halftone>.001) {
		vec2 grid=mat2(vec2(.866,.5),vec2(-.5,.866))*FRAGCOORD.xy/pitch;
		float dist=length(fract(grid)-.5);
		float mask=1.-smoothstep(.46*(1.-y),.46*(1.-y)+.09,dist);
		c=mix(c,ink.rgb,halftone*mask*(1.-smoothstep(.68,.95,y)));
	}
	c=mix(c,ink.rgb,contour*edge);
	c+=edge*edge_glow*mix(low.rgb,high.rgb,y);
	if(bloom>.01) {
		vec3 blur=tap(uv,3.5);
		c+=bloom*blur*smoothstep(.44,.94,luma(blur));
	}
	c+=noise*(paper(floor(FRAGCOORD.xy))-.5);
	c*=1.-vignette*smoothstep(.16,.725,length(uv-.5));
	vec3 result=mix(src,clamp(c,vec3(0.),vec3(1.)),amount);
	if(compare) {result = uv.x<.5 ? src : result;
		if(abs(uv.x-.5)<pix.x) {result=vec3(.9,1.,.92);}}
	COLOR=vec4(result,1.);
}
