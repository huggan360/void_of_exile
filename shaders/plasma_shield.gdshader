shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The plasma shield (MagicShield "plasma": blood, hellfire, dragonfire,
// madness): a ball of red-hot plasma. The world behind it shimmers and
// churns as through scorching air and is stained deep red; fat streaks and
// thin forks of plasma crawl and jump over it, arcs reach in from a glowing
// heart, and the rim burns. Hits dent it, spit light and ripple.
#include "res://shaders/fire_common.gdshaderinc"
#include "res://shaders/shield_body.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec3 cell_color : source_color = vec3(1.0, 0.15, 0.1);
uniform vec3 edge_color : source_color = vec3(1.0, 0.55, 0.35);
uniform float intensity = 1.0;
uniform float flicker = 1.0;
uniform float pulse = 0.0;

void vertex() {
	local_n = normalize(VERTEX);
	VERTEX = shield_deform(VERTEX, local_n, TIME * 1.6);
}

float streaks(vec3 p, float t, float width) {
	vec3 warp = vec3(fx_fbm3(p * 0.8 + vec3(0.0, t * 0.9, 0.0)), fx_fbm3(p * 0.8 + vec3(3.3, -t * 0.7, 1.1)), fx_fbm3(p * 0.8 + vec3(-t * 0.6, 2.2, 5.5))) - 0.5;
	return 1.0 - smoothstep(0.0, width, abs(fx_noise3(p * 2.2 + warp * 3.0) - 0.5));
}

void fragment() {
	vec3 n = local_n;
	float t = TIME * (1.0 + 0.8 * flicker);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 1.8);
	float boil = fx_fbm3(n * 2.4 + vec3(0.0, -t * 0.6, t * 0.35));
	// Scorching air: the world behind churns and is stained red.
	vec2 heat = vec2(fx_fbm3(n * 3.0 + vec3(t)), fx_fbm3(n * 3.0 + vec3(4.0, -t, 2.0))) - 0.5;
	vec2 off = (NORMAL.xy * (0.3 + rim * 1.4) + heat * 1.6) * 0.045 * intensity;
	vec3 behind = textureLod(screen_tex, SCREEN_UV - off, 1.0 + rim).rgb;
	behind = mix(behind, behind * cell_color * 1.6, 0.55);
	float jump = floor(t * 9.0);
	float big = streaks(n * 1.6, t * 0.6, 0.05);
	float forks = streaks(n * 3.4 + vec3(jump * 0.13), t, 0.03) * step(0.35, fx_hash3(vec3(jump, 1.0, 2.0)) + 0.4);
	float tendrils = streaks(n * 2.0 + vec3(t * 0.4), t * 1.3, 0.08) * facing;
	vec3 hot = mix(cell_color, vec3(1.0, 0.9, 0.8), 0.55);
	vec3 col = behind
			+ cell_color * (boil * 0.35 + pulse * 0.6) * (0.4 + rim)
			+ cell_color * big * 1.8 + hot * forks * 2.2 + cell_color * tendrils * 1.1
			+ hot * pow(facing, 6.0) * 0.6
			+ edge_color * rim * (1.4 + boil)
			+ hot * shield_hits(n) * 1.3
			+ hot * shield_front(n, TIME) * 2.4;
	ALBEDO = col;
	ALPHA = intensity * shield_shown(n, TIME);
}
