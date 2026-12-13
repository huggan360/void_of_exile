shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// A ball of magic energy (MagicOrb: wand shots, spell bolts, enemy magic),
// after the energy-ball concept art: a bright rim, energy swirling inside,
// a star-bright core, and a look per element.
// element: 0 arcane swirl, 1 frost crystal, 2 storm lightning, 3 void (dark
// heart, burning rim), 4 holy (rays from the core), 5 nature (curling vines),
// 6 venom (bubbling), 7 blood (pulsing veins).
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 color_a : source_color = vec3(0.4, 0.7, 1.0);
uniform vec3 color_b : source_color = vec3(0.85, 0.95, 1.0);
uniform int element = 0;
uniform float intensity = 1.0;
uniform float seed = 0.0;

varying vec3 obj;

void vertex() {
	obj = normalize(VERTEX);
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.0);
	float core = pow(facing, 7.0);
	float t = TIME * 1.6 + seed;
	vec3 p = obj * 2.0 + vec3(seed);
	vec3 warp = vec3(fx_fbm3(p + vec3(0.0, t * 0.6, 0.0)), fx_fbm3(p + vec3(4.1, -t * 0.5, 2.3)), fx_fbm3(p + vec3(-t * 0.4, 1.7, 6.1))) - 0.5;
	float swirl = fx_fbm3(p * 1.4 + warp * 2.6 + vec3(0.0, -t, 0.0));
	float inner = 0.0;
	vec3 tint = color_a;
	if (element == 1) {
		inner = 1.0 - smoothstep(0.0, 0.05, abs(fx_noise3(p * 3.0) - 0.5));
	} else if (element == 2) {
		float jump = floor(TIME * 12.0 + seed);
		inner = (1.0 - smoothstep(0.0, 0.03, abs(fx_noise3(p * 2.4 + warp * 3.0 + vec3(jump * 0.3)) - 0.5))) * 2.0;
	} else if (element == 3) {
		inner = smoothstep(0.55, 0.9, swirl);
		core = 0.0;
		tint = color_a * 0.25;
	} else if (element == 4) {
		float a = atan(obj.y, obj.x);
		inner = pow(max(0.0, sin(a * 8.0 + t * 0.5)), 12.0) * facing * 1.5;
	} else if (element == 5) {
		inner = 1.0 - smoothstep(0.0, 0.04, abs(fx_noise3(p * 1.6 + warp * 3.0) - 0.5));
	} else if (element == 6) {
		vec3 c = fract(p * 3.0 + vec3(0.0, -t * 0.4, 0.0)) - 0.5;
		inner = 1.0 - smoothstep(0.0, 0.05, abs(length(c) - 0.3 * fract(t * 0.3 + fx_hash3(floor(p * 3.0)))));
	} else if (element == 7) {
		inner = (1.0 - smoothstep(0.0, 0.05, abs(fx_noise3(p * 2.0 + warp) - 0.5))) * (0.6 + 0.4 * sin(TIME * 8.0));
	} else {
		inner = smoothstep(0.5, 0.85, swirl);
	}
	vec3 col = tint * (0.35 + swirl * 0.7) * (0.4 + rim)
			+ color_b * inner * 1.8
			+ color_b * rim * 2.2
			+ mix(color_b, vec3(1.0), 0.7) * core * 3.5;
	if (element == 3) col += color_a * pow(rim, 3.0) * 3.0;
	ALBEDO = col * intensity;
	// Premultiplied with no alpha: adds light exactly like blend_add, but leaves the
	// target's alpha alone, so glows stay see-through in transparent previews
	// (CharacterAvatar) instead of turning into dark squares.
	ALPHA = 0.0;
}
