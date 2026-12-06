shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The venom shield (Venom): a toxic membrane. Bubbles swell and pop over it,
// acid slicks flow across, the world behind is sickly and blurred.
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
	VERTEX = shield_deform(VERTEX, local_n, TIME * 1.0);
}

void fragment() {
	vec3 n = local_n;
	float t = TIME * (0.7 + 0.3 * flicker);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.2);
	float hits_glow = shield_hits(n);
	float front = shield_front(n, TIME);
	vec3 p = n * 6.0 + vec3(0.0, -TIME * 0.5, 0.0);
	vec3 pi = floor(p);
	vec3 pf = fract(p) - 0.5;
	float size = fx_hash3(pi) * 0.4;
	float life = fract(TIME * 0.4 + fx_hash3(pi + 2.0));
	float bubble = (1.0 - smoothstep(0.0, 0.03, abs(length(pf) - size * life))) * step(0.5, fx_hash3(pi + 9.0)) * (1.0 - life);
	float slick = fx_fbm3(n * 3.0 + vec3(TIME * 0.3, 0.0, -TIME * 0.2));
	vec2 off = (NORMAL.xy * (0.3 + rim) + (slick - 0.5)) * 0.04 * intensity;
	vec3 behind = shield_behind(SCREEN_UV, off, 0.2, 1.6) * mix(vec3(1.0), cell_color * 1.3, 0.45);
	ALBEDO = behind + cell_color * smoothstep(0.45, 0.8, slick) * 0.7 + edge_color * bubble * 2.6
			+ edge_color * rim * 1.4 + vec3(1.0) * shield_spec(VIEW, NORMAL, 80.0) * 2.5
			+ mix(edge_color, vec3(1.0), 0.4) * hits_glow * 1.3 + vec3(1.0) * front * 2.0;
	ALPHA = intensity * shield_shown(n, TIME);
}
