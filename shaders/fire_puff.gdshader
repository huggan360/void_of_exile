shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A billowing puff of fire for particles (FireFX): camera-facing, a soft lumpy
// ball whose heat comes from the particle colour's alpha (young puffs burn
// white-hot, old ones cool to red and vanish).
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 edge_color : source_color = vec3(0.85, 0.1, 0.02);
uniform vec3 fire_color : source_color = vec3(1.0, 0.42, 0.06);
uniform vec3 core_color : source_color = vec3(1.0, 0.85, 0.42);
uniform float intensity = 1.0;

varying float v_seed;

void vertex() {
	mat4 face = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * face;
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	v_seed = dot(MODEL_MATRIX[3].xyz, vec3(1.31, 2.17, 0.73));
}

void fragment() {
	vec2 q = (UV - vec2(0.5)) * 2.0;
	float r = length(q);
	float n = fx_fbm2(q * 2.2 + vec2(v_seed, TIME * 1.5 + v_seed));
	float puff = 1.0 - smoothstep(0.35 + 0.35 * n, 1.0, r);
	float heat = clamp(puff * (COLOR.a * 1.15 + n * 0.35 - 0.1), 0.0, 1.0);
	ALBEDO = fx_fire_ramp(heat, edge_color, fire_color, core_color) * smoothstep(0.03, 0.25, heat) * intensity;
	// Premultiplied with no alpha: adds light exactly like blend_add, but leaves the
	// target's alpha alone, so glows stay see-through in transparent previews
	// (CharacterAvatar) instead of turning into dark squares.
	ALPHA = 0.0;
}
