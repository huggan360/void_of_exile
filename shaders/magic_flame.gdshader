shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The body of a magic shot (MagicOrb), on a sphere stretched along the flight:
// churning noise that wobbles the surface, burns from a deep tertiary colour
// through the spell's colour to near white, brightens at the rim, and is cut
// off at a crisp edge (the stylised look). After Binbun's Elemental Magic FX
// (CC0), with procedural noise.
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 primary_color : source_color = vec3(0.9, 0.97, 1.0);
uniform vec3 secondary_color : source_color = vec3(0.4, 0.75, 1.0);
uniform vec3 tertiary_color : source_color = vec3(0.05, 0.15, 0.5);
uniform float emission = 2.2;
uniform float twist = 1.0;
uniform float edge = 0.35;       // where the crisp edge cuts (0 soft .. 0.6 hard)
uniform float seed = 0.0;
uniform float intensity = 1.0;

vec2 flow_uv(vec2 uv) {
	uv = uv * vec2(2.0, 1.4) + vec2(-0.2, 1.6) * TIME + vec2(seed);
	uv.x += uv.y * twist;
	return uv;
}

void vertex() {
	float n = fx_fbm2(flow_uv(UV) * 2.0);
	VERTEX += NORMAL * n * 0.12 * sin(UV.y * 3.14159);
}

void fragment() {
	vec2 uv = flow_uv(UV);
	float n1 = fx_fbm2(uv * 2.0);
	float n2 = fx_fbm2(uv * 4.0 + 7.3);
	float n = n1 < 0.5 ? 2.0 * n1 * n2 : 1.0 - 2.0 * (1.0 - n1) * (1.0 - n2);
	float value = smoothstep(0.5, 1.0, n) * 0.5 + pow(smoothstep(0.0, 0.5, n), 1.5) * 0.5;
	value *= sin(uv.x * 6.2831853 * 4.0 + TIME * 4.0) * 0.4 + 0.6;
	value += pow(1.0 - clamp(dot(VIEW, NORMAL), 0.0, 1.0), 3.0);
	vec3 col = mix(tertiary_color, secondary_color, smoothstep(0.0, 0.2, value));
	col = mix(col, primary_color, smoothstep(0.0, 1.0, value));
	float cut = smoothstep(edge, edge + 0.08, n + 0.25);
	ALBEDO = col * emission * cut * intensity;
	// Premultiplied with no alpha: adds light exactly like blend_add, but leaves the
	// target's alpha alone, so glows stay see-through in transparent previews
	// (CharacterAvatar) instead of turning into dark squares.
	ALPHA = 0.0;
}
