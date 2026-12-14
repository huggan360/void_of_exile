shader_type canvas_item;
render_mode unshaded;
// Launch cinematic sky: an infinite tunnel of star layers that the camera flies
// through. `travel` is the distance flown (drive it from code, it may run
// backwards), `speed` stretches stars into radial streaks, `flare` blooms the
// star at the screen centre that the camera dives into.
uniform float travel = 0.0;
uniform float speed = 0.0;
uniform float flare = 0.0;
uniform float fade = 1.0;
uniform vec2 aspect = vec2(1.7778, 1.0);
uniform vec3 lime = vec3(0.776, 0.961, 0.4);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 p = (UV - 0.5) * aspect;
	float r = length(p);
	vec3 col = vec3(0.0);

	// Faint nebula wisps, drifting outwards with the flight.
	vec2 q = p * (1.6 - 0.25 * sin(travel * 0.05));
	float cloud = fbm(q * 1.4 + vec2(travel * 0.02, -travel * 0.013));
	float cloud2 = fbm(q * 2.6 - vec2(travel * 0.031, travel * 0.017) + cloud);
	float wisps = smoothstep(0.45, 0.95, cloud2) * smoothstep(0.25, 0.8, cloud);
	col += wisps * mix(vec3(0.16, 0.08, 0.24), vec3(0.05, 0.16, 0.18), cloud) * 0.55;

	// Star layers at cycling depths: each grows from far (small, faint) to near.
	const int LAYERS = 7;
	for (int i = 0; i < LAYERS; i++) {
		float depth = fract(float(i) / float(LAYERS) + travel * 0.11);
		float scale = mix(22.0, 1.2, depth);
		float bright = smoothstep(0.0, 0.35, depth) * smoothstep(1.0, 0.86, depth);
		vec2 sp = p * scale + vec2(float(i) * 13.7, float(i) * 7.3);
		vec2 cell = floor(sp);
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 c = cell + vec2(float(x), float(y));
				float present = hash12(c + 3.1);
				if (present > 0.42) continue;
				vec2 star = c + hash22(c);
				vec2 d = (sp - star) / scale;
				// Streak along the radial direction of the star itself.
				vec2 sdir = normalize((star - vec2(float(i) * 13.7, float(i) * 7.3)) / scale + 0.0001);
				float along = dot(d, sdir);
				float across = dot(d, vec2(-sdir.y, sdir.x));
				float stretch = 1.0 + abs(speed) * depth * depth * 28.0;
				along /= stretch;
				float size = mix(0.0006, 0.0034, hash12(c + 9.7)) * (0.4 + depth * 1.6);
				float dist = length(vec2(along, across));
				float core = smoothstep(size, 0.0, dist);
				float halo = size * size / (dist * dist + size * size) * 0.18;
				float twinkle = 0.75 + 0.25 * sin(TIME * (1.5 + hash12(c) * 3.0) + hash12(c + 1.0) * 6.28);
				float tint = hash12(c + 21.0);
				vec3 hue = tint < 0.08 ? lime : tint < 0.3 ? vec3(0.75, 0.82, 1.0) : tint < 0.42 ? vec3(1.0, 0.86, 0.72) : vec3(0.95, 0.97, 0.93);
				col += hue * (core + halo) * bright * twinkle * (1.0 / sqrt(stretch));
			}
		}
	}

	// The star at the centre: a soft core with lime-white diffraction spikes.
	float glow = flare * (0.012 / (r * r * 90.0 + 0.012));
	float reach = 5.0 / (flare + 0.08);
	float spikes = flare * (exp(-abs(p.y) * 700.0 - abs(p.x) * reach) + exp(-abs(p.x) * 900.0 - abs(p.y) * reach * 1.4));
	col += mix(vec3(1.0), lime, 0.35) * (glow + spikes * 0.6);
	col += vec3(1.0, 0.98, 0.94) * pow(flare, 4.0) * smoothstep(0.3, 0.0, r) * 0.5;

	// Gentle vignette and the black floor of the void.
	col *= 1.0 - smoothstep(0.55, 1.25, r) * 0.55;
	col = col / (1.0 + col * 0.35);
	COLOR = vec4(col * fade, 1.0);
}
