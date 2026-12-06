shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The metal shield (Golden Draw, Silver Court): a sphere of liquid metal.
// It mirrors the world round it, ripples like quicksilver, and engraved
// filigree lines gleam across it. variant 0 gold, 1 silver.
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
	VERTEX = shield_deform(VERTEX, local_n, TIME * 0.8);
}

void fragment() {
	vec3 n = local_n;
	float t = TIME * (0.7 + 0.3 * flicker);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.2);
	float hits_glow = shield_hits(n);
	float front = shield_front(n, TIME);
	vec3 p = n * 2.0 + vec3(TIME * 0.2);
	vec2 ripple = vec2(fx_fbm3(p), fx_fbm3(p + 4.0)) - 0.5;
	vec2 mirror_uv = vec2(0.5) + reflect(-VIEW, NORMAL).xy * vec2(-0.5, 0.5) * 0.6 + ripple * 0.08;
	vec3 env = textureLod(screen_tex, mirror_uv, 2.5).rgb;
	vec3 metal = mix(vec3(1.0, 0.78, 0.3), vec3(0.85, 0.88, 0.95), variant);
	float filigree = 1.0 - smoothstep(0.0, 0.03, abs(fx_noise3(n * 5.0 + ripple.xyy) - 0.5));
	float gleam = pow(0.5 + 0.5 * sin(n.y * 6.0 + n.x * 3.0 - TIME * 1.5), 30.0);
	vec2 off = NORMAL.xy * 0.03 * intensity;
	vec3 behind = shield_behind(SCREEN_UV, off, 0.1, 0.5);
	vec3 skin = mix(behind * 0.5, env * metal * 1.6, 0.45 + rim * 0.5);
	ALBEDO = skin + metal * filigree * 1.2 + vec3(1.0) * gleam * 2.0 + vec3(1.0) * shield_spec(VIEW, NORMAL, 40.0) * 3.0
			+ metal * rim * 1.1 + mix(metal, vec3(1.0), 0.5) * hits_glow * 1.5 + vec3(1.0) * front * 2.0;
	ALPHA = intensity * shield_shown(n, TIME);
}
