shader_type spatial;
// The Surface's terrain: 0.25 m voxels, all block types in one material.
//
// Each block type is a palette row (SurfaceBlocks builds `palette`: five
// colors, then style / emission / roughness), found from the face's atlas
// tile (the mesher writes tile x = 2 x block id). Every voxel takes one color
// from its palette by its style and a hash of its position, with a slight
// brightness jitter like the VOX models, so the ground reads as hand-placed
// voxels. Some styles draw a pattern across voxels in world space (cobbles,
// bricks, planks, rock strata). The mesher's ambient occlusion is in COLOR.

const int SPECKLE = 0;
const int GRASS = 1;
const int SAND = 2;
const int COBBLE = 3;
const int CRACKED = 4;
const int SNOW = 5;
const int LAVA = 6;
const int TILES = 7;
const int BRICK = 8;
const int MOSS = 9;
const int CRYSTAL = 10;
const int ICE = 11;
const int STRATA = 12;  // a/b/c layered rock bands, d = mineral flecks, e = moss on tops
const int PLANKS = 13;  // a/b boards, c = seams, d = nails
const int LEAVES = 14;  // a/b/c leaves, d = flowers
const int VEIN = 15;  // a/b/c rock, d and e = glowing veins that wander through it (dungeons)
const int PANES = 16;  // stained glass: a/b/c/d glowing panes in a dark lead frame e

#include "res://shaders/include/glow_ripple.gdshaderinc"
#include "res://shaders/include/voxel_bevel.gdshaderinc"

#include "res://shaders/include/roof_cut.gdshaderinc"
uniform bool roof_cut_enabled = false;

uniform sampler2D palette : filter_nearest;
// Real materials (tools/materials/import_materials.py, SurfaceBlocks.SURFACE_TEX):
// palette row 6 = layer + 1 (0: none), realness, metres per repeat / 16, normal strength.
uniform sampler2DArray terrain_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray terrain_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float atlas_width = 256.0;
uniform float voxel = 0.25;
uniform float jitter = 0.08;
uniform float edge_darkness = 0.1;
// Rounded open edges (voxel_bevel.gdshaderinc): bevel width on each face, in voxels.
uniform float bevel_radius : hint_range(0.0, 0.5) = 0.3;
uniform float bevel_light : hint_range(0.0, 0.5) = 0.12;  // worn-edge light along rounded edges
// MidTerrain only. Clip near columns without stretching cliffs into ramps.
uniform float lod_near_radius = 0.0;
uniform vec2 lod_origin = vec2(0.0);

varying vec3 world_pos;
varying vec3 world_normal;
varying flat int block_id;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float hash2(vec2 p) {
	return hash3(vec3(p, 3.7));
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1, 0)), f.x),
			mix(hash2(i + vec2(0, 1)), hash2(i + vec2(1, 1)), f.x), f.y);
}

float fbm2(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		s += noise2(p) * a;
		p *= 2.03;
		a *= 0.5;
	}
	return s;
}

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

float cobble_edge(vec2 p, out vec2 stone_id) {
	vec2 g = floor(p);
	float d1 = 9.0;
	float d2 = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = g + vec2(float(x), float(y));
			vec2 point = c + vec2(hash2(c), hash2(c + 9.1)) * 0.8 + 0.1;
			float d = length(p - point);
			if (d < d1) { d2 = d1; d1 = d; stone_id = c; }
			else if (d < d2) { d2 = d; }
		}
	}
	return d2 - d1;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (lod_near_radius > 0.0) { VERTEX.y -= 0.08; }
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	block_id = int(floor(UV.x * atlas_width * 0.5 + 0.25));
}

vec3 pal(int row) {
	return srgb_to_linear(texelFetch(palette, ivec2(block_id, row), 0).rgb);
}

