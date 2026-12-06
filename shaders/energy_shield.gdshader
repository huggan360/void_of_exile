shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The energy shield (MagicShield "energy"): a magic soap bubble. It bends and
// splits the world behind it like thick glass (red, green and blue each a
// little apart), its thin film swirls through rainbow colours that brighten
// towards the rim, glassy streaks drift over it, and a sharp highlight sits
// on top. The spell tints it; every hit dents it, flares and ripples.
#include "res://shaders/fire_common.gdshaderinc"
#include "res://shaders/shield_body.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec3 cell_color : source_color = vec3(0.35, 0.65, 1.0);
uniform vec3 edge_color : source_color = vec3(0.75, 0.92, 1.0);
uniform float intensity = 1.0;
uniform float flicker = 1.0;
uniform float pulse = 0.0;
uniform float refraction = 0.05;

void vertex() {
	local_n = normalize(VERTEX);
	VERTEX = shield_deform(VERTEX, local_n, TIME);
}

void fragment() {
	vec3 n = local_n;
	float t = TIME * (0.7 + 0.3 * flicker);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.2);
	vec3 swirl = vec3(fx_fbm3(n * 1.4 + vec3(0.0, t * 0.25, 0.0)), fx_fbm3(n * 1.4 + vec3(5.2, -t * 0.2, 1.3)), 0.0) - 0.5;
	float thick = fx_fbm3(n * 1.8 + swirl * 2.4 + vec3(t * 0.1, 0.0, 0.0));
	vec3 film = 0.5 + 0.5 * cos(6.2831853 * (thick * 1.7 + facing * 0.9 + vec3(0.0, 0.33, 0.67)));
	// Thick glass: the world behind bends with the surface and splits into colour at the rim.
	vec2 off = (NORMAL.xy * (0.35 + rim * 1.9) + swirl.xy * 0.9) * refraction * intensity;
	float split = 0.22 + rim * 0.7;
	float blur = rim * 1.4;
	vec3 behind = vec3(textureLod(screen_tex, SCREEN_UV - off * (1.0 + split), blur).r,
			textureLod(screen_tex, SCREEN_UV - off, blur).g,
			textureLod(screen_tex, SCREEN_UV - off * (1.0 - split), blur).b);
	float streak = smoothstep(0.6, 0.95, fx_fbm3(n * vec3(1.0, 2.6, 1.0) * 1.3 + swirl * 3.0 + vec3(0.0, t * 0.35, 0.0)));
	float spec = pow(max(dot(reflect(-VIEW, NORMAL), normalize(vec3(-0.35, 0.75, 0.55))), 0.0), 70.0);
	float spec2 = pow(max(dot(reflect(-VIEW, NORMAL), normalize(vec3(0.5, -0.2, 0.8))), 0.0), 25.0);
	float hits_glow = shield_hits(n);
	vec3 col = behind * mix(vec3(1.0), cell_color * 1.3, 0.18)
			+ film * rim * 0.85 * mix(vec3(1.0), cell_color, 0.35)
			+ mix(edge_color, film, 0.5) * streak * 0.45
			+ edge_color * pow(rim, 3.0) * 1.3
			+ vec3(1.0) * (spec * 3.0 + spec2 * 0.4)
			+ mix(edge_color, vec3(1.0), 0.5) * hits_glow
			+ edge_color * pulse * 0.5
			+ vec3(1.0) * shield_front(n, TIME) * 2.0;
	ALBEDO = col;
	ALPHA = intensity * shield_shown(n, TIME);
}
