shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Glowing coals and warm light on the ground under a fire (FireFX): a soft
// pool with breathing embers in it.
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 fire_color : source_color = vec3(1.0, 0.42, 0.06);
uniform float intensity = 1.0;

void fragment() {
	vec2 q = (UV - vec2(0.5)) * 2.0;
	float r = length(q);
	float pool = 1.0 - smoothstep(0.0, 1.0, r);
	float coals = smoothstep(0.55, 0.85, fx_noise2(q * 6.0 + vec2(0.0, TIME * 0.3))) * (1.0 - smoothstep(0.2, 0.55, r));
	float breathe = 0.75 + 0.25 * sin(TIME * 2.3 + fx_noise2(q * 3.0) * 6.0);
	ALBEDO = fire_color * (pool * pool * 0.35 + coals * 2.2 * breathe) * intensity;
	// Premultiplied with no alpha: adds light exactly like blend_add, but leaves the
	// target's alpha alone, so glows stay see-through in transparent previews
	// (CharacterAvatar) instead of turning into dark squares.
	ALPHA = 0.0;
}
