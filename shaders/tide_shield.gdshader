shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The tide shield (Riptide): a skin of moving water. Caustic light flows over
// it, the world behind ripples as through a wave, foam laces the rim and
// droplets glint.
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
	VERTEX = shield_deform(VERTEX, local_n, TIME * 0.9);
}

void fragment() {
	vec3 n = local_n;
	float t = TIME * (0.7 + 0.3 * flicker);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.2);
	float hits_glow = shield_hits(n);
	float front = shield_front(n, TIME);
	vec3 p = n * 3.0 + vec3(TIME * 0.3, -TIME * 0.4, 0.0);
	vec3 warp = vec3(fx_fbm3(p), fx_fbm3(p + 5.1), 0.0) - 0.5;
	float c1 = 1.0 - smoothstep(0.0, 0.08, abs(fx_noise3(p * 1.4 + warp * 2.0) - 0.5));
	float c2 = 1.0 - smoothstep(0.0, 0.06, abs(fx_noise3(p * 2.3 - warp * 2.0 + 3.0) - 0.5));
	vec2 off = (NORMAL.xy * (0.3 + rim) + warp.xy * 1.5) * 0.05 * intensity;
	vec3 behind = shield_behind(SCREEN_UV, off, 0.25, 0.8);
	float foam = smoothstep(0.55, 0.8, fx_fbm3(n * 7.0 + vec3(TIME * 0.5))) * pow(rim, 1.5);
	ALBEDO = behind * mix(vec3(1.0), cell_color * 1.4, 0.4) + edge_color * (c1 * 0.9 + c2 * 0.6)
			+ vec3(0.9, 0.97, 1.0) * foam * 1.8 + cell_color * rim * 1.0 + vec3(1.0) * shield_spec(VIEW, NORMAL, 120.0) * 3.5
			+ mix(edge_color, vec3(1.0), 0.5) * hits_glow * 1.3 + vec3(1.0) * front * 2.0;
	ALPHA = intensity * shield_shown(n, TIME);
}