void fragment() {
	float section_rim = 1.0;
	if (!IN_SHADOW_PASS && roof_cut_enabled) section_rim = cut_roof(world_pos, FRAGCOORD.xy, -VERTEX.z);
	if (lod_near_radius > 0.0) {
		float cover = smoothstep(lod_near_radius * 0.62, lod_near_radius * 0.86, length(world_pos.xz - lod_origin));
		if (hash3(floor(world_pos * 4.0)) >= cover) { discard; }
	}
	vec4 info = texelFetch(palette, ivec2(block_id, 5), 0);
	int style = int(info.r * 255.0 + 0.5);
	float emission = info.g * 8.0;
	vec3 ca = pal(0);
	vec3 cb = pal(1);
	vec3 cc = pal(2);
	vec3 cd = pal(3);
	vec3 ce = pal(4);

	vec3 n = world_normal;
	vec3 an = abs(n);
	bool top = n.y > 0.5;
	bool side = an.y < 0.5;
	// The voxel this pixel belongs to, and where in it (0..1 on the face).
	vec3 cell = floor(world_pos / voxel - n * 0.5);
	vec3 f = world_pos / voxel - cell;
	vec2 uv = top || n.y < -0.5 ? f.xz : (an.x > 0.5 ? f.zy : f.xy);
	vec2 face_world = top || n.y < -0.5 ? world_pos.xz : (an.x > 0.5 ? world_pos.zy : world_pos.xy);
	float rim;
	vec3 bn = voxel_bevel_normal(n, f, COLOR.a, bevel_radius, length(fwidth(world_pos)) / voxel, rim);
	float r = hash3(cell);
	float r2 = hash3(cell + 17.31);
	// Two texels per voxel side for a little grain.
	vec2 sub = floor(uv * 2.0);
	float rs = hash3(cell * 2.0 + vec3(sub, 0.5));
	float patch = fbm2(world_pos.xz * 0.11);

	vec3 col = ca;
	float glow = 0.0;

	if (style == SPECKLE) {
		col = r < 0.5 ? ca : (r < 0.86 ? cb : cc);
		if (r2 < 0.03) col = cd;
	} else if (style == GRASS || style == MOSS || style == SNOW || style == LEAVES) {
		// Patches of lighter and darker grass, a flower voxel now and then.
		float p = r * 0.6 + patch * 0.8;
		vec3 surface = p < 0.62 ? ca : (p < 0.92 ? cb : cc);
		if (style == SNOW) {
			surface = mix(ca, cb, step(0.6, fbm2(world_pos.xz * 0.7) + r * 0.2));
			if (r2 < 0.02) { surface = cd; glow = 0.5; }
		} else if ((style == GRASS || style == LEAVES) && r2 < 0.02) {
			surface = cd;
		} else if (style == MOSS && r2 < 0.02) {
			surface = cd;
			glow = 1.0;
		}
		if (top || style == LEAVES) {
			col = surface;
		} else if (side) {
			// Grass hangs a ragged fringe over the side of its voxel.
			float fringe = 0.45 + hash2(vec2(cell.x + cell.z * 7.0, floor(uv.x * 2.0))) * 0.45;
			col = uv.y > 1.0 - fringe ? surface : ce;
			if (uv.y <= 1.0 - fringe) glow = 0.0;
		} else {
			col = ce;
			glow = 0.0;
		}
	} else if (style == SAND) {
		col = rs < 0.5 ? ca : cb;
		float ripple = sin((world_pos.x * 0.9 + world_pos.z * 0.5) * 3.0 + fbm2(world_pos.xz * 0.3) * 6.0);
		if (top && ripple > 0.75) col = mix(col, cc, 0.6);
		if (r2 < 0.01) col = cd;
	} else if (style == COBBLE) {
		vec2 stone;
		float e = cobble_edge(face_world * 2.6, stone);
		float s = hash2(stone);
		col = s < 0.45 ? ca : (s < 0.85 ? cb : ce);
		if (e < 0.1) col = cc;
		col *= 0.92 + 0.16 * hash2(stone + 3.3);
	} else if (style == CRACKED) {
		col = r < 0.6 ? ca : cb;
		float crack = abs(fbm2(world_pos.xz * 0.9) - 0.5);
		if (patch > 0.5 && crack < 0.03) col = cc;
		if (patch > 0.55 && crack < 0.012) { col = cd; glow = 1.0; }
	} else if (style == LAVA) {
		vec2 q = world_pos.xz;
		float flow = fbm2(q * 0.45 + vec2(TIME * 0.05, TIME * 0.03));
		float crust = fbm2(q * 0.9 - TIME * 0.015);
		col = mix(cb, cc, smoothstep(0.4, 0.8, flow));
		glow = 1.0 + 0.3 * sin(TIME * 2.0 + flow * 12.0);
		if (crust > 0.62) { col = ca; glow = 0.12; }
	} else if (style == TILES) {
		vec2 tile = floor(face_world * 2.0);
		col = hash2(tile) < 0.5 ? ca : cb;
		vec2 g = fract(face_world * 2.0);
		if (g.x < 0.08 || g.y < 0.08) col = cc;
		if (r2 < 0.04) col = ce;
	} else if (style == BRICK) {
		if (side) {
			float row = floor(world_pos.y * 4.0);
			float shift = mod(row, 2.0) * 0.25;
			float along = an.x > 0.5 ? world_pos.z : world_pos.x;
			float brick = floor((along + shift) * 2.0);
			col = hash2(vec2(row, brick)) < 0.5 ? ca : cb;
			if (fract(world_pos.y * 4.0) < 0.12 || fract((along + shift) * 2.0) < 0.06) col = cc;
		} else {
			col = r < 0.5 ? ca : cb;
		}
	} else if (style == CRYSTAL) {
		float band = floor(fbm2(world_pos.xz * 2.0 + world_pos.y) * 4.0) / 3.0;
		col = mix(ca, cb, band);
		glow = 0.8 + band * 0.4;
		if (r2 < 0.06) { col = cc; glow = 1.6; }
	} else if (style == ICE) {
		col = r < 0.5 ? ca : cb;
		if (fract((world_pos.x + world_pos.z) * 1.3 + world_pos.y * 0.7) < 0.06) col = cc;
	} else if (style == STRATA) {
		// Layered rock: bands a few voxels thick that wander a little.
		float y = world_pos.y + fbm2(world_pos.xz * 0.08) * 2.5;
		float band = hash2(vec2(floor(y * 1.3), 4.1));
		col = band < 0.4 ? ca : (band < 0.8 ? cb : cc);
		col *= 0.93 + 0.14 * r;
		if (r2 < 0.025) col = cd;
		if (top && patch + r * 0.3 > 0.72) col = ce;  // moss settles on ledges
	} else if (style == VEIN) {
		col = r < 0.5 ? ca : (r < 0.85 ? cb : cc);
		// Thin glowing lines where a 3D pattern crosses its middle: veins that
		// run across faces and around corners.
		vec3 q = world_pos * 0.7;
		float v1 = abs(fbm2(q.xz + q.y * 0.6) - 0.5);
		float v2 = abs(fbm2(q.zy * 1.3 + 7.1) - 0.5);
		if (v1 < 0.022) { col = cd; glow = 1.0; }
		else if (v2 < 0.016) { col = ce; glow = 0.8; }
		else if (r2 < 0.02) { col = cd; glow = 0.6; }
	} else if (style == PANES) {
		vec2 g = face_world * 2.0;
		vec2 pane = floor(g + vec2(0.0, floor(g.x) * 0.5));
		vec2 inside = fract(g + vec2(0.0, floor(g.x) * 0.5));
		float h4 = hash2(pane);
		col = h4 < 0.3 ? ca : (h4 < 0.6 ? cb : (h4 < 0.85 ? cc : cd));
		glow = 0.55 + 0.45 * hash2(pane + 2.7);
		if (inside.x < 0.09 || inside.y < 0.09 || !side) { col = ce; glow = 0.0; }
	} else if (style == PLANKS) {
		float along = an.x > 0.5 ? world_pos.z : world_pos.x;
		float across = an.x > 0.5 ? world_pos.x : world_pos.z;
		if (top) {
			// Boards run along x; a seam every voxel across them.
			float board = floor(world_pos.z * 4.0);
			col = hash2(vec2(board, floor(world_pos.x * 0.7 + board * 0.37))) < 0.5 ? ca : cb;
			if (fract(world_pos.z * 4.0) < 0.1) col = cc;
			if (fract(world_pos.x * 0.7 + board * 0.37) < 0.03) col = cc;
		} else {
			col = r < 0.5 ? ca : cb;
			if (fract(world_pos.y * 4.0) < 0.1) col = cc;
		}
	}

	// Per-voxel brightness and warmth, like the VOX models.
	float h = r2 - 0.5;
	float warm = hash3(cell + 5.1) - 0.5;
	col *= 1.0 + h * 2.0 * jitter;
	col *= vec3(1.0 + warm * jitter * 0.5, 1.0, 1.0 - warm * jitter * 0.5);
	vec2 to_edge = min(uv, 1.0 - uv);
	float edge = 1.0 - smoothstep(0.0, 0.12, min(to_edge.x, to_edge.y));
	edge *= 1.0 - smoothstep(0.0, 0.5, rim);  // rounded edges lose the seam outline
	float footprint = length(fwidth(face_world));
	float rough = info.b;
	vec4 tex_info = texelFetch(palette, ivec2(block_id, 6), 0);
	int layer = int(tex_info.r * 255.0 + 0.5) - 1;
	if (layer >= 0) {
		// The face in metres with "up" along t: tops run x / -z, sides along the wall and up.
		vec2 st = top || n.y < -0.5 ? vec2(world_pos.x, -world_pos.z) : (an.x > 0.5 ? vec2(world_pos.z, world_pos.y) : vec2(world_pos.x, world_pos.y));
		vec3 tang = top || n.y < -0.5 ? vec3(1.0, 0.0, 0.0) : (an.x > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0));
		vec3 bitang = top || n.y < -0.5 ? vec3(0.0, 0.0, -1.0) : vec3(0.0, 1.0, 0.0);
		vec3 tuv = vec3(vec2(st.x, -st.y) / max(tex_info.b * 16.0, 0.1), float(layer));
		vec4 t = texture(terrain_albedo, tuv);
		vec3 average = textureLod(terrain_albedo, vec3(0.5, 0.5, float(layer)), 12.0).rgb;
		float detail_l = dot(t.rgb, vec3(0.3, 0.55, 0.15)) / max(dot(average, vec3(0.3, 0.55, 0.15)), 0.03);
		// Realness 0: the palette's voxel colours carry the texture's light and shade;
		// 1: the texture's own colours (with the voxel's brightness jitter kept).
		vec3 detailed = col * mix(1.0, clamp(detail_l, 0.25, 2.2), 0.85);
		vec3 real = t.rgb * (1.0 + h * 2.0 * jitter);
		col = mix(detailed, real, tex_info.g);
		rough = mix(rough, t.a, 0.7);
		vec3 tn = texture(terrain_normal, tuv).rgb * 2.0 - 1.0;
		tn.xy *= tex_info.a * 2.0;
		vec3 wn = normalize(tang * tn.x + bitang * tn.y + bn * max(tn.z, 0.2));
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
		edge *= 0.45;  // the texture carries the detail: softer voxel seams
	} else if (bn != n) {
		NORMAL = normalize((VIEW_MATRIX * vec4(bn, 0.0)).xyz);
	}
	if (top && (style == GRASS || style == MOSS)) {
		float meadow = smoothstep(0.23, 0.64, patch);
		col *= mix(vec3(0.81, 0.92, 1.04), vec3(1.13, 1.05, 0.91), meadow);
		edge *= 0.3;
	}
	// Cut stone and boards get a narrow pale lip above recessed joints.
	// Keep the authored material maps where they already supply the grain.
	if (layer < 0 && (style == TILES || (style == BRICK && side) || (style == PLANKS && top))) {
		vec2 repeat_rate = vec2(2.0, style == TILES ? 2.0 : 4.0);
		vec2 seam_width = style == TILES ? vec2(0.08) : vec2(0.06, 0.12);
		vec2 offset = vec2(0.0);
		if (style == BRICK) offset.x = mod(floor(world_pos.y * 4.0), 2.0) * 0.5;
		if (style == PLANKS) {
			repeat_rate.x = 0.7;
			offset.x = floor(world_pos.z * 4.0) * 0.37;
			seam_width = vec2(0.03, 0.1);
		}
		vec2 pos = fract(face_world * repeat_rate + offset);
		vec2 inset = min(pos - seam_width, 1.0 - pos) / repeat_rate;
		float dist = min(inset.x, inset.y);
		float clarity = 1.0 - smoothstep(0.018, 0.095, footprint);
		float lip = 1.0 - smoothstep(0.0, 0.032, max(dist, 0.0));
		col *= 1.0 + clarity * (dist < 0.0 ? -0.25 : lip * 0.28);
		edge *= 0.2;
	}
	edge *= 1.0 - smoothstep(0.08, 0.25, footprint);
	vec3 ao = srgb_to_linear(COLOR.rgb);
	ALBEDO = col * (1.0 - edge_darkness * edge) * (1.0 + bevel_light * rim * rim) * ao * section_rim;
	EMISSION = col * glow * emission * (1.0 + gr_level);
	if (glow > 0.0 && gr_count > 0) {
		vec3 ripple = glow_ripples(world_pos);
		EMISSION += (col * 0.5 + ripple) * length(ripple) * glow * emission * 0.6;
	}
	ROUGHNESS = rough;
}
