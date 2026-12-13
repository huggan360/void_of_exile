shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Glowing sparks and embers for boss blasts (HazardLook): camera-facing soft
// dots, faded by the particle colour's alpha over their life.

uniform vec4 tint : source_color = vec4(1.0, 0.3, 0.2, 1.0);
uniform float hot = 2.5;

void vertex() {
	mat4 face = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * face;
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 q = (UV - vec2(0.5)) * 2.0;
	float d = length(q);
	float dot_ = 1.0 - smoothstep(0.15, 1.0, d);
	float core = 1.0 - smoothstep(0.0, 0.35, d);
	ALBEDO = (tint.rgb * hot * dot_ + vec3(1.0) * core * 1.5) * COLOR.a;
	// Premultiplied with no alpha: adds light exactly like blend_add, but leaves the
	// target's alpha alone, so glows stay see-through in transparent previews
	// (CharacterAvatar) instead of turning into dark squares.
	ALPHA = 0.0;
}
