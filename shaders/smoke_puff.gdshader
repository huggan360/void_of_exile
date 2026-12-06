shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Soft dark smoke over fires and explosions (FireFX): camera-facing lumpy puffs
// that thin out as the particle colour's alpha fades.
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 smoke_color : source_color = vec3(0.09, 0.08, 0.08);
uniform float density = 0.55;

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
	float n = fx_fbm2(q * 1.8 + vec2(v_seed, TIME * 0.4));
	float puff = 1.0 - smoothstep(0.25 + 0.4 * n, 1.0, length(q));
	ALBEDO = smoke_color * (0.7 + 0.6 * n);
	ALPHA = puff * density * COLOR.a;
}
