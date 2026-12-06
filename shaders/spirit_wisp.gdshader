shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color = vec3(0.35,0.65,1.0);
varying vec3 p;
void vertex(){
	p = NORMAL;
	float twist = sin(VERTEX.y * 8.0 - TIME * 3.0);
	VERTEX.x += twist * smoothstep(0.0,0.45,VERTEX.y) * 0.18;
}
void fragment(){
	float rim = pow(1.0 - abs(dot(VIEW,NORMAL)),2.0);
	float veil = sin(p.y*13.0 + p.x*5.0 - TIME*3.0);
	ALBEDO = tint * (0.25 + rim*2.0 + pow(abs(veil),10.0)) + vec3(1.0)*pow(abs(dot(VIEW,NORMAL)),12.0);
}
