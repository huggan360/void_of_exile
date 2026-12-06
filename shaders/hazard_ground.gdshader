shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Boss ground warnings and burning ground (HazardLook). One look per meaning:
// style 0 blast circle (damage): a magic circle; its engraved runes and
//         hexagram ignite as the charge sweeps out, and it fires at the rim.
//         Embers flicker inside when the ground will keep burning after.
// style 1 beam lane (damage): rune bands along the edges, arrows and a fill
//         running the way it fires; once fired the floor under it is scorched.
// style 2 burning ground (damage): churning glow, stay out.
// style 3 marker: information only, no damage (the boss lands here): a calm,
//         whitened dashed ring with arrows pointing in, nothing darkened.
// style 4 alarm lane (damage): the whole lane pulses (Morgrave's floor).
// Values above 1 bloom (the realm's glow threshold is 1.3).
#include "res://shaders/hazard_runes.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0, 0.3, 0.2, 1.0);
uniform int shape = 0;          // 0 circle, 1 lane
uniform int style = 0;
uniform float radius = 3.0;     // circle radius, metres
uniform vec2 lane_size = vec2(2.0, 10.0);  // lane width, length (metres)
uniform float progress = 0.0;   // warning 0..1
uniform float fired = 0.0;      // lane: 1 while the beam is on
uniform float flash = 0.0;      // a blast circle flaring as it goes off
uniform float fade = 1.0;
uniform float lingers = 0.0;    // 1: this blast leaves burning ground
uniform float spin = 1.0;       // turning direction of the circle's runes

varying vec2 local;

void vertex() {
	local = VERTEX.xz;
}

