shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The hex shield (MagicShield style "hex", tech spells), over the warp bubble: a lattice
// of hexagons (projected from three sides so it never seams, even from above)
// with a bright rim where you look across it, energy flickering through the
// cells, and a glowing seam where it cuts into the ground.
//  - reveal 0..1: cells switch on from the ground up with hot edges (raising
//    the shield) and go out the same way.
//  - hits: up to 8 impacts (xyz local direction, w age 0..1): the cells round
//    each flare and a ripple races out across the surface.
//  - back faces are drawn dimmer, so the far side shows through.
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 cell_color : source_color = vec3(0.35, 0.65, 1.0);
uniform vec3 edge_color : source_color = vec3(0.75, 0.92, 1.0);
uniform float intensity = 1.0;
uniform float reveal = 1.0;
uniform float hex_scale = 3.2;     // hexagons across one metre-ish
uniform float flicker = 1.0;
uniform float pulse = 0.0;         // the whole skin flashes when hit
uniform vec4 hits[8];
uniform sampler2D depth_tex : hint_depth_texture, filter_linear;

varying vec3 local_pos;
varying vec3 local_n;

float hex_dist(vec2 p) {
	p = abs(p);
	return max(dot(p, normalize(vec2(1.0, 1.7320508))), p.x);
}

// xy: distance to the cell's edge (0 on the edge) and a per-cell random id.
vec2 hex_cell(vec2 uv) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 a = mod(uv, r) - h;
	vec2 b = mod(uv - h, r) - h;
	vec2 gv = dot(a, a) < dot(b, b) ? a : b;
	vec2 id = uv - gv;
	return vec2(0.5 - hex_dist(gv), fx_hash2(id));
}

void vertex() {
	local_pos = VERTEX;
	local_n = normalize(VERTEX);
}

void fragment() {
	vec3 n = local_n;
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 p = local_pos * hex_scale;
	vec2 cx = hex_cell(p.zy);
	vec2 cy = hex_cell(p.xz);
	vec2 cz = hex_cell(p.xy);
	float edge_d = cx.x * w.x + cy.x * w.y + cz.x * w.z;
	float cell_id = w.x > w.y && w.x > w.z ? cx.y : (w.y > w.z ? cy.y : cz.y);
	float line = 1.0 - smoothstep(0.0, 0.06, edge_d);
	float inner = smoothstep(0.04, 0.35, edge_d);

	float facing = abs(dot(NORMAL, VIEW));
	float rim = pow(1.0 - facing, 2.5);
	float t = TIME;
	// Energy crawling through the lattice: a slow band and cells that flicker on.
	float band = fx_noise3(n * 3.0 + vec3(0.0, t * 0.7, 0.0));
	float spark = step(0.93 - 0.05 * flicker, fract(cell_id * 13.7 + floor(t * 3.0 + cell_id * 5.0) * 0.37));

	// Reveal from the ground up, cell by cell, with a hot front.
	float height = n.y * 0.5 + 0.5;
	float gate = height * 0.75 + cell_id * 0.25;
	float shown = step(gate, reveal * 1.05);
	float front = (1.0 - smoothstep(0.0, 0.12, abs(gate - reveal * 1.05))) * step(0.02, reveal) * (1.0 - step(0.999, reveal));

	// Impacts: the cells round each one flare, a ripple races outwards.
	float hit_glow = 0.0;
	for (int i = 0; i < 8; i++) {
		vec4 h = hits[i];
		if (h.w <= 0.0 || h.w >= 1.0) continue;
		float d = acos(clamp(dot(n, normalize(h.xyz)), -1.0, 1.0));
		float age = h.w;
		float ring = exp(-pow((d - age * 2.4) / 0.12, 2.0)) * (1.0 - age);
		float core = (1.0 - smoothstep(0.0, 0.55, d)) * (1.0 - age) * (1.0 - age);
		hit_glow += ring * 1.6 + core * (0.6 + line * 2.5);
	}

	vec3 col = cell_color * (0.06 * inner + band * 0.08 + spark * 0.35 * inner) * (1.0 + pulse * 2.0)
			+ edge_color * line * (0.45 + band * 0.5 + pulse * 1.5)
			+ edge_color * rim * 1.4
			+ mix(cell_color, vec3(1.0), 0.4) * hit_glow
			+ vec3(1.0) * front * 2.0 * (line + 0.3);
	// A glowing seam where the bubble cuts into the ground.
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	float seam = 1.0 - smoothstep(0.0, 0.25, abs(VERTEX.z - view.z));
	col += edge_color * seam * 2.0;
	float side = FRONT_FACING ? 1.0 : 0.35;
	ALBEDO = col * intensity * shown * side;
}
