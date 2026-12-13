shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// One sheet of flame (FireFX): a teardrop body licking upwards in tongues,
// driven by domain-warped rising noise, swaying as it climbs. The sheet turns
// to the camera around `axis` (straight up for a fire, backwards along the
// flight for a fireball's tail) and leans part of the way towards a camera
// that looks down, so flames stay full from the game's high view. It fades
// softly where it meets the ground (no hard line at the floor).
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 edge_color : source_color = vec3(0.85, 0.1, 0.02);
uniform vec3 fire_color : source_color = vec3(1.0, 0.42, 0.06);
uniform vec3 core_color : source_color = vec3(1.0, 0.85, 0.42);
uniform float intensity = 1.0;
uniform float speed = 1.0;
uniform float width = 0.62;        // how wide the base is (share of the sheet)
uniform float turbulence = 1.0;
uniform float seed = 0.0;
uniform vec3 axis = vec3(0.0, 1.0, 0.0);  // the flame's up, world space
uniform float lean = 0.45;          // how much an upright flame leans to a high camera
uniform float soft_depth = 0.4;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;

varying float v_seed;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 to_cam = normalize(INV_VIEW_MATRIX[3].xyz - origin);
	vec3 up = normalize(axis);
	// Upright flames lean a little to a high camera; ones blown sideways (GearMotion) ease out of it.
	up = normalize(mix(up, INV_VIEW_MATRIX[1].xyz, lean * smoothstep(0.85, 0.98, up.y)));
	vec3 right = cross(up, to_cam);
	right = length(right) < 0.001 ? INV_VIEW_MATRIX[0].xyz : normalize(right);
	vec3 front = cross(right, up);
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right * sx, 0.0), vec4(up * sy, 0.0), vec4(front, 0.0), vec4(origin, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	v_seed = seed + dot(origin, vec3(0.137, 0.071, 0.291));
}

void fragment() {
	float y = 1.0 - UV.y;  // 0 at the base
	float x = (UV.x - 0.5) * 2.0;
	float t = TIME * speed;
	// The whole flame sways, more the higher it goes.
	float sway = (fx_fbm2(vec2(v_seed * 3.1, t * 1.1)) - 0.5) * 0.55 * y * y;
	x -= sway;
	vec2 q = vec2(x * 1.4 + v_seed, y * 1.25 - t * 1.7);
	vec2 warp = vec2(fx_fbm2(q * 1.2), fx_fbm2(q * 1.2 + vec2(7.1, 3.3))) - 0.5;
	float n = fx_fbm2(q * 2.1 + warp * 1.7 * turbulence + vec2(0.0, -t * 0.9));
	float fine = fx_noise2(q * 7.0 + warp * 3.0 - vec2(0.0, t * 3.0));
	// A teardrop body that narrows to tongues.
	float body = width * pow(clamp(1.0 - y, 0.0, 1.0), 0.6) * (0.75 + 0.5 * n);
	float shape = 1.0 - smoothstep(body * 0.45, body, abs(x));
	float base = smoothstep(0.0, 0.1, y);
	float heat = shape * base * (n * 1.45 + fine * 0.25 - y * 0.95 + 0.3);
	// The very middle of the base burns white.
	heat += (1.0 - smoothstep(0.0, body * 0.5, abs(x))) * (1.0 - smoothstep(0.0, 0.45, y)) * 0.35 * shape;
	heat = clamp(heat, 0.0, 1.0);
	float alpha = smoothstep(0.04, 0.28, heat);
	vec3 col = fx_fire_ramp(heat, edge_color, fire_color, core_color);
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	float soft = clamp((VERTEX.z - view.z) / soft_depth, 0.0, 1.0);
	ALBEDO = col * alpha * intensity * soft;
	// Premultiplied with no alpha: adds light exactly like blend_add, but leaves the
	// target's alpha alone, so glows stay see-through in transparent previews
	// (CharacterAvatar) instead of turning into dark squares.
	ALPHA = 0.0;
}
