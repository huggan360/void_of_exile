shader_type spatial;
// Vertex-colored voxel models (characters, obstacles, props). Each voxel gets
// a slight random brightness/warmth shift so surfaces look hand-painted and
// alive instead of flat. With glow_strength > 0 the colors also emit light.

uniform float jitter = 0.07;
uniform float glow_strength = 0.0;
// Player bodies mask rear cloth in vertex alpha. Other meshes leave this at zero.
uniform float garment_swing = 0.0;
instance uniform float glow_boost = 0.0;  // extra glow on one model (a boss about to burst)
instance uniform float garment_glow = 0.0;  // Artifact cloth's existing vertex mask

#include "res://shaders/include/roof_cut.gdshaderinc"
varying vec3 section_world_pos;
varying vec3 local_pos;
varying vec3 local_normal;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

// Per-instance detail bands for big batches (PlanetFlora): an instance whose
// root is outside [lod_band.x, lod_band.y) metres from lod_eye (the player's
// camera, also for its shadows) collapses to nothing, so one batch can hold
// the full model near the crew and its coarse copy further out.
global uniform vec3 lod_eye;
instance uniform vec2 lod_band = vec2(-1.0, 1e9);
instance uniform float lod_blend = 0.0;
instance uniform float lod_end_blend = 0.0;
varying float lod_distance;

void vertex() {
	section_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local_pos = VERTEX;
	local_normal = NORMAL;
	if (garment_swing > 0.0 && COLOR.a > 0.5 && VERTEX.y < 5.5) {
		VERTEX.z += (5.5 - VERTEX.y) * garment_swing;
		NORMAL = normalize(vec3(NORMAL.x, NORMAL.y + garment_swing * NORMAL.z, NORMAL.z));
	}
	if (lod_band.x >= 0.0) {
		float d = distance(MODEL_MATRIX[3].xyz, lod_eye);
		lod_distance = d;
		if (d < lod_band.x - lod_blend || d >= lod_band.y + lod_end_blend) VERTEX = vec3(0.0);
	}
}

// Overhead see-through: a soft round window around the character (GroundView
// sets see_through = screen x, y, radius in render pixels, the character's
// view depth). What stands in front of the character there dissolves with
// a fine dither toward the rim; shadows are untouched.
// Roofed worlds use the height section from roof_cut.gdshaderinc instead.
// Off for projectiles: a shot must never vanish in the window.
uniform bool see_through_cut = true;
// 1 on characters, creatures, pets and held gear (VoxModel.mark_actor): the
// window clears the world and its objects in front of you, never the living.
instance uniform float actor = 0.0;
// A colour multiplied into the palette (fellowship house walls, roofs... take the cosmetic colour; white = none).
instance uniform vec4 tint = vec4(1.0);
// 0..1: ink-black with white highlights (The Forgotten's creatures, the Ferryman).
instance uniform float ink = 0.0;
instance uniform float impact_light = 0.0;

// Interleaved gradient noise: a fine, even per-pixel dither.
float dither(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

void cut_see_through(vec2 frag, float view_depth) {
	// Right against the lens (the camera inside a tree or wall): gone.
	if (see_through.z <= 0.0) return;  // only the ground camera (Surface, Tavern) sets it
	float keep_near = smoothstep(0.35, 1.1, view_depth);
	float keep = 1.0;
	if (view_depth < see_through.w - 0.8) {
		float d = length(frag - see_through.xy);
		keep = smoothstep(see_through.z * 0.35, see_through.z, d);
		keep = max(keep, smoothstep(see_through.w - 1.4, see_through.w - 0.8, view_depth));
	}
	keep = min(keep, keep_near);
	if (keep < 1.0 && dither(frag) > keep * keep * (3.0 - 2.0 * keep)) discard;
}

void fragment() {
	if (lod_band.x >= 0.0) {
		float noise = dither(FRAGCOORD.xy);
		if (lod_blend > 0.0 && noise >= smoothstep(lod_band.x - lod_blend, lod_band.x + lod_blend, lod_distance)) discard;
		if (lod_end_blend > 0.0 && noise < smoothstep(lod_band.y - lod_end_blend, lod_band.y + lod_end_blend, lod_distance)) discard;
	}
	float section_rim = 1.0;
	if (!IN_SHADOW_PASS && see_through_cut && actor < 0.5) {
		if (roof_cut.z > 0.5) section_rim = cut_roof(section_world_pos, FRAGCOORD.xy, -VERTEX.z);
		else cut_see_through(FRAGCOORD.xy, -VERTEX.z);
	}
	// Models are built in voxel units, so flooring gives the voxel this pixel belongs to.
	vec3 voxel = floor(local_pos - local_normal * 0.5);
	float h = hash3(voxel) - 0.5;
	float warm = hash3(voxel + 11.7) - 0.5;
	vec3 color = srgb_to_linear(COLOR.rgb) * srgb_to_linear(tint.rgb);
	color *= 1.0 + h * 2.0 * jitter;
	color *= vec3(1.0 + warm * jitter * 0.6, 1.0, 1.0 - warm * jitter * 0.6);
	if (ink > 0.0) {
		float l = sqrt(dot(color, vec3(0.2126, 0.7152, 0.0722)));
		vec3 inked = mix(vec3(0.010, 0.010, 0.012), vec3(0.80, 0.82, 0.86), smoothstep(0.55, 0.78, l));
		color = mix(color, inked, ink);
	}
	ALBEDO = (glow_strength > 0.0 ? color * 0.4 : color) * section_rim;
	EMISSION = color * (glow_strength + glow_boost + garment_glow * step(0.5, COLOR.a));
	EMISSION += vec3(1.0,0.65,0.38) * (0.12 + color * 0.35) * impact_light;
	ROUGHNESS = glow_strength > 0.0 ? 0.4 : 0.85;
}
