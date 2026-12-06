shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The energy layer of a travelling ring (MagicRing, and boss ripples), over
// its warp torus: light streaming round the ring, a white-hot leading edge on
// the outside, a softer wake inside. Styles match the shields: 0 energy
// (flowing streaks), 1 hex (clean tech segments), 2 plasma (red crackling
// tendrils). Arcs weakened by a clash dim and break (arc_strength).
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 ring_color : source_color = vec3(0.4, 0.7, 1.0);
uniform vec3 edge_color : source_color = vec3(0.85, 0.95, 1.0);
uniform float intensity = 1.0;
uniform float ring_radius = 1.0;
uniform int style = 0;
uniform bool use_arcs = false;
uniform float arc_strength[64];

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec2 flat_p = local_pos.xz;
	float ang = atan(flat_p.y, flat_p.x);
	float u = fract(ang / 6.2831853 + 1.0);
	float out_d = length(flat_p) - ring_radius;           // + outside the ring's centre line
	float tube = atan(local_pos.y, out_d) / 3.14159;      // 0 = outer edge, +-1 = inner
	float lead = 1.0 - smoothstep(0.0, 0.45, abs(tube));  // the outer face
	float strength = 1.0;
	if (use_arcs) {
		int seg = clamp(int(u * 64.0), 0, 63);
		strength = arc_strength[seg];
	}
	float t = TIME;
	float along = u * max(ring_radius, 1.0) * 6.0;
	float streams = fx_fbm2(vec2(along - t * 6.0, tube * 2.0));
	float facing = abs(dot(NORMAL, VIEW));
	float rim = pow(1.0 - facing, 2.0);
	vec3 col;
	if (style == 2) {
		float forks = 1.0 - smoothstep(0.0, 0.05, abs(fx_noise2(vec2(along * 2.0 - t * 9.0, tube * 3.0 + t * 4.0)) - 0.5));
		col = ring_color * (0.4 + streams * 0.8 + forks * 2.2) + vec3(1.0, 0.85, 0.75) * lead * lead * 1.8;
	} else if (style == 1) {
		float sector = fract(u * 36.0);
		float seg_line = smoothstep(0.04, 0.10, sector) * (1.0 - smoothstep(0.83, 0.90, sector));
		col = seg_line * (ring_color * (0.1 + lead) + edge_color * pow(lead, 4.0) * 2.4);
	} else {
		float streak = smoothstep(0.55, 0.9, streams);
		col = ring_color * (0.35 + streams * 0.6) + edge_color * (streak * 1.6 + lead * 1.4);
	}
	col += edge_color * rim * (style == 1 ? 0.1 : 0.6);
	ALBEDO = col * intensity * strength * strength;
}
