shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The Sanctuary (Legendary spell): a dome of light written all over with
// golden runes, after the rune-shield concept art. The world through it is
// warm and gently bent, the runes glow and breathe, light spills from the
// rim and rays flicker up its sides, and where it meets the ground a ring
// of white-gold burns. `reveal` raises it from the ground and lowers it away.
#include "res://shaders/fire_common.gdshaderinc"
#include "res://shaders/hazard_runes.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec3 gold : source_color = vec3(1.0, 0.78, 0.3);
uniform float reveal = 1.0;
uniform float intensity = 1.0;

varying vec3 local_n;

void vertex() {
	local_n = normalize(VERTEX);
}

void fragment() {
	vec3 n = local_n;
	float h = n.y;
	float facing = abs(dot(NORMAL, VIEW));
	float rim = pow(1.0 - facing, 2.0);
	// Runes in rows round the dome, each row turning its own way.
	float a = atan(n.z, n.x) / 6.2831853 + 0.5;
	float row = floor(h * 7.0);
	float drift = TIME * 0.02 * (mod(row, 2.0) * 2.0 - 1.0);
	float cells = max(6.0, floor(sqrt(max(0.0, 1.0 - h * h)) * 26.0));
	vec2 grid = vec2((a + drift) * cells, h * 7.0);
	vec2 cell = floor(grid);
	float glyph = hz_rune(fract(grid), fx_hash2(cell) * 113.0) * step(0.12, fx_hash2(cell + 3.3));
	float breathe = 0.6 + 0.4 * sin(TIME * 2.2 + fx_hash2(cell) * 6.2831853);
	float rays = pow(max(0.0, fx_noise2(vec2(a * 40.0, TIME * 0.8)) - 0.45) * 1.8, 2.0) * (1.0 - h);
	vec2 off = NORMAL.xy * (0.2 + rim) * 0.03;
	vec3 behind = textureLod(screen_tex, SCREEN_UV - off, 0.8).rgb;
	float base = 1.0 - smoothstep(0.0, 0.07, h);
	float shown = 1.0 - smoothstep(reveal - 0.04, reveal + 0.02, h + (fx_noise2(vec2(a * 30.0, TIME)) - 0.5) * 0.06);
	vec3 col = behind * mix(vec3(1.0), gold * 1.3, 0.22) + gold * glyph * breathe * 3.4 + gold * rim * 1.4
			+ mix(gold, vec3(1.0), 0.5) * (rays * 1.6 + base * 3.0) + gold * 0.04;
	ALBEDO = col;
	ALPHA = intensity * shown * (FRONT_FACING ? 1.0 : 0.6);
}
