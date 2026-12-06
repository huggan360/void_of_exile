shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;
uniform sampler2D plates : filter_linear, repeat_enable;
uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
uniform vec3 cell_color : source_color;
uniform vec3 edge_color : source_color;
uniform float reveal = 1.0;
uniform float pulse = 0.0;
uniform vec4 hits[8];
#include "res://shaders/ward_contact.gdshaderinc"
varying vec3 direction;
void vertex(){ direction = VERTEX; VERTEX += ward_displacement(normalize(VERTEX)); }
void fragment(){
	vec3 n = normalize(direction);
	vec2 uv = vec2(fract(atan(n.z,n.x)/TAU+1.0),acos(clamp(n.y,-1.0,1.0))/PI);
	vec3 plate = texture(plates,uv).rgb;
	float bevel = 1.0-smoothstep(0.018,0.12,plate.r);
	float rim = pow(1.0-abs(dot(NORMAL,VIEW)),2.2);
	float contact = 0.0;
	for(int i=0;i<8;i++){
		if(hits[i].w <= 0.0 || hits[i].w >= 1.0) continue;
		float age = hits[i].w;
		float d = length(n-normalize(hits[i].xyz));
		float front = abs(d-age*1.9);
		contact += (exp(-front*16.0)+exp(-d*d*16.0-age*5.0))*(1.0-age);
	}
	float lift = smoothstep(plate.g*0.65,plate.g*0.65+0.32,reveal);
	float shimmer = pow(0.5+0.5*cos(plate.b*8.0+plate.g*5.0-TIME*1.3),6.0);
	vec2 facet = vec2(plate.b,plate.g)-0.5;
	vec2 bend = (NORMAL.xy*rim + facet*0.42)*(0.006 + min(contact,1.0)*0.012);
	vec3 behind = texture(scene,clamp(SCREEN_UV+bend,vec2(0.001),vec2(0.999))).rgb;
	vec3 glass = behind*mix(vec3(0.94),vec3(0.65,0.85,0.98),rim) + cell_color*(0.035+shimmer*0.12);
	vec3 metal = mix(vec3(0.06,0.36,0.52),edge_color,shimmer*0.6+0.2);
	ALBEDO = glass + metal*(bevel*(0.24+rim+contact*3.4)+rim*0.75) + vec3(0.64,0.93,1.0)*contact*(0.22+shimmer*0.5);
	ALPHA = lift;
}
