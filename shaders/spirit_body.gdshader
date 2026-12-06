shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// A summoned spirit's translucent body (SpellDragon): glassy, the world
// behind bent through it and tinted, a bright rim, wisps of light flowing
// inside along the body, faint scales catching the light. After the spirit-
// beast concept art.
#include "res://shaders/fire_common.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.35, 0.65, 1.0);
uniform vec3 glow : source_color = vec3(0.8, 0.95, 1.0);
uniform float intensity = 1.0;
uniform float seed = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.0);
	vec3 p = world_pos * 1.3 + vec3(seed);
	vec3 warp = vec3(fx_fbm3(p + vec3(TIME * 0.6, 0.0, 0.0)), fx_fbm3(p + vec3(3.1, -TIME * 0.5, 1.2)), 0.0) - 0.5;
	float wisps = smoothstep(0.55, 0.85, fx_fbm3(p * 1.4 + warp * 2.5 - vec3(0.0, TIME * 0.8, 0.0)));
	float scales = pow(max(0.0, sin(p.x * 14.0 + sin(p.z * 14.0) * 1.5) * sin(p.z * 14.0 + p.y * 6.0)), 6.0) * facing;
	vec2 off = (NORMAL.xy * (0.3 + rim * 1.4) + warp.xy) * 0.045;
	vec3 behind = textureLod(screen_tex, SCREEN_UV - off, 1.0).rgb;
	vec3 col = behind * mix(vec3(1.0), tint * 1.4, 0.45) + tint * 0.12 + glow * wisps * 1.6 + glow * rim * 2.2 + glow * scales * 0.5;
	ALBEDO = col * intensity;
	ALPHA = clamp(0.55 + rim, 0.0, 1.0) * intensity;
}
