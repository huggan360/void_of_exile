shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float phase;
uniform vec3 tint : source_color;
varying flat float seed;
void vertex(){
	seed = COLOR.r;
	float age = clamp((phase-seed*0.22)*1.3,0.0,1.0);
	float angle = seed*TAU*1.618 + age*(1.3+seed);
	float radius = (0.65+0.4*seed)*(1.0-0.58*age);
	vec3 origin = vec3(cos(angle)*radius,age*(1.8+seed*0.6),sin(angle)*radius);
	vec3 tangent = vec3(-sin(angle),0.0,cos(angle));
	float sail = sin(PI*UV.y);
	VERTEX = origin + tangent*(UV.x-0.5)*0.25 + vec3(0,UV.y*0.41,0) + vec3(cos(angle),0,sin(angle))*sail*0.09;
}
void fragment(){
	float age = clamp((phase-seed*0.22)*1.3,0.0,1.0);
	float x = abs(UV.x*2.0-1.0);
	float edge = pow(max(0.0,sin(PI*UV.y)),0.85);
	float mask = 1.0-smoothstep(edge-0.1,edge+0.02,x);
	float vein = exp(-x*16.0);
	float fade = smoothstep(0.0,0.16,age)*(1.0-smoothstep(0.62,1.0,age));
	ALBEDO = tint*(0.6+0.7*UV.y) + vec3(0.96,0.81,0.49)*vein;
	ALPHA = mask*fade;
}
