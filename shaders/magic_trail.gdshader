shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The tail streaming behind a magic shot (MagicOrb), on a long sphere laid
// along the flight (its top behind): racing noise eaten away towards the end,
// with a crisp stylised edge. After Binbun's Elemental Magic FX (CC0).
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 primary_color : source_color = vec3(0.9, 0.97, 1.0);
uniform vec3 secondary_color : source_color = vec3(0.4, 0.75, 1.0);
uniform float emission = 2.0;
uniform float tail_length = 0.7;
uniform float seed = 0.0;
uniform float intensity = 1.0;

void fragment() {
	float n = fx_fbm2(UV * vec2(3.0, 2.0) + vec2(0.1, 1.6) * TIME * 2.0 + vec2(seed));
	float value = n - (1.0 - UV.y) * (1.0 + (1.0 - tail_length));
	value = smoothstep(0.0, 0.5, max(value, 0.0));
	float cut = smoothstep(0.05, 0.25, value);
	ALBEDO = mix(secondary_color, primary_color, value) * emission * cut * intensity;
	// Premultiplied with no alpha: adds light exactly like blend_add, but leaves the
	// target's alpha alone, so glows stay see-through in transparent previews
	// (CharacterAvatar) instead of turning into dark squares.
	ALPHA = 0.0;
}
