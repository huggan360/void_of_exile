shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The inferno shield (First Flame, Cinder Pact): a sphere of fire. Flames
// stream up round it from a molten base, the air behind shimmers with heat and
// embers wink. variant 1 burns darker (hellfire).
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
	VERTEX = shield_deform(VERTEX, local_n, TIME * 1.2);
}

void fragment() {
	vec3 n = local_n;
	float t = TIME * (0.7 + 0.3 * flicker);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.2);
	float hits_glow = shield_hits(n);
	float front = shield_front(n, TIME);
	float h = n.y * 0.5 + 0.5;
	float a = atan(n.z, n.x);
	vec2 q = vec2(a * 2.0, h * 3.0 - TIME * 1.8);
	vec2 warp = vec2(fx_fbm2(q * 0.8), fx_fbm2(q * 0.8 + 4.2)) - 0.5;
	float heat = clamp(fx_fbm2(q * 1.6 + warp * 2.0) * 1.4 - h * 0.6 + 0.15, 0.0, 1.0);
	vec3 edge = mix(vec3(0.85, 0.1, 0.02), vec3(0.4, 0.0, 0.02), variant);
	vec3 fire = mix(vec3(1.0, 0.42, 0.06), cell_color, 0.4);
	vec3 flame = fx_fire_ramp(heat, edge, fire, vec3(1.0, 0.85, 0.42));
	vec2 off = (NORMAL.xy * 0.4 + warp * 1.2) * 0.04 * intensity;
	vec3 behind = shield_behind(SCREEN_UV, off, 0.15, 1.0) * mix(vec3(1.0), fire, 0.3);
	float ember = step(0.98, fx_hash3(floor(n * 35.0 + vec3(0.0, TIME * 3.0, 0.0))));
	ALBEDO = behind + flame * smoothstep(0.1, 0.4, heat) * (0.5 + rim) + fire * rim * 1.2 + vec3(1.0, 0.8, 0.5) * ember * 3.0
			+ mix(fire, vec3(1.0), 0.5) * hits_glow * 1.4 + vec3(1.0) * front * 2.0;
	ALPHA = intensity * shield_shown(n, TIME);
}
