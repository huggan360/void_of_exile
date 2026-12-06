shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The nature shield (Rootbound, Spore Bloom, Twin Bloom): living light. Vines
// of glowing green curl over it and grow, leaf shapes drift, pollen motes
// twinkle and a soft bloom fills it. variant 0 forest, 0.5 spores, 1 blossom.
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
	VERTEX = shield_deform(VERTEX, local_n, TIME * 0.5);
}

void fragment() {
	vec3 n = local_n;
	float t = TIME * (0.7 + 0.3 * flicker);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.2);
	float hits_glow = shield_hits(n);
	float front = shield_front(n, TIME);
	vec3 p = n * 2.4;
	vec3 warp = vec3(fx_fbm3(p + vec3(0.0, TIME * 0.15, 0.0)), fx_fbm3(p + 3.7), 0.0) - 0.5;
	float vine = 1.0 - smoothstep(0.0, 0.03, abs(fx_noise3(p * 1.3 + warp * 3.0) - 0.5));
	float grow = smoothstep(0.3, 0.7, fx_noise3(p * 0.7 + vec3(0.0, -TIME * 0.2, 0.0)));
	float leaf = smoothstep(0.62, 0.78, fx_fbm3(n * 5.0 + warp * 2.0 + vec3(TIME * 0.1)));
	float pollen = step(0.975, fx_hash3(floor(n * 30.0 + vec3(0.0, TIME * 0.8, 0.0))));
	vec2 off = NORMAL.xy * (0.3 + rim) * 0.035 * intensity;
	vec3 behind = shield_behind(SCREEN_UV, off, 0.2, 0.7);
	vec3 bloom = mix(cell_color, vec3(1.0, 0.6, 0.85), step(0.8, variant) * 0.7);
	ALBEDO = behind * mix(vec3(1.0), bloom, 0.2) + edge_color * vine * grow * 2.2 + bloom * leaf * 0.7
			+ vec3(1.0, 0.95, 0.6) * pollen * 3.0 + bloom * rim * 1.3 + vec3(1.0) * shield_spec(VIEW, NORMAL, 40.0)
			+ mix(edge_color, vec3(1.0), 0.5) * hits_glow * 1.3 + vec3(1.0) * front * 2.0;
	ALPHA = intensity * shield_shown(n, TIME);
}
