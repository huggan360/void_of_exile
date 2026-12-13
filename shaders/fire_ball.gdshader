shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// A ball of fire (FireFX): its surface churns with rising 3D noise, hottest
// where you look straight into it and ragged at the rim. `burst` 0..1 eats
// it away from the outside in as an explosion fades.
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 edge_color : source_color = vec3(0.85, 0.1, 0.02);
uniform vec3 fire_color : source_color = vec3(1.0, 0.42, 0.06);
uniform vec3 core_color : source_color = vec3(1.0, 0.85, 0.42);
uniform float intensity = 1.0;
uniform float churn = 2.2;
uniform float burst = 0.0;
uniform float seed = 0.0;

varying vec3 obj;

void vertex() {
	obj = VERTEX / max(length(VERTEX), 0.0001);
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float t = TIME;
	vec3 p = obj * 2.2 + vec3(seed);
	vec3 warp = vec3(fx_fbm3(p + vec3(0.0, -t * churn * 0.6, 0.0)), fx_fbm3(p + vec3(5.2, 1.3, -t * churn * 0.5)), 0.0) - 0.5;
	float n = fx_fbm3(p * 1.6 + warp * 2.0 + vec3(0.0, -t * churn, 0.0));
	float heat = pow(facing, 0.7) * 1.05 + (n - 0.5) * 1.1 - burst * 1.2;
	heat = clamp(heat, 0.0, 1.0);
	float alpha = smoothstep(0.05, 0.3, heat) * smoothstep(0.0, 0.25, facing + n * 0.3);
	ALBEDO = fx_fire_ramp(heat, edge_color, fire_color, core_color) * alpha * intensity;
	// Premultiplied with no alpha: adds light exactly like blend_add, but leaves the
	// target's alpha alone, so glows stay see-through in transparent previews
	// (CharacterAvatar) instead of turning into dark squares.
	ALPHA = 0.0;
}
