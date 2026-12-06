// Shared drawing for the boss warning shaders: noise, soft bands, procedural
// rune glyphs and magic-circle sigils (hazard_ground, hazard_sigil).

float hz_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float hz_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hz_hash(i), hz_hash(i + vec2(1.0, 0.0)), u.x), mix(hz_hash(i + vec2(0.0, 1.0)), hz_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float hz_fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * hz_noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

float hz_band(float x, float a, float b, float soft) {
	return smoothstep(a - soft, a, x) * (1.0 - smoothstep(b, b + soft, x));
}

float hz_line(vec2 p, vec2 a, vec2 b, float w) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return 1.0 - smoothstep(w * 0.6, w, length(pa - ba * h));
}

// One rune in a cell (uv 0..1): a few strokes picked by the seed.
float hz_rune(vec2 uv, float seed) {
	if (uv.x < 0.12 || uv.x > 0.88 || uv.y < 0.08 || uv.y > 0.92) return 0.0;
	float w = 0.09;
	float bits = floor(hz_hash(vec2(seed, 7.3)) * 128.0);
	float g = 0.0;
	if (mod(bits, 2.0) >= 1.0 || mod(floor(bits / 64.0), 2.0) < 1.0) g = max(g, hz_line(uv, vec2(0.5, 0.15), vec2(0.5, 0.85), w));
	if (mod(floor(bits / 2.0), 2.0) >= 1.0) g = max(g, hz_line(uv, vec2(0.2, 0.2), vec2(0.8, 0.2), w));
	if (mod(floor(bits / 4.0), 2.0) >= 1.0) g = max(g, hz_line(uv, vec2(0.25, 0.5), vec2(0.75, 0.5), w));
	if (mod(floor(bits / 8.0), 2.0) >= 1.0) g = max(g, hz_line(uv, vec2(0.2, 0.8), vec2(0.8, 0.8), w));
	if (mod(floor(bits / 16.0), 2.0) >= 1.0) g = max(g, hz_line(uv, vec2(0.2, 0.2), vec2(0.8, 0.8), w));
	if (mod(floor(bits / 32.0), 2.0) >= 1.0) g = max(g, hz_line(uv, vec2(0.8, 0.2), vec2(0.5, 0.55), w));
	else g = max(g, 1.0 - smoothstep(0.0, w, abs(length(uv - vec2(0.5, 0.62)) - 0.17)));
	return g;
}

// Distance (in r units) to the outline of a regular n-gon of circumradius R, turned by `turn`.
float hz_polygon(float r, float ang, float n, float R, float turn) {
	float k = 6.2831853 / n;
	float a = mod(ang + turn, k) - k * 0.5;
	return abs(r - R * cos(k * 0.5) / cos(a));
}

// A magic circle at radius-normalised r (0 centre, 1 rim), angle ang (radians).
// Returns engraved line strength; `turn` animates it.
float hz_sigil(float r, float ang, float turn, float px) {
	float lines = 0.0;
	float w = px * 1.4;
	// Rings framing the rune band and the inner circle.
	lines = max(lines, hz_band(r, 0.93 - w, 0.93, w));
	lines = max(lines, hz_band(r, 0.79 - w, 0.79, w));
	lines = max(lines, hz_band(r, 0.6 - w, 0.6, w) * 0.8);
	lines = max(lines, hz_band(r, 0.16 - w, 0.16, w));
	// The rune band, turning slowly.
	float cells = 22.0;
	float a = (ang + turn) / 6.2831853 * cells;
	float cell = floor(a);
	vec2 uv = vec2(fract(a), (r - 0.8) / 0.12);
	if (uv.y > 0.0 && uv.y < 1.0) lines = max(lines, hz_rune(uv, cell + 3.0) * 0.95);
	// A hexagram turning the other way, inside the inner ring.
	lines = max(lines, (1.0 - smoothstep(0.0, w * 1.6, hz_polygon(r, ang, 3.0, 0.6, -turn * 1.6))) * 0.85);
	lines = max(lines, (1.0 - smoothstep(0.0, w * 1.6, hz_polygon(r, ang, 3.0, 0.6, -turn * 1.6 + 3.14159 / 3.0))) * 0.85);
	// Small marks on the hexagram's inner circle.
	float ticks = step(0.8, fract((ang - turn) / 6.2831853 * 12.0)) * hz_band(r, 0.3, 0.36, w);
	lines = max(lines, ticks * 0.7);
	return clamp(lines, 0.0, 1.0);
}
