shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Boss ground warnings and burning ground (HazardLook). One look per meaning:
// style 0 blast circle: rim + inward ticks, a charge ring sweeps out to the rim.
// style 1 beam lane: glowing edges, chevrons and a fill running the way it fires.
// style 2 lingering ground: churning glow, stay out.
// style 3 marker: information only, no damage (the boss lands here): a calm,
//         whitened dashed ring with arrows pointing in, nothing darkened.
// style 4 alarm lane: the whole lane pulses (Morgrave's floor).
// Values above 1 bloom (the realm's glow threshold is 1.3).

uniform vec4 tint : source_color = vec4(1.0, 0.3, 0.2, 1.0);
uniform int shape = 0;          // 0 circle, 1 lane
uniform int style = 0;
uniform float radius = 3.0;     // circle radius, metres
uniform vec2 lane_size = vec2(2.0, 10.0);  // lane width, length (metres)
uniform float progress = 0.0;   // warning 0..1
uniform float fired = 0.0;      // lane: 1 while the beam is on
uniform float fade = 1.0;
uniform float lingers = 0.0;    // 1: this blast leaves burning ground

varying vec2 local;

void vertex() {
	local = VERTEX.xz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

float band(float x, float a, float b, float soft) {
	return smoothstep(a - soft, a, x) * (1.0 - smoothstep(b, b + soft, x));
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
		float ang = atan(local.y, local.x) / 6.2831853;
		float rim_w = clamp(0.2 / radius, 0.012, 0.1);
		float rim = band(r, 1.0 - rim_w, 1.0, rim_w * 0.6);
		float inside = 1.0 - smoothstep(0.97, 1.0, r);
		if (style == 3) {
			vec3 calm = mix(c, vec3(1.0), 0.45);
			float dash = step(0.45, fract(ang * 28.0 + t * 0.5));
			// Four arrowheads closing in on the spot.
			float a4 = fract(ang * 4.0 + 0.125) - 0.5;
			float tip = 0.62 + 0.06 * sin(t * 5.0);
			float arrow = band(r, tip, tip + 0.16, 0.02) * step(abs(a4) * 6.0, (r - tip) * 6.0 + 0.05);
			float dot_ = 1.0 - smoothstep(0.08, 0.12, r);
			light = calm * (rim * dash * 1.5 + arrow * 1.2 + dot_ * 0.9);
			shade = 0.0;
		} else if (style == 2) {
			float n = fbm(local * 0.8 + vec2(t * 0.35, -t * 0.25));
			float n2 = fbm(local * 2.1 - vec2(t * 0.6, t * 0.45));
			float heat = smoothstep(0.38, 0.78, n * 0.55 + n2 * 0.55);
			float body = 1.0 - smoothstep(0.75, 1.0, r);
			light = c * (0.35 * body + heat * body * 1.9 + rim * 1.4) + vec3(1.0, 0.9, 0.7) * pow(heat, 5.0) * body * 1.2;
			shade = 0.45 * inside;
		} else {
			float urgency = smoothstep(0.6, 1.0, progress);
			float pulse = 0.5 + 0.5 * sin(t * (7.0 + 20.0 * urgency));
			float stripes = step(0.55, fract((local.x + local.y) / 0.85 - t * 0.6));
			float filled = (1.0 - smoothstep(progress - 0.015, progress + 0.015, r)) * step(0.01, progress);
			float front = band(r, progress - 0.05, progress, 0.03) * step(0.01, progress);
			float tick_zone = band(r, 1.0 - rim_w * 4.5, 1.0 - rim_w * 1.4, rim_w * 0.5);
			float tick = step(0.7, fract(ang * 18.0 + t * 0.15)) * tick_zone;
			float embers = lingers * step(0.965, hash(floor(local * 2.5) + floor(t * 4.0))) * inside;
			light = c * (inside * 0.05 * stripes + filled * (0.22 + 0.4 * urgency * pulse) + front * 2.6
					+ rim * (1.5 + 1.2 * urgency * pulse) + tick * 1.1 + embers * 1.6);
			shade = inside * (0.28 + 0.2 * filled);
		}
	} else {
		float hw = lane_size.x * 0.5;
		float across = abs(local.x) / hw;
		float along = 0.5 - local.y / lane_size.y;  // 0 at the back, 1 at the front (the node looks along -Z)
		if (across > 1.03 || along < -0.01 || along > 1.01) discard;
		float edge_w = clamp(0.16 / hw, 0.03, 0.3);
		float edge = band(across, 1.0 - edge_w, 1.0, edge_w * 0.5);
		float ends = band(along, 0.0, 0.006, 0.004) + band(along, 0.994, 1.0, 0.004);
		if (fired < 0.5) {
			float urgency = smoothstep(0.6, 1.0, progress);
			// The alarm keeps the steady beat its warning sound is played to.
			float pulse = 0.5 + 0.5 * sin(t * (style == 4 ? 14.0 : 7.0 + 20.0 * urgency));
			float m = along * lane_size.y;
			float chev = fract((m + abs(local.x) * 0.9) / 1.7 - t * 1.6);
			float chevron = band(chev, 0.0, 0.16, 0.05) * (1.0 - smoothstep(0.55, 0.8, across));
			float filled = 1.0 - smoothstep(progress - 0.01, progress + 0.01, along);
			if (style == 4) { filled = 1.0; chevron *= 0.5; }
			light = c * (edge * (1.5 + 1.0 * urgency * pulse) + ends * 1.2 + chevron * (0.7 + 0.8 * urgency)
					+ filled * (0.2 + (style == 4 ? 0.7 : 0.35) * pulse * max(urgency, float(style == 4))));
			shade = 0.3 + 0.15 * filled;
		} else {
			float n = noise(vec2(local.x * 2.5, local.y * 0.5 + t * 9.0));
			float core = 1.0 - smoothstep(0.0, 0.75, across);
			light = c * (0.7 * core + 1.4 * edge + n * 0.6 * core) + vec3(1.0) * core * core * 0.6;
			shade = 0.5;
		}
	}
	float lum = max(light.r, max(light.g, light.b));
	ALBEDO = light * fade;
	ALPHA = clamp(shade + lum, 0.0, 1.0) * fade;
}
