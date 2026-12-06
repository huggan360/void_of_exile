shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The holy shield (Divine, Golden Seam): a dome written all over with
// golden runes that glow and breathe, light spilling out through them in rays,
// a warm radiance at the rim. variant shifts the script.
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
	vec3 an = abs(n);
	vec2 plane = an.y > max(an.x, an.z) ? n.xz : (an.x > an.z ? n.zy : n.xy);
	vec2 grid = plane * 5.0 + vec2(TIME * 0.05, 0.0);
	vec2 cell = floor(grid);
	float glyph = hz_rune(fract(grid), fx_hash2(cell) * 97.0 + variant * 31.0) * step(0.18, fx_hash2(cell + 4.0));
	float breathe = 0.65 + 0.35 * sin(TIME * 2.0 + fx_hash2(cell) * 6.0);
	vec2 off = NORMAL.xy * (0.3 + rim) * 0.035 * intensity;
	vec3 behind = shield_behind(SCREEN_UV, off, 0.2, 0.6);
	float rays = pow(max(0.0, fx_noise2(vec2(atan(n.x, n.z) * 6.0, TIME * 0.6)) - 0.3), 2.0) * rim * 3.0;
	vec3 gold = mix(cell_color, vec3(1.0, 0.82, 0.35), 0.5);
	ALBEDO = behind * mix(vec3(1.0), gold, 0.25) + gold * glyph * breathe * 3.2 + gold * 0.08
			+ mix(gold, vec3(1.0), 0.4) * (rim * 1.8 + rays) + vec3(1.0) * shield_spec(VIEW, NORMAL, 50.0) * 1.5
			+ mix(gold, vec3(1.0), 0.5) * hits_glow * 1.5 + edge_color * pulse * 0.6 + vec3(1.0) * front * 2.0;
	ALPHA = intensity * shield_shown(n, TIME);
}
