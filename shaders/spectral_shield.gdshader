shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The spectral shield (Unquiet, Hymn of Silence, Last Crossing): a veil of
// ghost-mist. Pale wisps drift and curl over it, faint ghost lights pass
// inside, the world behind fades as through fog.
#include "res://shaders/fire_common.gdshaderinc"
#include "res://shaders/hazard_runes.gdshaderinc"
#include "res://shaders/shield_body.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
#include "res://shaders/shield_glass.gdshaderinc"
uniform vec3 cell_color : source_color = vec3(0.35, 0.65, 1.0);
uniform vec3 edge_color : source_color = vec3(0.75, 0.92, 1.0);
uniform float intensity = 1.0;
uniform float flicker = 1.0;
uniform float pulse = 0.0;
uniform float variant = 0.0;   // a per-spell twist on the look (0..1)

void vertex() {
	local_n = normalize(VERTEX);
	VERTEX = shield_deform(VERTEX, local_n, TIME * 0.7);
}

void fragment() {
	vec3 n = local_n;
	float t = TIME * (0.7 + 0.3 * flicker);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.2);
	float hits_glow = shield_hits(n);
	float front = shield_front(n, TIME);
	vec3 p = n * 2.2 + vec3(0.0, TIME * 0.25, 0.0);
	vec3 warp = vec3(fx_fbm3(p), fx_fbm3(p + 6.3), 0.0) - 0.5;
	float mist = fx_fbm3(p * 1.5 + warp * 2.5);
	float wisp = smoothstep(0.55, 0.85, mist);
	float lights = pow(max(0.0, fx_noise3(n * 3.0 + vec3(TIME * 0.5)) - 0.55) * 2.2, 3.0) * facing;
	vec2 off = (NORMAL.xy * 0.5 + warp.xy) * 0.035 * intensity;
	vec3 behind = shield_behind(SCREEN_UV, off, 0.15, 1.8);
	behind = mix(behind, vec3(dot(behind, vec3(0.3, 0.5, 0.2))) * cell_color * 1.5, 0.5);
	ALBEDO = behind + cell_color * mist * 0.3 + edge_color * wisp * 1.3 + vec3(1.0) * lights * 2.0
			+ edge_color * rim * 1.5 + mix(edge_color, vec3(1.0), 0.5) * hits_glow * 1.3 + vec3(1.0) * front * 2.0;
	ALPHA = intensity * shield_shown(n, TIME);
}
