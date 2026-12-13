// Rounded voxel edges, for blocky terrain meshed with `edge_mask_enabled`
// (engine/patches/voxel_edge_mask.patch). The mesher marks, per face, which
// of its four edges are convex: the voxel's own face across that edge shows
// too, so the edge stands out in the open. Those edges get a quarter-round
// bevel in the lighting only: the normal tilts toward the edge as a circular
// arc would, reaching 45 degrees at the edge, where the neighbouring face's
// tilt meets it, so the light rolls round the corner without a seam. Flat
// seams between voxels and inner (concave) edges stay as they were. Geometry
// and collision are untouched, so it costs a few instructions a pixel, and it
// fades out where a bevel would be under a pixel wide (no shimmer far off).
//
// Mask in COLOR.a = (mask * 8 + 4) / 255; a full alpha (an unpatched engine,
// or a mesher without the mask) means no bevels. Bits, in world axes: for a
// face along axis a, b is the first other axis and c the second (X face: Y, Z;
// Y face: X, Z; Z face: X, Y); bit 0 = -b, 1 = +b, 2 = -c, 3 = +c.

// tan of the arc's tilt at u (0 where the bevel starts, 1 at the edge).
float voxel_bevel_tilt(float u) {
	u = clamp(u, 0.0, 1.0);
	return u * 0.70710678 / sqrt(1.0 - 0.5 * u * u);
}

// n: the face's world normal (axis aligned); f: the position inside the voxel
// (0..1 on each axis); mask_alpha: COLOR.a; radius: the bevel's width on each
// face, as a fraction of a voxel; texel: voxel fraction covered by one pixel
// (length(fwidth(world_pos)) / voxel size). Returns the bent world normal;
// rim is how far into a bevel the pixel is (0 flat, 1 on the edge), for
// shaders to drop their seam outline there and add a little worn-edge light.
vec3 voxel_bevel_normal(vec3 n, vec3 f, float mask_alpha, float radius, float texel, out float rim) {
	rim = 0.0;
	if (mask_alpha > 0.5 || radius <= 0.0) return n;
	float strength = 1.0 - smoothstep(radius * 0.25, radius * 0.7, texel);
	if (strength <= 0.0) return n;
	int mask = int(mask_alpha * 255.0 / 8.0);
	if (mask == 0) return n;
	vec3 an = abs(n);
	int a = an.x > 0.5 ? 0 : (an.y > 0.5 ? 1 : 2);
	int b = a == 0 ? 1 : 0;
	int c = a == 2 ? 1 : 2;
	float fb = f[b];
	float fc = f[c];
	float tb = 0.0;
	float tc = 0.0;
	float ub0 = (mask & 1) != 0 ? 1.0 - fb / radius : 0.0;
	float ub1 = (mask & 2) != 0 ? 1.0 - (1.0 - fb) / radius : 0.0;
	float uc0 = (mask & 4) != 0 ? 1.0 - fc / radius : 0.0;
	float uc1 = (mask & 8) != 0 ? 1.0 - (1.0 - fc) / radius : 0.0;
	tb = voxel_bevel_tilt(ub1) - voxel_bevel_tilt(ub0);
	tc = voxel_bevel_tilt(uc1) - voxel_bevel_tilt(uc0);
	rim = clamp(max(max(ub0, ub1), max(uc0, uc1)), 0.0, 1.0) * strength;
	vec3 bent = n;
	bent[b] += tb * strength;
	bent[c] += tc * strength;
	return normalize(bent);
}
