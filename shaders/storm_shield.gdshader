shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The storm shield (Storm, Stormeye, Arc Spindle, Eye of the Filament): dark
// storm glass with branching lightning crawling over it. Bolts fork and
// jump, the brightest flash lights the whole skin; the world behind dims
// and bends. variant: how wild the storm is.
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
	VERTEX = shield_deform(VERTEX, local_n, TIME * 1.3);
}

void fragment() {
	vec3 n = local_n;
	float t = TIME * (0.7 + 0.3 * flicker);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.2);
	float hits_glow = shield_hits(n);
	float front = shield_front(n, TIME);
	vec2 off = NORMAL.xy * (0.3 + rim * 1.6) * 0.04 * intensity;
	vec3 behind = shield_behind(SCREEN_UV, off, 0.3 + rim * 0.5, rim) * 0.62;
	float jump = floor(TIME * (10.0 + variant * 8.0));
	float bolts = 0.0;
	for (int k = 0; k < 3; k++) {
		vec3 p = n * (2.2 + float(k) * 1.4) + vec3(jump * 0.21 + float(k) * 3.0);
		vec3 warp = vec3(fx_fbm3(p * 0.9), fx_fbm3(p * 0.9 + 4.4), fx_fbm3(p * 0.9 + 8.8)) - 0.5;
		float line = 1.0 - smoothstep(0.0, 0.022 - float(k) * 0.004, abs(fx_noise3(p * 1.6 + warp * 2.6) - 0.5));
		bolts += line * step(0.3, fx_hash3(vec3(jump, float(k), 4.0))) * (1.0 - float(k) * 0.25);
	}
	float flash = step(0.86, fx_hash3(vec3(jump, 9.0, 1.0)));
	float haze = fx_fbm3(n * 2.0 + vec3(0.0, t * 0.4, 0.0));
	vec3 hot = mix(edge_color, vec3(1.0), 0.6);
	ALBEDO = behind * mix(vec3(1.0), cell_color, 0.4) + cell_color * haze * 0.25 * (0.3 + rim)
			+ hot * bolts * 3.2 + cell_color * flash * 0.55 + edge_color * pow(rim, 2.0) * 1.6
			+ vec3(1.0) * shield_spec(VIEW, NORMAL, 60.0) * 2.0 + hot * hits_glow * 1.4 + vec3(1.0) * front * 2.0;
	ALPHA = intensity * shield_shown(n, TIME);
}
