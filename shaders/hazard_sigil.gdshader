shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A standing magic circle a boss laser fires from (HazardLook): runes and a
// hexagram turning in light. UV-based, on a quad facing along the beam.
#include "res://shaders/hazard_runes.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0, 0.3, 0.2, 1.0);
uniform float intensity = 1.0;

void fragment() {
	vec2 q = (UV - vec2(0.5)) * 2.0;
	float r = length(q);
	if (r > 1.0) discard;
	float ang = atan(q.y, q.x);
	float lines = hz_sigil(r, ang, TIME * 1.4, 0.012);
	float rim = hz_band(r, 0.95, 1.0, 0.03);
	float core = exp(-r * r * 9.0);
	ALBEDO = (tint.rgb * (lines * 2.2 + rim * 2.0 + core * 1.5) + vec3(1.0) * (core * 1.4 + lines * 0.3)) * intensity;
}
