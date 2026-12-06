shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Where a plasma beam strikes (MagicBeam): a ragged crown of light round a
// white-hot core, flickering and spitting, always facing back down the beam.
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 primary_color : source_color = vec3(0.4, 0.8, 1.0);
uniform float intensity = 1.0;

void fragment() {
	vec2 q = (UV - vec2(0.5)) * 2.0;
	float r = length(q);
	float ang = atan(q.y, q.x);
	float rag = fx_fbm2(vec2(ang * 3.0, TIME * 7.0)) * 0.35;
	float crown = exp(-pow((r - 0.62 - rag) / 0.09, 2.0));
	float spikes = pow(max(0.0, fx_noise2(vec2(ang * 9.0, TIME * 12.0)) - 0.4), 2.0) * (1.0 - smoothstep(0.4, 1.0, r)) * 3.0;
	float core = exp(-r * r * 14.0);
	vec3 col = primary_color * (crown * 2.4 + spikes * 1.6) + vec3(1.0) * core * 3.0;
	ALBEDO = col * intensity * (1.0 - smoothstep(0.9, 1.0, r));
}
