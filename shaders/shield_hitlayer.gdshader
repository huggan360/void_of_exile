shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// How a hit lands on a Battle FX shield (MagicShield): invisible until a shot
// strikes, then the surface there dents in and springs back, the world
// behind it buckles in a ring of warped light racing outwards, and the point
// of impact flares white with two ripples following. Shares the bubble body
// (shield_body.gdshaderinc); nothing shows away from the hits.
#include "res://shaders/fire_common.gdshaderinc"
#include "res://shaders/shield_body.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec3 edge_color : source_color = vec3(0.75, 0.92, 1.0);
uniform float intensity = 1.0;

void vertex() {
	local_n = normalize(VERTEX);
	VERTEX = shield_deform(VERTEX, local_n, TIME);
}

void fragment() {
	vec3 n = local_n;
	float glow = shield_hits(n);
	// A ring of buckled light round each hit, the warp strongest on the ripple.
	float warp = 0.0;
	for (int i = 0; i < 8; i++) {
		vec4 h = hits[i];
		if (h.w <= 0.0 || h.w >= 1.0) continue;
		float chord = length(n - normalize(h.xyz));
		float lead = chord - h.w * 1.7;
		warp += exp(-lead * lead * 40.0) * (1.0 - h.w) + exp(-chord * chord * 10.0) * pow(1.0 - h.w, 2.0) * 0.6;
	}
	vec2 off = NORMAL.xy * warp * 0.06;
	vec3 behind = textureLod(screen_tex, SCREEN_UV - off, warp).rgb;
	vec3 hot = mix(edge_color, vec3(1.0), 0.45);
	ALBEDO = behind + hot * glow * 1.6;
	ALPHA = clamp(warp * 1.5 + glow, 0.0, 1.0) * intensity;
}
