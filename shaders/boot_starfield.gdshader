shader_type canvas_item;
render_mode unshaded;
// Launch cinematic sky. A painted deep-space backdrop and a dust layer in
// front of it zoom at different rates (parallax), with fine procedural stars
// in between that the camera flies through. `zoom` is how far the camera has
// flown (log scale, may run backwards), `speed` its current rate (gentle
// radial streaks), `flare` blooms the star at the centre it dives into.
uniform sampler2D backdrop : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D dust : source_color, filter_linear_mipmap, repeat_disable;
uniform bool painted = false;
uniform float zoom = 0.0;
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

// A painted layer zoomed about the centre by e^(rate * zoom), never below cover.
vec4 layer(sampler2D tex, vec2 uv, float rate) {
	float s = exp(max(rate * zoom, 0.0)) * 1.02;
	return texture(tex, (uv - 0.5) / s + 0.5);
}

vec3 star_color(float t) {
	return t < 0.06 ? lime : t < 0.3 ? vec3(0.72, 0.8, 1.0) : t < 0.45 ? vec3(1.0, 0.84, 0.68) : vec3(0.96, 0.97, 0.94);
}

void fragment() {
	vec2 p = (UV - 0.5) * aspect;
	float r = length(p);
	vec3 col = vec3(0.0);

	if (painted) {
		col = layer(backdrop, UV, 0.12).rgb;
		vec4 wisps = layer(dust, UV, 0.32);
		col = mix(col, wisps.rgb, wisps.a * 0.85);
	} else {
		vec2 q = p * 1.5 * exp(-zoom * 0.12);
		float cloud = fbm(q * 1.4);
		float cloud2 = fbm(q * 2.6 + cloud);
		col += smoothstep(0.45, 0.95, cloud2) * smoothstep(0.25, 0.8, cloud) * mix(vec3(0.14, 0.07, 0.22), vec3(0.04, 0.14, 0.16), cloud) * 0.5;
	}

	// Fine stars at cycling depths: far ones tiny and dim, near ones larger.
	const int LAYERS = 6;
	float stretch_base = clamp(abs(speed), 0.0, 2.0) * 5.0;
	for (int i = 0; i < LAYERS; i++) {
		float depth = fract(float(i) / float(LAYERS) + zoom * 0.16);
		float scale = mix(26.0, 2.0, depth);
		float bright = smoothstep(0.0, 0.3, depth) * smoothstep(1.0, 0.8, depth);
		vec2 offset = vec2(float(i) * 13.7, float(i) * 7.3);
		vec2 sp = p * scale + offset;
		vec2 cell = floor(sp);
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 c = cell + vec2(float(x), float(y));
				if (hash12(c + 3.1) > 0.3) continue;
				vec2 star = c + 0.15 + 0.7 * hash22(c);
				vec2 d = (sp - star) / scale;
				vec2 sdir = normalize((star - offset) / scale + 0.0001);
				float stretch = 1.0 + stretch_base * depth * depth;
				float along = dot(d, sdir) / stretch;
				float across = dot(d, vec2(-sdir.y, sdir.x));
				float size = mix(0.0005, 0.0022, pow(hash12(c + 9.7), 3.0)) * (0.5 + depth);
				float dist2 = along * along + across * across;
				float core = exp(-dist2 / (size * size) * 2.0);
				float halo = exp(-sqrt(dist2) / (size * 5.0)) * 0.12;
				float twinkle = 0.8 + 0.2 * sin(TIME * (1.0 + hash12(c) * 2.5) + hash12(c + 1.0) * 6.28);
				col += star_color(hash12(c + 21.0)) * (core + halo) * bright * twinkle * mix(0.35, 1.0, hash12(c + 5.0)) / sqrt(stretch);
			}
		}
	}

	// The star at the centre: a bloom, an anamorphic lens streak and faint spikes.
	float f = flare;
	vec3 warm = vec3(1.0, 0.98, 0.94);
	col += warm * f * 0.0009 / (r * r + 0.0009);
	col += mix(warm, lime, 0.3) * f * 0.25 * exp(-r * 9.0 / (0.4 + f));
	col += mix(lime, warm, 0.4) * f * exp(-abs(p.y) * 260.0) * exp(-abs(p.x) * 2.6 / (0.2 + f)) * 0.7;
	col += warm * f * (exp(-abs(p.y) * 900.0 - abs(p.x) * 14.0) + exp(-abs(p.x) * 900.0 - abs(p.y) * 14.0)) * 0.5;

	col *= 1.0 - smoothstep(0.6, 1.3, r) * 0.5;
	col = col / (1.0 + col * 0.3);
	COLOR = vec4(col * fade, 1.0);
}
