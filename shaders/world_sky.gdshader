shader_type sky;
// The Surface's sky through the day (DayNight): a soft gradient with the sun's
// disc and bloom by day; at dusk and dawn a warm glow spreading along the
// horizon round the sun and pink-violet up high; at night twinkling stars,
// a faint milky band and the moon. LIGHT0 is the sun by day, the moon by night.

uniform vec3 top_color : source_color = vec3(0.25, 0.45, 0.85);
uniform vec3 horizon_color : source_color = vec3(0.7, 0.8, 0.95);
uniform vec3 ground_color : source_color = vec3(0.2, 0.2, 0.22);
uniform float night = 0.0;
uniform float golden = 0.0;
uniform vec3 glow_dir = vec3(1.0, 0.05, 0.0);  // where the sun sits near the horizon (dusk glow)
uniform vec3 sun_color : source_color = vec3(1.0, 0.92, 0.75);
uniform vec3 moon_color : source_color = vec3(0.85, 0.9, 1.0);

const vec3 NIGHT_TOP = vec3(0.006, 0.01, 0.035);
const vec3 NIGHT_HORIZON = vec3(0.03, 0.05, 0.11);
const vec3 DUSK_HIGH = vec3(0.32, 0.2, 0.45);
const vec3 DUSK_LOW = vec3(1.0, 0.45, 0.18);

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	// Day gradient, pulled toward dusk colours, then toward night.
	vec3 top = mix(top_color, DUSK_HIGH, golden * 0.55);
	vec3 hor = horizon_color;
	vec3 g = normalize(vec3(glow_dir.x, 0.0, glow_dir.z) + vec3(0.0001));
	float toward = max(dot(normalize(vec3(d.x, 0.0, d.z) + vec3(0.0001)), g), 0.0);
	float near_horizon = exp(-max(h, 0.0) * 5.0);
	hor = mix(hor, mix(DUSK_HIGH * 1.4, DUSK_LOW, pow(toward, 2.0)), golden * 0.85);
	top = mix(top, NIGHT_TOP, night);
	hor = mix(hor, NIGHT_HORIZON, night);
	vec3 col = mix(hor, top, smoothstep(0.0, 0.6, h));
	// The warm band low over the horizon where the sun sets.
	col += DUSK_LOW * golden * pow(toward, 6.0) * near_horizon * 0.9 * (1.0 - night * 0.6);
	if (h < 0.0) col = mix(hor, mix(ground_color, NIGHT_TOP, night), smoothstep(0.0, 0.25, -h));

	// Night: stars (pixel grid on directions), twinkling, and a milky band.
	float stars = smoothstep(0.35, 0.9, night) * smoothstep(0.0, 0.25, h);
	if (stars > 0.0) {
		vec3 cell = floor(d * 280.0);
		float s = hash(cell);
		float band = exp(-pow(dot(d, normalize(vec3(0.35, 0.5, -0.8))) * 3.2, 2.0));
		float density = 0.0035 + band * 0.012;
		if (s > 1.0 - density) {
			float twinkle = 0.5 + 0.5 * sin(TIME * (1.2 + s * 3.5) + s * 91.0);
			vec3 tint = mix(vec3(0.7, 0.8, 1.0), vec3(1.0, 0.9, 0.75), hash(cell + 3.1));
			float bright = 0.8 + 1.6 * step(0.9993, s);
			col += tint * twinkle * bright * stars;
		}
		col += vec3(0.05, 0.055, 0.1) * band * stars;
		// A whisper of aurora toward the north.
		float aur = smoothstep(0.05, 0.35, h) * (1.0 - smoothstep(0.35, 0.7, h)) * smoothstep(0.2, 1.0, -d.z);
		float wave = sin(d.x * 9.0 + TIME * 0.15 + sin(d.x * 3.0 + TIME * 0.1) * 2.0) * 0.5 + 0.5;
		col += vec3(0.1, 0.6, 0.45) * aur * wave * stars * 0.18;
	}

	if (LIGHT0_ENABLED) {
		vec3 l = normalize(LIGHT0_DIRECTION);
		float a = acos(clamp(dot(d, l), -1.0, 1.0));
		if (night < 0.5) {
			// The sun: a bright disc and a wide soft bloom.
			float day = 1.0 - night * 2.0;
			vec3 sc = mix(sun_color, vec3(1.0, 0.55, 0.25), golden);
			col += sc * exp(-a * 9.0) * 0.5 * day;
			col += sc * exp(-a * 2.2) * 0.12 * day;
			col = mix(col, sc * 3.0, (1.0 - smoothstep(0.035, 0.045, a)) * day);
		} else {
			// The moon: halo, then a pixel disc with darker maria.
			float m = night * 2.0 - 1.0;
			col += moon_color * exp(-a * 7.0) * 0.28 * m;
			col += moon_color * 0.06 * exp(-a * 1.6) * m;
			float size = 0.055;
			if (a < size) {
				vec3 side = normalize(cross(l, vec3(0.0, 1.0, 0.0)));
				vec3 up = cross(side, l);
				vec2 uv = vec2(dot(d - l, side), dot(d - l, up)) / size;
				vec2 px = floor(uv * 9.0) / 9.0;
				float maria = step(0.62, hash(vec3(floor(px * 4.0), 7.0))) * 0.22;
				vec3 disc = moon_color * (1.5 - maria - smoothstep(0.75, 1.0, length(px)) * 0.3);
				col = mix(col, disc, (1.0 - smoothstep(size * 0.94, size, a)) * m);
			}
		}
	}
	COLOR = col;
}