void fragment() {
	vec3 c = tint.rgb;
	float t = TIME;
	vec3 light = vec3(0.0);
	float shade = 0.0;  // how much the floor underneath is darkened

	if (shape == 0) {
		float d = length(local);
		float r = d / radius;
		if (r > 1.03) discard;
		float ang = atan(local.y, local.x);
		float rim_w = clamp(0.2 / radius, 0.012, 0.1);
		float rim = hz_band(r, 1.0 - rim_w, 1.0, rim_w * 0.6);
		float inside = 1.0 - smoothstep(0.97, 1.0, r);
		if (style == 3) {
			vec3 calm = mix(c, vec3(1.0), 0.45);
			float dash = step(0.45, fract(ang / 6.2831853 * 28.0 + t * 0.5));
			float a4 = fract(ang / 6.2831853 * 4.0 + 0.125) - 0.5;
			float tip = 0.62 + 0.06 * sin(t * 5.0);
			float arrow = hz_band(r, tip, tip + 0.16, 0.02) * step(abs(a4) * 6.0, (r - tip) * 6.0 + 0.05);
			float dot_ = 1.0 - smoothstep(0.08, 0.12, r);
			light = calm * (rim * dash * 1.5 + arrow * 1.2 + dot_ * 0.9);
			shade = 0.0;
		} else if (style == 2) {
			// A swirling pool of fire: warped noise flows, the edge licks outwards.
			vec2 p = local / max(radius, 0.5) * 2.2;
			float swirl = t * 0.25;
			p = mat2(vec2(cos(swirl), -sin(swirl)), vec2(sin(swirl), cos(swirl))) * p;
			vec2 q = vec2(hz_fbm(p + vec2(0.0, t * 0.4)), hz_fbm(p + vec2(5.2, 1.3) - vec2(t * 0.3, 0.0)));
			float n = hz_fbm(p + 2.2 * q + vec2(t * 0.15, -t * 0.2));
			float heat = smoothstep(0.25, 0.85, n);
			float tongue = 0.86 + 0.1 * hz_fbm(vec2(ang * 2.2 + t * 0.8, t * 1.3));
			float body = 1.0 - smoothstep(tongue - 0.18, tongue, r);
			float flame_edge = hz_band(r, tongue - 0.1, tongue, 0.08);
			vec3 deep = c * 0.35;
			vec3 hot = mix(c * 1.8, vec3(1.0, 0.92, 0.75) * 2.2, smoothstep(0.65, 1.0, heat));
			// Round embers drifting over it.
			vec2 cell = floor(local * 1.6 + vec2(0.0, t * 0.6));
			vec2 off = vec2(hz_hash(cell), hz_hash(cell + 9.1)) * 0.6 + 0.2;
			float ember = (1.0 - smoothstep(0.03, 0.09, length(fract(local * 1.6 + vec2(0.0, t * 0.6)) - off)))
					* step(0.75, hz_hash(cell + 3.7)) * body;
			light = (mix(deep, hot, heat) * body + c * flame_edge * 1.6) + vec3(1.0, 0.85, 0.6) * ember * 2.0;
			shade = 0.5 * body;
		} else {
			float urgency = smoothstep(0.6, 1.0, progress);
			float pulse = 0.5 + 0.5 * sin(t * (7.0 + 20.0 * urgency));
			float px = clamp(0.045 / radius, 0.005, 0.03);
			float sigil = hz_sigil(r, ang, t * 0.3 * spin, px);
			float charged = (1.0 - smoothstep(progress - 0.02, progress + 0.02, r)) * step(0.01, progress);
			float front = hz_band(r, progress - 0.04, progress, 0.03) * step(0.01, progress);
			// Round embers blinking inside when the ground will keep burning.
			vec2 ecell = floor(local * 1.8);
			vec2 eoff = vec2(hz_hash(ecell), hz_hash(ecell + 9.1)) * 0.6 + 0.2;
			float blink = step(0.7, hz_hash(ecell + floor(t * 3.0 + hz_hash(ecell) * 3.0)));
			float embers = lingers * blink * (1.0 - smoothstep(0.04, 0.1, length(fract(local * 1.8) - eoff))) * inside;
			float lit = 0.55 + 2.4 * charged + 1.0 * urgency * pulse + 3.0 * flash;
			light = c * (sigil * lit + inside * (0.05 + charged * (0.12 + 0.2 * urgency * pulse)) + front * 2.2
					+ rim * (1.6 + 1.2 * urgency * pulse + 2.0 * flash) + embers * 1.6)
					+ vec3(1.0) * sigil * (charged * 0.35 + flash * 1.5);
			shade = inside * (0.3 + 0.15 * charged);
		}
	} else {
		float hw = lane_size.x * 0.5;
		float across = abs(local.x) / hw;
		float along = 0.5 - local.y / lane_size.y;  // 0 at the back, 1 at the front (the node looks along -Z)
		if (across > 1.03 || along < -0.01 || along > 1.01) discard;
		float m = along * lane_size.y;
		float edge_w = clamp(0.12 / hw, 0.02, 0.25);
		float edge = hz_band(across, 1.0 - edge_w, 1.0, edge_w * 0.5);
		float ends = hz_band(along, 0.0, 0.006, 0.004) + hz_band(along, 0.994, 1.0, 0.004);
		// Rune bands just inside both edges, drifting the way it fires.
		float rune_w = min(0.42 * hw, 0.6);
		float in_band = (hw - abs(local.x) - edge_w * hw * 1.6) / rune_w;
		float cell_len = rune_w * 0.85;
		float cell_pos = m / cell_len - t * 1.2;
		float runes = (in_band > 0.0 && in_band < 1.0) ? hz_rune(vec2(fract(cell_pos), in_band), floor(cell_pos) + sign(local.x) * 31.0) : 0.0;
		float inner_line = hz_band(in_band, 1.0, 1.08, 0.04) * step(0.3, rune_w);
		if (fired < 0.5) {
			float urgency = smoothstep(0.6, 1.0, progress);
			// The alarm keeps the steady beat its warning sound is played to.
			float pulse = 0.5 + 0.5 * sin(t * (style == 4 ? 14.0 : 7.0 + 20.0 * urgency));
			float centre_w = max(0.2, hw - rune_w - edge_w * hw * 2.0);
			float chev = fract((m + abs(local.x) * 0.9) / 1.7 - t * 1.6);
			float chevron = hz_band(chev, 0.0, 0.14, 0.04) * (1.0 - smoothstep(centre_w * 0.85, centre_w, abs(local.x)));
			float filled = 1.0 - smoothstep(progress - 0.01, progress + 0.01, along);
			if (style == 4) { filled = 1.0; chevron *= 0.5; }
			float lit = 0.6 + 2.0 * filled * (style == 4 ? 0.4 : 1.0) + urgency * pulse;
			light = c * (edge * (1.5 + 1.0 * urgency * pulse) + ends * 1.2 + (runes + inner_line) * lit + chevron * (0.7 + 0.8 * urgency)
					+ filled * (0.15 + (style == 4 ? 0.7 : 0.3) * pulse * max(urgency, float(style == 4))));
			shade = 0.3 + 0.15 * filled;
		} else {
			float n = hz_noise(vec2(local.x * 2.5, local.y * 0.5 + t * 9.0));
			float core = 1.0 - smoothstep(0.0, 0.75, across);
			light = c * (0.7 * core + 1.4 * edge + n * 0.6 * core + runes * 1.6) + vec3(1.0) * core * core * 0.6;
			shade = 0.5;
		}
	}
	float lum = max(light.r, max(light.g, light.b));
	ALBEDO = light * fade;
	ALPHA = clamp(shade + lum, 0.0, 1.0) * fade;
}
