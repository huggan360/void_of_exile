shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The streaming tail of a magic shot (MagicOrb): a ragged ribbon of energy
// torn by racing noise, white at its root and fading into the shot's colour,
// turned to the camera round the flight direction (`axis`).
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 color_a : source_color = vec3(0.4, 0.7, 1.0);
uniform vec3 color_b : source_color = vec3(0.85, 0.95, 1.0);
uniform vec3 axis = vec3(0.0, 0.0, 1.0);
uniform float intensity = 1.0;
uniform float seed = 0.0;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 to_cam = normalize(INV_VIEW_MATRIX[3].xyz - origin);
	vec3 up = normalize(axis);
	vec3 right = cross(up, to_cam);
	right = length(right) < 0.001 ? INV_VIEW_MATRIX[0].xyz : normalize(right);
	vec3 front = cross(right, up);
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right * sx, 0.0), vec4(up * sy, 0.0), vec4(front, 0.0), vec4(origin, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	float along = 1.0 - UV.y;   // 0 at the shot, 1 at the tail's end
	float x = (UV.x - 0.5) * 2.0;
	vec2 q = vec2(x * 1.5 + seed, along * 3.0 + TIME * 7.0);
	float n = fx_fbm2(q + vec2(fx_fbm2(q * 0.8), 0.0));
	float width = mix(0.9, 0.15, along) * (0.7 + 0.5 * n);
	float body = (1.0 - smoothstep(width * 0.4, width, abs(x))) * (1.0 - smoothstep(0.4, 1.0, along));
	float rag = smoothstep(0.35, 0.65, n + (1.0 - along) * 0.3) * body;
	vec3 col = mix(vec3(1.0), color_b, smoothstep(0.0, 0.2, along));
	col = mix(col, color_a, smoothstep(0.2, 0.7, along));
	ALBEDO = col * rag * 2.4 * intensity;
	// Premultiplied with no alpha: adds light exactly like blend_add, but leaves the
	// target's alpha alone, so glows stay see-through in transparent previews
	// (CharacterAvatar) instead of turning into dark squares.
	ALPHA = 0.0;
}
