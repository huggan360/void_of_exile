shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A beam of magic fire (MagicBeam) on an open tube along local +Y (the node
// is scaled so the tube runs from the caster to the target). It bursts out of
// the caster's hand, flows forward in domain-warped tongues, is white-hot down
// the middle, and frays into licking flames at the far end, with no ball at
// either end. Every colour works: the spell's colour sets the fire's palette.
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 edge_color : source_color = vec3(0.85, 0.1, 0.02);
uniform vec3 fire_color : source_color = vec3(1.0, 0.42, 0.06);
uniform vec3 core_color : source_color = vec3(1.0, 0.85, 0.42);
uniform float beam_length = 9.0;  // metres
uniform float open = 1.0;         // 0..1 of the length shown (the beam shoots out)
uniform float intensity = 1.0;
uniform float flow = 7.0;         // metres per second the flames run forward
uniform float wobble = 0.35;      // how much the silhouette licks in and out

varying float metres;
varying vec2 round_xy;  // the point's place round the tube (seamless noise)

void vertex() {
	metres = (VERTEX.y + 0.5) * beam_length;
	vec2 dir = normalize(VERTEX.xz + vec2(0.00001));
	round_xy = dir;
	// Thin at the hand, a flared burst just out of it, then the steady beam.
	float prof = mix(0.28, 1.0, smoothstep(0.0, 0.4, metres));
	prof *= 1.0 + 0.25 * exp(-pow((metres - 0.8) / 0.5, 2.0));
	// Flames lick in and out as they run forward.
	float lick = fx_noise3(vec3(dir * 1.7, metres * 1.3 - TIME * flow * 0.9));
	prof *= 1.0 - wobble * 0.5 + wobble * lick;
	// The far end thins as it frays.
	prof *= mix(1.0, 0.55, smoothstep(beam_length - 1.4, beam_length, metres));
	VERTEX.xz = dir * prof;
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), VIEW));
	vec3 p = vec3(round_xy * 1.6, metres * 0.9 - TIME * flow * 0.6);
	float warp = fx_fbm3(p * 1.1 + vec3(0.0, 0.0, TIME * 0.7));
	float w = fx_fbm3(p + vec3(warp * 1.6, warp * 1.1, -TIME * flow * 0.25));
	// White-hot down the middle, hotter still where it leaves the hand.
	float core = pow(facing, 2.6);
	float near_hand = 1.0 - smoothstep(0.0, 1.4, metres);
	float heat = clamp(core * 0.7 + (w - 0.4) * 1.2 + near_hand * 0.12, 0.0, 1.0);
	// Body: solid towards the middle, broken into tongues towards the rim.
	float body = smoothstep(0.3, 0.7, w * 0.9 + facing * 0.45);
	// Fray: towards the end only the strongest tongues remain.
	float fray = smoothstep(beam_length - 1.6, beam_length, metres);
	body *= smoothstep(fray * 0.75, fray * 0.75 + 0.22, w);
	// Soft where it leaves the hand, and only as far as it has shot out.
	body *= smoothstep(0.0, 0.18, metres);
	float shown = open * beam_length;
	body *= 1.0 - smoothstep(shown - 0.6, shown, metres);
	ALBEDO = fx_fire_ramp(heat, edge_color, fire_color, core_color) * intensity;
	ALPHA = clamp(body * intensity, 0.0, 1.0);
}
