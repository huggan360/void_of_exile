shader_type sky;
// The Surface's sky through the day (DayNight): a light, soft skybox.
//   day    a gradient whitening towards the horizon, the sun and its glow,
//          hazy clouds, and the worlds of Space hanging pale in the blue.
//   dusk   a warm glow along the horizon round the sun, a pink band opposite.
//   night  indigo to violet to a teal horizon, soft colour nebulae along the
//          milky band, stars, the moon, and the planets bright and glowing.
// The planets are the real worlds you can fly to (SkyPlanets): large, soft
// spheres with hazy air round them, lit by the true sun (sun_dir) so they show
// phases. Everything detailed samples two pre-made noise textures (no noise
// is computed per pixel) and nothing reads TIME: `clock` moves on with the
// rest of the sky's settings, so the lighting is only redone when they change.

const int PLANETS = 6;

uniform vec3 top_color : source_color = vec3(0.25, 0.45, 0.85);
uniform vec3 horizon_color : source_color = vec3(0.7, 0.8, 0.95);
uniform vec3 ground_color : source_color = vec3(0.2, 0.2, 0.22);
// The distance fog's colour: a soft haze band where the sky meets the sea, so
// the sea's far edge (all fog by then) fades into the sky with no line.
uniform vec3 haze_color : source_color = vec3(0.7, 0.75, 0.8);
uniform float night = 0.0;
uniform float golden = 0.0;
uniform float clock = 0.0;                     // seconds, for slow drifting
uniform vec3 glow_dir = vec3(1.0, 0.05, 0.0);  // where the sun sits near the horizon (dusk glow)
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);    // towards the true sun, also under the horizon
uniform vec3 sun_color : source_color = vec3(1.0, 0.92, 0.75);
uniform vec3 moon_color : source_color = vec3(0.85, 0.9, 1.0);
uniform sampler2D noise_a : repeat_enable, filter_linear;  // soft seamless fbm
uniform sampler2D noise_b : repeat_enable, filter_linear;  // a second, finer one
uniform int planet_count = 0;
uniform vec4 planet_dir[6];    // xyz: direction, w: angular radius (radians)
uniform vec4 planet_look[6];   // x: kind, y: ring (0 none, else tilt), z: seed, w: spin speed
uniform vec3 planet_base[6] : source_color;
uniform vec3 planet_light[6] : source_color;
uniform vec3 planet_dark[6] : source_color;
uniform vec3 planet_accent[6] : source_color;

const vec3 NIGHT_TOP = vec3(0.012, 0.014, 0.055);
const vec3 NIGHT_MID = vec3(0.05, 0.03, 0.11);
const vec3 NIGHT_HORIZON = vec3(0.04, 0.09, 0.15);
const vec3 DUSK_HIGH = vec3(0.34, 0.2, 0.5);
const vec3 DUSK_LOW = vec3(1.0, 0.47, 0.2);
const vec3 DUSK_PINK = vec3(0.8, 0.42, 0.6);
const vec3 BAND_NORMAL = vec3(0.35, 0.5, -0.8);

float star_hash(vec3 p) {
	uvec3 u = uvec3(ivec3(floor(p)) + 1048576);
	uint x = u.x * 73856093u ^ u.y * 19349663u ^ u.z * 83492791u;
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return float(x & 0xffffffu) / 16777215.0;
}

// A direction as wrapped texture coordinates (no mip lookups, so no seam line).
float sample_dir(sampler2D tex, vec3 d, vec2 scale, vec2 shift) {
	vec2 uv = vec2(atan(d.x, d.z) / TAU, acos(clamp(d.y, -1.0, 1.0)) / 3.14159);
	return textureLod(tex, uv * scale + shift, 0.0).r;
}

// --- Planets ----------------------------------------------------------------------

