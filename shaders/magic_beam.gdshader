shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 tint : source_color;
uniform vec3 core_color : source_color;
uniform float intensity = 1.0;
varying flat float strand;
void vertex(){
	strand = round(COLOR.r*3.0);
	float y = UV.y;
	float taper = smoothstep(0.0,0.12,y)*(1.0-smoothstep(0.88,1.0,y));
	float twist = y*13.0 - TIME*4.4 + strand*2.0944 + sin(y*7.0+TIME)*0.45;
	float orbit = (0.32+0.12*sin(y*19.0-TIME*5.0))*taper*step(0.5,strand);
	vec2 path = vec2(cos(twist),sin(twist))*orbit;
	path += vec2(sin(y*11.0-TIME*3.0),cos(y*8.0+TIME*2.6))*taper*0.17;
	vec4 center = MODELVIEW_MATRIX*vec4(path.x,y,path.y,1.0);
	vec3 axis = normalize(MODELVIEW_MATRIX[1].xyz);
	vec3 side = cross(axis,normalize(-center.xyz));
	side /= max(length(side),0.015);
	float width = mix(0.54,0.13,step(0.5,strand))*length(MODEL_MATRIX[0].xyz);
	center.xyz += side*VERTEX.x*width;
	POSITION = PROJECTION_MATRIX*center;
}
void fragment(){
	float x = abs(UV.x*2.0-1.0);
	float packet = pow(max(0.0,cos(UV.y*21.0-TIME*10.0+strand)),6.0);
	float ends = smoothstep(0.0,0.018,UV.y)*(1.0-smoothstep(0.975,1.0,UV.y));
	float core = exp(-x*x*80.0);
	float halo = exp(-x*x*5.2);
	vec3 energy = tint*(halo*(0.62+packet*0.9)) + core_color*core*(1.15+packet*1.6);
	ALBEDO = energy*intensity*ends;
}
