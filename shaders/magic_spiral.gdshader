shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Spiral streaks whirling round a magic shot (MagicOrb): bands winding along
// a sphere stretched over the flight, thinning away from the head.
// After Binbun's Elemental Magic FX (CC0).
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 primary_color : source_color = vec3(0.9, 0.97, 1.0);
uniform float emission = 2.2;
uniform float spiral_scale = 20.0;
uniform float spiral_count = 6.0;
uniform float spiral_speed = 20.0;
uniform float streaks_width = 0.12;
uniform float intensity = 1.0;

void fragment() {
	float n = fx_noise2(UV * vec2(6.0, 3.0));
	float spiral = sin((UV.y + n * 0.05) * spiral_scale + UV.x * 6.2831853 * spiral_count - TIME * spiral_speed) * 0.5 + 0.5;
	float gradient = pow(UV.y / 0.5, streaks_width);
	spiral = max(spiral - gradient, 0.0);
	spiral = smoothstep(0.0, 0.1, spiral);
	ALBEDO = primary_color * emission * spiral * intensity;
	// Premultiplied with no alpha: adds light exactly like blend_add, but leaves the
	// target's alpha alone, so glows stay see-through in transparent previews
	// (CharacterAvatar) instead of turning into dark squares.
	ALPHA = 0.0;
}
