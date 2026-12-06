shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The void shield (Blue, Eclipse, Hollow Throne): a pocket of darkness that
// swallows the light behind it and swirls it like a black hole, with ribbons of
// violet light spiralling round it and a burning event-horizon rim.
// variant: 1 adds an eclipse ring of white fire.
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
	VERTEX = shield_deform(VERTEX, local_n, TIME * 0.6);
}

void fragment() {
	vec3 n = local_n;
	float t = TIME * (0.7 + 0.3 * flicker);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.2);
	float hits_glow = shield_hits(n);
	float front = shield_front(n, TIME);
	float swirl_a = (1.0 - facing) * 4.0 + TIME * 0.6;
	vec2 spin = vec2(cos(swirl_a), sin(swirl_a)) * (1.0 - facing);
	vec2 off = (NORMAL.xy * 1.6 + spin * 0.8) * 0.06 * intensity;
	vec3 behind = shield_behind(SCREEN_UV, off, 0.6, 1.5) * mix(0.15, 0.7, rim);
	float band = 0.0;
	for (int k = 0; k < 3; k++) {
		float a = atan(n.z, n.x) + float(k) * 2.094;
		float helix = n.y * (2.5 + float(k) * 0.7) + a / 6.2831853 * 2.0 - TIME * (0.35 + float(k) * 0.12);
		band += exp(-pow((fract(helix) - 0.5) / 0.035, 2.0)) * (0.6 + 0.4 * fx_noise2(vec2(a * 3.0, TIME)));
	}
	float horizon = pow(rim, 4.0);
	float eclipse = step(0.5, variant) * exp(-pow((facing - 0.18) / 0.05, 2.0));
	ALBEDO = behind + cell_color * band * 2.0 * (0.4 + rim) + mix(edge_color, vec3(1.0), 0.3) * horizon * 2.5
			+ vec3(1.0, 0.95, 0.85) * eclipse * 3.0 + edge_color * hits_glow * 1.5 + edge_color * pulse * 0.4
			+ vec3(1.0) * front * 2.0;
	ALPHA = intensity * shield_shown(n, TIME);
}
