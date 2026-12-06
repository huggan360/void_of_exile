// The body every shield shares (MagicShield): it is never a perfect sphere.
// It breathes with a slow wobble, dents where a shot lands and springs back,
// sends a ripple ridge across itself, and leans into a pushing wave. Raising
// it dissolves it in through flowing noise; dropping it dissolves it away.
// Needs fire_common.gdshaderinc included first.

uniform vec4 hits[8];               // xyz local direction, w age 0..1
uniform float pressure = 0.0;       // a wave pushing on it, 0..1
uniform vec3 pressure_axis = vec3(0.0, 0.0, 1.0);
uniform float wobble = 1.0;
uniform float reveal = 1.0;         // 0 gone .. 1 fully up

varying vec3 local_n;

vec3 shield_deform(vec3 v, vec3 n, float t) {
	float d = (fx_noise3(n * 1.9 + vec3(0.0, t * 0.8, t * 0.45)) - 0.5) * 0.11 * wobble
			+ (fx_noise3(n * 4.6 - vec3(t * 1.4, 0.0, t)) - 0.5) * 0.03 * wobble;
	for (int i = 0; i < 8; i++) {
		vec4 h = hits[i];
		if (h.w <= 0.0 || h.w >= 1.0) continue;
		float chord = length(n - normalize(h.xyz));
		float age = h.w;
		// A dent that overshoots and wobbles back, and a ridge racing outwards.
		d -= 0.3 * exp(-chord * chord * 11.0) * (1.0 - age) * cos(age * 15.0);
		float lead = chord - age * 1.7;
		d += 0.07 * exp(-lead * lead * 60.0) * (1.0 - age) * (1.0 - age);
	}
	float facing_wave = max(dot(-pressure_axis, n), 0.0);
	return v + n * clamp(d, -0.32, 0.12) + pressure_axis * pressure * facing_wave * facing_wave * 0.25;
}

// Light from impacts: a flare where each lands and two ripples racing out.
float shield_hits(vec3 n) {
	float glow = 0.0;
	for (int i = 0; i < 8; i++) {
		vec4 h = hits[i];
		if (h.w <= 0.0 || h.w >= 1.0) continue;
		float chord = length(n - normalize(h.xyz));
		float age = h.w;
		float r1 = chord - age * 1.7;
		float r2 = chord - age * 1.25;
		glow += exp(-r1 * r1 * 90.0) * (1.0 - age) * 1.6 + exp(-r2 * r2 * 140.0) * (1.0 - age) * 0.7
				+ exp(-chord * chord * 18.0) * pow(1.0 - age, 3.0) * 2.6;
	}
	return glow;
}

// How much of the skin shows while it dissolves in or out (1 = all).
float shield_shown(vec3 n, float t) {
	float grain = fx_fbm3(n * 3.0 + vec3(0.0, -t * 0.6, 0.0));
	return smoothstep(grain - 0.05, grain + 0.05, reveal * 1.1 - 0.05);
}

// A bright edge on the dissolving front.
float shield_front(vec3 n, float t) {
	if (reveal >= 0.999 || reveal <= 0.001) return 0.0;
	float grain = fx_fbm3(n * 3.0 + vec3(0.0, -t * 0.6, 0.0));
	return 1.0 - smoothstep(0.0, 0.06, abs(grain - (reveal * 1.1 - 0.05)));
}
