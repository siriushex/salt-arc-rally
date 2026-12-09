// Painterly look for textured models (Tripo characters, props, houses):
// albedo texture + the shared warm-sun / cool-fill light, matte, faint
// object-space brush strokes so flat colours do not read as plastic.
shader_type spatial;
render_mode diffuse_lambert,specular_disabled;
#include "res://shaders/painterly.gdshaderinc"

uniform sampler2D albedo_tex:source_color,hint_default_white,filter_linear_mipmap,repeat_disable;
uniform vec3 tint:source_color=vec3(1.);
uniform float stroke_amt=.07;
uniform float stroke_scale=7.;
uniform float saturation=.94;
uniform float rim=.10;

varying vec3 lp;
varying vec3 ln;

void vertex(){ lp=VERTEX; ln=NORMAL; }

void fragment(){
	vec3 c=texture(albedo_tex,UV).rgb*tint*COLOR.rgb;
	float g=dot(c,vec3(.299,.587,.114));
	c=mix(vec3(g),c,saturation);
	// Strokes on the dominant local axis plane.
	vec3 an=abs(ln);
	vec2 p=an.y>an.x&&an.y>an.z?lp.xz:(an.x>an.z?lp.zy:lp.xy);
	c*=1.+(strokes(p*10.,stroke_scale)-.5)*stroke_amt*2.;
	ALBEDO=c;
	ROUGHNESS=1.;
	SPECULAR=0.;
	// Soft warm rim separates the figure from the ground, as in the sketches.
	float f=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	EMISSION=vec3(1.,.86,.7)*f*rim*g;
}
