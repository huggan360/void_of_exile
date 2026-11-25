shader_type sky;
// A clear night (BiomeDef.night_sky): pixel stars that twinkle, a band of
// faint haze, and the moon drawn where the world's light comes from, with a
// soft halo round it. Atmosphere feeds the colours from the biome.

uniform vec3 top_color : source_color = vec3(0.01, 0.015, 0.04);
uniform vec3 horizon_color : source_color = vec3(0.06, 0.08, 0.14);
uniform vec3 ground_color : source_color = vec3(0.02, 0.02, 0.03);
uniform vec3 moon_color : source_color = vec3(0.92, 0.95, 1.0);
uniform float moon_size = 0.06;     // radians across the disc's radius
uniform float halo = 0.45;
uniform float star_density = 0.004;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 col = mix(horizon_color, top_color, smoothstep(0.0, 0.55, h));
	if (h < 0.0) col = mix(horizon_color, ground_color, smoothstep(0.0, 0.25, -h));
	// Pixel stars on a direction grid, fading out near the horizon.
	vec3 cell = floor(d * 260.0);
	float s = hash(cell);
	if (s > 1.0 - star_density && h > 0.0) {
		float twinkle = 0.55 + 0.45 * sin(TIME * (1.5 + s * 3.0) + s * 91.0);
		vec3 tint = mix(vec3(0.75, 0.82, 1.0), vec3(1.0, 0.92, 0.8), hash(cell + 3.1));
		col += tint * twinkle * smoothstep(0.02, 0.3, h) * 1.4;
	}
	// A faint band of haze across the sky.
	float band = exp(-pow(dot(d, normalize(vec3(0.3, 0.55, -0.78))) * 4.0, 2.0));
	col += vec3(0.06, 0.07, 0.12) * band * smoothstep(0.0, 0.3, h);
	if (LIGHT0_ENABLED) {
		vec3 m = normalize(LIGHT0_DIRECTION);
		float a = acos(clamp(dot(d, m), -1.0, 1.0));
		// Soft halo, then the disc with a few darker maria.
		col += moon_color * halo * exp(-a * 7.0) * 0.6;
		col += moon_color * 0.12 * exp(-a * 1.6);
		if (a < moon_size) {
			vec3 side = normalize(cross(m, vec3(0.0, 1.0, 0.0)));
			vec3 up = cross(side, m);
			vec2 uv = vec2(dot(d - m, side), dot(d - m, up)) / moon_size;
			vec2 px = floor(uv * 9.0) / 9.0;
			float maria = step(0.62, hash(vec3(floor(px * 4.0), 7.0))) * 0.22;
			float rim = smoothstep(0.75, 1.0, length(px));
			vec3 disc = moon_color * (1.55 - maria - rim * 0.3);
			col = mix(col, disc, 1.0 - smoothstep(moon_size * 0.94, moon_size, a));
		}
	}
	COLOR = col;
}