vec4 planet(int i, vec3 d, vec3 light_dir, vec3 sky, float day, inout vec3 glow) {
	vec3 p = planet_dir[i].xyz;
	float r = planet_dir[i].w;
	float cosd = dot(d, p);
	float ring = planet_look[i].y;
	if (cosd < cos(r * (ring != 0.0 ? 2.6 : 2.2))) return vec4(0.0);
	int kind = int(planet_look[i].x + 0.5);
	float seed = planet_look[i].z;
	float angle = acos(clamp(cosd, -1.0, 1.0));
	vec3 across = normalize(d - p * cosd + vec3(1e-6));
	float lit_side = 0.35 + 0.65 * smoothstep(-0.4, 0.7, dot(across, light_dir));
	// A thin atmospheric limb, not a luminous bubble. Daylight scatters
	// through our own atmosphere; planets become distinct after sunset.
	glow += mix(planet_light[i], sky, day * 0.8) * exp(-max(angle - r, 0.0) / (r * 0.035)) * mix(0.13, 0.018, day) * lit_side * smoothstep(r * 0.995, r * 1.015, angle);
	float rr = r * r;
	float disc = cosd * cosd - (1.0 - rr);
	vec4 res = vec4(0.0);
	float t_sphere = 1e9;
	if (disc > 0.0) {
		t_sphere = cosd - sqrt(disc);
		vec3 n = normalize(d * t_sphere - p);
		float lit = smoothstep(-0.2, 0.55, dot(n, light_dir));
		float limb = pow(1.0 - clamp(dot(n, -d), 0.0, 1.0), 2.0);
		float look = dot(n, -p);
		// Surface coordinates on the turning sphere, in a frame facing us: its
		// poles sit on the rim (never a pinched point in the middle of the face).
		vec3 fwd = -p;
		vec3 up = normalize(vec3(0.0, 1.0, 0.0) - p * p.y);
		vec3 side = cross(up, fwd);
		n = vec3(dot(n, side), dot(n, up), dot(n, fwd));
		float spin = clock * planet_look[i].w * 0.1 + seed;  // slow, so the quarter-second steps never show
		vec2 uv = vec2(atan(n.x, n.z) / TAU + spin, acos(clamp(n.y, -1.0, 1.0)) / 3.14159);
		float a = textureLod(noise_a, uv * vec2(2.0, 1.0) + seed, 0.0).r;
		float b = textureLod(noise_b, uv * vec2(3.0, 1.5) + seed * 1.7 + vec2(clock * 0.0004, 0.0), 0.0).r;
		float v = a;
		float accent = 0.0;
		float lights = 0.0;
		float clouds = 0.0;
		if (kind == 0) {          // forest world: green continents, aqua seas, clouds
			v = smoothstep(0.45, 0.6, a);
			accent = 1.0 - smoothstep(0.43, 0.5, a);
			clouds = smoothstep(0.55, 0.75, b);
		} else if (kind == 1) {   // crystal meadows: pastel bands
			v = 0.5 + 0.5 * sin(n.y * 9.0 + a * 5.0);
			accent = smoothstep(0.62, 0.8, b) * 0.6;
		} else if (kind == 2) {   // amber giant: soft flowing bands
			v = 0.5 + 0.5 * sin(n.y * 14.0 + (a - 0.5) * 6.0);
			accent = smoothstep(0.6, 0.85, b) * smoothstep(0.3, -0.1, abs(n.y + 0.2)) * 0.7;
		} else if (kind == 3) {   // ocean world: deep water, small isles, clouds
			v = 0.35 + 0.3 * b;
			accent = smoothstep(0.62, 0.7, a);
			clouds = smoothstep(0.52, 0.75, b * 0.6 + a * 0.4);
		} else if (kind == 4) {   // city world: dark plains, warm lights at night
			v = 0.25 + 0.4 * a;
			float fine = textureLod(noise_b, uv * vec2(14.0, 7.0) + seed, 0.0).r;
			lights = smoothstep(0.66, 0.74, fine) * smoothstep(0.45, 0.6, a);
		} else {                  // the Pale Eye: grey-blue bands and a red eye on you
			v = 0.45 + 0.3 * sin(n.y * 10.0 + a * 3.0);
			accent = smoothstep(0.82, 0.92, look) * 0.8;
			lights = smoothstep(0.95, 0.99, look);
		}
		vec3 col = mix(planet_dark[i], planet_base[i], smoothstep(0.0, 0.5, v));
		col = mix(col, planet_light[i], smoothstep(0.5, 1.0, v));
		col = mix(col, planet_accent[i], clamp(accent, 0.0, 1.0));
		col = mix(col, vec3(0.96, 0.97, 1.0), clouds * 0.85);
		col *= 0.04 + 0.86 * max(dot(n, light_dir), 0.0);
		col += planet_accent[i] * lights * (1.0 - lit) * 0.8 * (1.0 - day);
		// Air at the limb: soft and bright on the lit side.
		col += planet_light[i] * limb * (0.02 + 0.22 * lit);
		// Seen through our own air: hazier by day.
		float transmission = mix(0.9, 0.16, day) * mix(0.65, 1.0, smoothstep(0.12, 0.6, p.y));
		// The unlit hemisphere dissolves into daytime sky rather than drawing
		// a dark, opaque disc. At night the phase and surface regain contrast.
		transmission *= mix(1.0, lit, day * 0.96);
		col = mix(sky, col, transmission);
		res = vec4(col, smoothstep(0.0, rr * 0.12, disc));
	}
	if (ring != 0.0) {
		// A soft ring, tilted so we see it nearly edge-on.
		vec3 up = normalize(vec3(0.0, 1.0, 0.0) - p * p.y);
		vec3 side = cross(p, up);
		vec3 rn = normalize(up * cos(ring) + side * sin(ring) + p * 0.28);
		float dn = dot(d, rn);
		if (abs(dn) > 0.0001) {
			float t_ring = dot(p, rn) / dn;
			float far = length(d * t_ring - p) / r;
			if (t_ring > 0.0 && t_ring < t_sphere) {
				float band = smoothstep(1.3, 1.55, far) * (1.0 - smoothstep(2.0, 2.4, far));
				band *= 0.75 + 0.25 * sin(far * 9.0);
				vec3 rc = mix(planet_light[i], planet_accent[i], 0.4) * (0.45 + 0.55 * abs(dot(rn, light_dir)));
				rc = mix(rc, sky, mix(0.18, 0.91, day));
				float ra = band * mix(0.55, 0.25, day);
				res.rgb = res.a > 0.0 ? mix(res.rgb, rc, ra) : rc;
				res.a = max(res.a, ra);
			}
		}
	}
	return res;
}

