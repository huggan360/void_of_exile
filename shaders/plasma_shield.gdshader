shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The plasma shield (MagicShield style "plasma": blood, hellfire, dragonfire,
// madness): a churning ball of plasma. Red-hot streaks crawl and fork over the
// surface and arc in from a glowing core, flickering like a plasma globe; the
// rim burns. Same reveal, hits and pulse as the energy shield.
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 cell_color : source_color = vec3(1.0, 0.15, 0.1);
uniform vec3 edge_color : source_color = vec3(1.0, 0.55, 0.35);
uniform float intensity = 1.0;
uniform float reveal = 1.0;
uniform float flicker = 1.0;
uniform float pulse = 0.0;
uniform vec4 hits[8];
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;

varying vec3 local_n;

void vertex() {
	local_n = normalize(VERTEX);
}

float streaks(vec3 p, float t, float width) {
	vec3 warp = vec3(fx_fbm3(p * 0.8 + vec3(0.0, t * 0.9, 0.0)), fx_fbm3(p * 0.8 + vec3(3.3, -t * 0.7, 1.1)), fx_fbm3(p * 0.8 + vec3(-t * 0.6, 2.2, 5.5))) - 0.5;
	float n = fx_noise3(p * 2.2 + warp * 3.0);
	return 1.0 - smoothstep(0.0, width, abs(n - 0.5));
}

void fragment() {
	vec3 n = local_n;
	float t = TIME * (1.0 + 0.8 * flicker);
	float facing = abs(dot(NORMAL, VIEW));
	float rim = pow(1.0 - facing, 1.8);
	// Fat slow streaks, thin fast forks, and a flicker that makes them jump.
	float jump = floor(t * 9.0);
	float big = streaks(n * 1.6, t * 0.6, 0.05);
	float forks = streaks(n * 3.4 + vec3(jump * 0.13), t, 0.03) * step(0.35, fx_hash3(vec3(jump, 1.0, 2.0)) + 0.4);
	// Arcs reaching in from the core: brightest where you look into the middle.
	float core = pow(facing, 6.0);
	float tendrils = streaks(n * 2.0 + vec3(t * 0.4), t * 1.3, 0.08) * facing;
	float boil = fx_fbm3(n * 2.5 + vec3(0.0, -t * 0.5, t * 0.3));

	float height = n.y * 0.5 + 0.5;
	float waver = (fx_noise3(n * 5.0 + vec3(t * 2.0)) - 0.5) * 0.18;
	float level = reveal * 1.12 - 0.06;
	float shown = 1.0 - smoothstep(level - 0.02, level + 0.02, height + waver);
	float front = (1.0 - smoothstep(0.0, 0.05, abs(height + waver - level))) * step(0.01, reveal) * (1.0 - step(0.999, reveal));

	float hit_glow = 0.0;
	for (int i = 0; i < 8; i++) {
		vec4 h = hits[i];
		if (h.w <= 0.0 || h.w >= 1.0) continue;
		float d = acos(clamp(dot(n, normalize(h.xyz)), -1.0, 1.0));
		float age = h.w;
		hit_glow += exp(-pow((d - age * 2.4) / 0.1, 2.0)) * (1.0 - age) * 1.5
				+ (1.0 - smoothstep(0.0, 0.6, d)) * pow(1.0 - age, 2.0) * (2.0 + forks * 3.0);
	}

	vec3 hot = mix(cell_color, vec3(1.0, 0.9, 0.8), 0.55);
	vec3 col = cell_color * (0.07 + boil * 0.1 + pulse * 0.5)
			+ cell_color * big * (1.4 + pulse * 2.0) + hot * forks * 1.8
			+ cell_color * tendrils * 0.9 + hot * core * 0.5
			+ edge_color * rim * (1.3 + boil * 0.8)
			+ hot * hit_glow + vec3(1.0, 0.8, 0.7) * front * 2.4;
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	col += edge_color * (1.0 - smoothstep(0.0, 0.25, abs(VERTEX.z - view.z))) * 2.2;
	float side = FRONT_FACING ? 1.0 : 0.4;
	ALBEDO = col * intensity * shown * side;
}
