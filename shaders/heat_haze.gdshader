shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Shimmering hot air above a fire (FireFX): bends what is behind it with
// rising noise, strongest in the middle, nothing at the edges.
#include "res://shaders/fire_common.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength = 0.012;

void vertex() {
	mat4 face = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * face;
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	float y = 1.0 - UV.y;
	float mask = sin(UV.x * 3.14159) * smoothstep(0.0, 0.25, y) * (1.0 - smoothstep(0.6, 1.0, y));
	vec2 n = vec2(fx_noise2(vec2(UV.x * 5.0, y * 3.0 - TIME * 2.5)), fx_noise2(vec2(UV.x * 5.0 + 9.0, y * 3.0 - TIME * 2.2))) - 0.5;
	ALBEDO = texture(screen_tex, SCREEN_UV + n * strength * mask).rgb;
	ALPHA = mask;
}
