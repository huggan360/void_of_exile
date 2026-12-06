shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The energy shield's skin (MagicShield), over the warp bubble: a clear,
// smooth bubble of light. A bright rim where you look across it, thin veins
// of energy flowing up and around the surface, a soft inner glow, and a
// glowing seam where it cuts into the ground.
//  - reveal 0..1: a curtain of light climbs from the ground with a bright
//    wavering front (raising the shield) and sinks away again.
//  - hits: up to 8 impacts (xyz local direction, w age 0..1): each flares
//    white where it lands and sends ripples racing across the surface.
//  - the far side shows through, dimmer.
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 cell_color : source_color = vec3(0.35, 0.65, 1.0);
uniform vec3 edge_color : source_color = vec3(0.75, 0.92, 1.0);
uniform float intensity = 1.0;
uniform float reveal = 1.0;
uniform float vein_scale = 2.6;
uniform float flicker = 1.0;      // how lively the veins run
uniform float pulse = 0.0;        // the whole skin flashes when hit
uniform vec4 hits[8];
#include "res://shaders/ward_contact.gdshaderinc"
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear;

varying vec3 local_n;

void vertex() {
	local_n = normalize(VERTEX);
	VERTEX += ward_displacement(local_n);
}

void fragment() {
	vec3 n = normalize(local_n);
	float t = TIME * (0.6 + 0.6 * flicker);
	float facing = abs(dot(NORMAL, VIEW));
	float rim = pow(1.0 - facing, 2.2);
	float body = fx_noise3(n * vein_scale + vec3(0.0, t * 0.25, 0.0));
	float latitude = n.y + n.x * 0.32 + (body - 0.5) * 0.34;
	float ribbon = sin(latitude * 8.0 + n.z * 1.4 - t * 0.8);
	float v = exp(-abs(ribbon) * 9.0) * (0.25 + 0.75 * rim);

	// The curtain of light rising from the ground, with a wavering front.
	float height = n.y * 0.5 + 0.5;
	float waver = (fx_noise3(n * 4.0 + vec3(t)) - 0.5) * 0.12;
	float level = reveal * 1.12 - 0.06;
	float shown = 1.0 - smoothstep(level - 0.02, level + 0.02, height + waver);
	float front = (1.0 - smoothstep(0.0, 0.05, abs(height + waver - level))) * step(0.01, reveal) * (1.0 - step(0.999, reveal));

	// Impacts: a white flare where each lands, ripples racing out.
	float hit_glow = 0.0;
	for (int i = 0; i < 8; i++) {
		vec4 h = hits[i];
		if (h.w <= 0.0 || h.w >= 1.0) continue;
		float d = acos(clamp(dot(n, normalize(h.xyz)), -1.0, 1.0));
		float age = h.w;
		float ripples = 0.0;
		for (int k = 0; k < 2; k++) {
			float at = age * 2.2 - float(k) * 0.25;
			ripples += exp(-pow(abs(d - at) / 0.07, 2.0)) * (1.0 - age) * (k == 0 ? 1.0 : 0.5);
		}
		float flare = (1.0 - smoothstep(0.0, 0.45, d)) * pow(1.0 - age, 3.0);
		hit_glow += ripples * 1.8 + flare * 2.5 + v * (1.0 - smoothstep(0.0, 0.8, d)) * (1.0 - age) * 1.5;
	}

	vec3 col = cell_color * (0.05 + body * 0.07 + pulse * 0.4)
			+ edge_color * v * (0.35 + 0.35 * body + pulse * 1.2)
			+ edge_color * rim * 1.5
			+ mix(edge_color, vec3(1.0), 0.5) * hit_glow
			+ vec3(1.0) * front * 0.8;
	vec2 bend = NORMAL.xy * (0.0015 + rim * 0.008 + min(hit_glow, 2.0) * 0.003);
	vec3 behind = textureLod(scene_color, clamp(SCREEN_UV - bend, vec2(0.001), vec2(0.999)), 0.0).rgb;
	ALBEDO = behind + col * intensity;
	ALPHA = shown;
}
