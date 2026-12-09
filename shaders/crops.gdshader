shader_type spatial;
render_mode cull_disabled;
uniform vec3 vehicle_pos = vec3(0.0, -50.0, 0.0);
uniform vec2 heading = vec2(1.0,0.0);
uniform float wind = 0.8;
uniform float deflection = 1.0;
uniform vec3 foliage : source_color = vec3(0.83,0.92,0.65);
void vertex(){
	vec3 base = MODEL_MATRIX[3].xyz;
	vec2 offset = base.xz-vehicle_pos.xz;
	vec2 side = vec2(-heading.y,heading.x);
	float cross_track=dot(offset,side);
	float along=dot(offset,heading);
	float contact=(1.-smoothstep(0.45,2.25,abs(cross_track)))*
		(1.-smoothstep(1.85,3.8,abs(along+0.55)))*
		(1.-smoothstep(1.8,3.0,vehicle_pos.y-base.y));
	float weight=clamp(VERTEX.y*.47,0.,1.);
	vec2 sway=vec2(.077,.11)*sin(TIME*2.25+base.x*.59+base.z*.18)*wind;
	vec2 push=side*sign(cross_track)*1.03-heading*.70;
	vec3 local=vec3(sway+push*contact*deflection,0.0).xzy;
	VERTEX += transpose(mat3(MODEL_MATRIX))*local*weight*weight;
	VERTEX.y*=1.-contact*.54*deflection*weight;
}
void fragment(){
	ALBEDO=COLOR.rgb*foliage;
	ROUGHNESS=.83;
	if(!FRONT_FACING){NORMAL=-NORMAL;}
}