// --- Sky --------------------------------------------------------------------------

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	float day = 1.0 - night;
	vec3 light_dir = normalize(sun_dir);
	vec3 g = normalize(vec3(glow_dir.x, 0.0, glow_dir.z) + vec3(0.0001));
	vec3 flat_d = normalize(vec3(d.x, 0.0, d.z) + vec3(0.0001));
	float toward = max(dot(flat_d, g), 0.0);
	float away = max(-dot(flat_d, g), 0.0);
	float near_horizon = exp(-max(h, 0.0) * 5.0);
	// Day: deep at the top, whitening softly towards the horizon.
	vec3 top = mix(top_color, DUSK_HIGH, golden * 0.55);
	vec3 hor = mix(horizon_color, vec3(1.0), 0.12);
	hor = mix(hor, mix(DUSK_HIGH * 1.4, DUSK_LOW, pow(toward, 2.0)), golden * 0.85);
	vec3 day_col = mix(hor, top, pow(smoothstep(0.0, 0.8, h), 0.75));
	// Night: indigo to violet to a teal horizon, a little warmth where the sun went.
	vec3 night_col = mix(NIGHT_HORIZON, NIGHT_MID, smoothstep(0.0, 0.3, h));
	night_col = mix(night_col, NIGHT_TOP, smoothstep(0.3, 0.9, h));
	night_col += vec3(0.07, 0.025, 0.06) * near_horizon * toward;
	vec3 col = mix(day_col, night_col, night);
	col += DUSK_LOW * golden * pow(toward, 5.0) * near_horizon * 0.9 * (1.0 - night * 0.6);
	col += DUSK_PINK * golden * away * exp(-max(h - 0.04, 0.0) * 8.0) * 0.28 * (1.0 - night * 0.5);
	if (h < 0.0) col = mix(mix(hor, NIGHT_HORIZON, night), mix(ground_color, NIGHT_TOP, night), smoothstep(0.0, 0.25, -h));
	col = mix(col, haze_color, exp(-abs(h) * 22.0) * 0.85);
	vec3 sky_col = col;
	float star_show = smoothstep(0.3, 0.85, night) * smoothstep(-0.02, 0.25, h);

	if (AT_CUBEMAP_PASS) {
		col += vec3(0.03, 0.015, 0.05) * star_show;
	} else {
		if (star_show > 0.0) {
			// Soft nebulae along the milky band in magenta, cyan, violet and gold.
			float band = exp(-pow(dot(d, normalize(BAND_NORMAL)) * 2.2, 2.0));
			float n1 = sample_dir(noise_a, d, vec2(3.0, 2.0), vec2(clock * 0.00005, 0.0));
			float n2 = sample_dir(noise_b, d, vec2(2.0, 1.5), vec2(0.37, 0.11));
			vec3 neb = mix(vec3(0.9, 0.25, 0.7), vec3(0.15, 0.65, 0.95), smoothstep(0.35, 0.65, n2));
			neb = mix(neb, vec3(0.55, 0.3, 1.0), smoothstep(0.55, 0.8, n1) * 0.6);
			neb = mix(neb, vec3(1.0, 0.72, 0.4), smoothstep(0.68, 0.85, n2) * 0.5);
			col += neb * smoothstep(0.35, 0.8, n1) * (0.2 + band) * 0.22 * star_show;
			col += vec3(0.06, 0.05, 0.09) * band * star_show;
			// Stars: denser in the band, most faint, a few bright.
			vec3 cell = floor(d * 260.0);
			float s = star_hash(cell);
			if (s > 1.0 - (0.004 + band * 0.012)) {
				float bright = 0.25 + 1.6 * pow(star_hash(cell + 5.0), 5.0);
				float pick = star_hash(cell + 3.0);
				vec3 tint = pick < 0.4 ? vec3(0.7, 0.82, 1.0) : pick < 0.7 ? vec3(1.0, 0.9, 0.72) : pick < 0.82 ? vec3(1.0, 0.72, 0.85) : vec3(1.0);
				col += tint * bright * star_show;
			}
		}
		// The worlds of Space: bright at night, pale like a daytime moon by day.
		vec3 glow = vec3(0.0);
		float above = smoothstep(-0.02, 0.12, h);
		for (int i = 0; i < PLANETS; i++) {
			if (i >= planet_count) break;
			vec4 pl = planet(i, d, light_dir, sky_col, day, glow);
			if (pl.a > 0.0) col = mix(col, pl.rgb, pl.a * above * mix(1.0, 0.65, day));
		}
		col += glow * above * mix(1.0, 0.15, day);
	}

	if (LIGHT0_ENABLED) {
		vec3 l = normalize(LIGHT0_DIRECTION);
		float a = acos(clamp(dot(d, l), -1.0, 1.0));
		if (night < 0.5) {
			// The sun: a soft disc and a wide warm glow.
			float sun_show = 1.0 - night * 2.0;
			vec3 sc = mix(sun_color, vec3(1.0, 0.55, 0.25), golden);
			col += sc * exp(-a * 8.0) * 0.5 * sun_show;
			col += sc * exp(-a * 2.0) * 0.14 * sun_show;
			col = mix(col, sc * 3.0, (1.0 - smoothstep(0.03, 0.05, a)) * sun_show);
		} else {
			// The moon: a soft glow and a gently shaded disc.
			float m = night * 2.0 - 1.0;
			float size = 0.065;
			col += moon_color * exp(-a * 6.0) * 0.28 * m;
			col += moon_color * 0.06 * exp(-a * 1.6) * m;
			if (!AT_CUBEMAP_PASS && a < size * 1.1) {
				vec3 side = normalize(cross(l, vec3(0.0, 1.0, 0.0)));
				vec3 up = cross(side, l);
				vec2 uv = vec2(dot(d - l, side), dot(d - l, up)) / size;
				float z = sqrt(max(1.0 - dot(uv, uv), 0.0));
				float maria = smoothstep(0.5, 0.65, textureLod(noise_a, uv * 0.35 + vec2(0.3, 0.6), 0.0).r) * 0.25;
				float shade = 0.6 + 0.4 * dot(vec3(uv, z), normalize(vec3(-0.45, 0.35, 0.82)));
				col = mix(col, moon_color * (1.55 - maria) * shade, (1.0 - smoothstep(size * 0.9, size * 1.02, a)) * m);
			}
		}
	}

	if (!AT_CUBEMAP_PASS && h > 0.0) {
		// Hazy clouds drifting over it all, lit from the light's side.
		vec2 uv = d.xz / (h + 0.45) * 0.45 + vec2(clock * 0.0006, clock * 0.00025);
		float dens = textureLod(noise_a, uv, 0.0).r;
		float cover_at = mix(0.54, 0.62, night);
		float a = smoothstep(cover_at, cover_at + 0.28, dens) * smoothstep(0.02, 0.3, h);
		if (a > 0.0) {
			vec3 cl_dir = night > 0.5 && LIGHT0_ENABLED ? normalize(LIGHT0_DIRECTION) : light_dir;
			vec2 toward_l = normalize(cl_dir.xz + vec2(0.0001)) * 0.03;
			float ahead = textureLod(noise_a, uv + toward_l, 0.0).r;
			float lit = clamp(0.6 + (dens - ahead) * 4.0, 0.0, 1.0);
			vec3 lit_c = mix(mix(vec3(1.0, 0.99, 0.96), vec3(1.0, 0.64, 0.42), golden), vec3(0.28, 0.26, 0.45), night);
			vec3 shade_c = mix(mix(vec3(0.66, 0.72, 0.86), vec3(0.5, 0.34, 0.55), golden), vec3(0.06, 0.05, 0.12), night);
			vec3 cc = mix(shade_c, lit_c, lit);
			cc = mix(cc, sky_col, smoothstep(0.3, 0.0, h) * 0.5);
			col = mix(col, cc, a * mix(0.85, 0.65, night));
		}
	}
	COLOR = col;
}
