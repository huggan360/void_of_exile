shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Spirals of healing light winding up round the healed (MagicEffects.heal):
// two ribbons whose bright heads climb and whose tails fade below them.
// COLOR.r = strand (0 or 1); UV.y runs up the ribbon, UV.x across it.
uniform vec3 tint : source_color = vec3(0.35, 1.0, 0.62);
uniform float phase = 0.0;
uniform float radius = 0.9;
uniform float height = 2.6;

void vertex() {
	float v = UV.y;
	float a = v * 6.2831853 * 1.6 + COLOR.r * 3.14159 + phase * 4.0;
	float r = radius * (1.0 - v * 0.35);
	vec3 centre = vec3(cos(a) * r, v * height, sin(a) * r);
	vec3 tangent = normalize(vec3(-sin(a) * r * 10.0, height, cos(a) * r * 10.0));
	vec3 out_dir = vec3(cos(a), 0.0, sin(a));
	vec3 side = normalize(cross(tangent, out_dir));
	VERTEX = centre + side * (UV.x - 0.5) * 0.14;
}

void fragment() {
	float v = UV.y;
	float head = phase * 1.25;
	float trail = smoothstep(head - 0.55, head, v) * (1.0 - smoothstep(head, head + 0.02, v));
	float core = exp(-pow((UV.x - 0.5) * 4.0, 2.0));
	float sparkle = pow(max(0.0, sin(v * 90.0 - TIME * 20.0)), 8.0) * 0.6;
	ALBEDO = (tint * (1.2 + sparkle) + vec3(1.0) * core * trail * 0.8) * trail * core * 2.0;
}
