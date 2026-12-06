shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/fire_common.gdshaderinc"
void fragment() {
	float edge = max(sin(UV.y * PI), 0.0);
	float flow = fx_noise2(vec2(UV.x * 7.0 - TIME * 3.0, UV.y * 5.0));
	float alpha = pow(edge, 1.8) * pow(1.0 - UV.x, 2.0) * smoothstep(0.15, 0.65, flow);
	ALBEDO = mix(vec3(0.02, 0.18, 0.65), vec3(0.35, 0.85, 1.0), flow) * 1.5;
	ALPHA = alpha * 0.65;
}
