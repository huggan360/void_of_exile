shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The crystal shield (Frost, Winter Oath, Prism, Jade): faceted ice. Each
// facet bends the world its own way and catches light on its edges, frost
// cracks run through it, rime gathers at the bottom and glints sparkle.
// variant 0 ice, 0.5 jade, 1 prism (facets split into rainbow light).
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
	VERTEX = shield_deform(VERTEX, local_n, TIME * 0.4);
}

void fragment() {
	vec3 n = local_n;
	float t = TIME * (0.7 + 0.3 * flicker);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.2);
	float hits_glow = shield_hits(n);
	float front = shield_front(n, TIME);
	// Facets: the nearest of a few random points on the sphere (Voronoi).
	vec3 g = n * 4.0;
	vec3 gi = floor(g);
	float d1 = 9.0;
	float d2 = 9.0;
	vec3 best = vec3(0.0);
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		vec3 c = gi + vec3(float(x), float(y), float(z));
		vec3 pt = c + vec3(fx_hash3(c), fx_hash3(c + 3.1), fx_hash3(c + 7.7));
		float d = length(g - pt);
		if (d < d1) { d2 = d1; d1 = d; best = c; } else if (d < d2) { d2 = d; }
	}
	float edge_line = 1.0 - smoothstep(0.0, 0.08, d2 - d1);
	float id = fx_hash3(best);
	vec2 tilt = (vec2(fx_hash3(best + 1.0), fx_hash3(best + 2.0)) - 0.5) * 0.05;
	vec2 off = (NORMAL.xy * (0.3 + rim) * 0.05 + tilt) * intensity;
	float split = 0.3 + variant * 1.4;
	vec3 behind = shield_behind(SCREEN_UV, off, split, 0.4 + rim);
	vec3 rainbow = 0.5 + 0.5 * cos(6.2831853 * (id + facing + vec3(0.0, 0.33, 0.67)));
	float crack = 1.0 - smoothstep(0.0, 0.025, abs(fx_noise3(n * 6.0) - 0.5));
	float rime = smoothstep(0.1, -0.6, n.y) * fx_fbm3(n * 9.0);
	float glint = step(0.985, fx_hash3(floor(n * 40.0) + floor(TIME * 3.0)));
	vec3 tint = mix(cell_color, rainbow, step(0.8, variant) * 0.6);
	ALBEDO = behind * mix(vec3(1.0), tint * 1.3, 0.3) + tint * id * 0.12 + edge_color * edge_line * (0.9 + pulse)
			+ vec3(0.85, 0.95, 1.0) * (crack * 0.6 + rime * 1.2) + vec3(1.0) * glint * 3.0
			+ edge_color * rim * 1.2 + vec3(1.0) * shield_spec(VIEW, NORMAL, 90.0) * 3.0
			+ mix(edge_color, vec3(1.0), 0.5) * hits_glow * (1.0 + edge_line * 2.0) + vec3(1.0) * front * 2.0;
	ALPHA = intensity * shield_shown(n, TIME);
}
