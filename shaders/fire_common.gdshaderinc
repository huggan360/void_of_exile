// Shared by the fire shaders (FireFX): value noise in 2D and 3D, fbm, and
// the fire colour ramp. heat 0..1 runs edge (deep red) -> fire (orange) ->
// core (yellow) -> white-hot; the hot end is pushed above the glow threshold
// so it blooms. Every fire can be recoloured (ghost green, frost, void...).

float fx_hash2(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float fx_noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(fx_hash2(i), fx_hash2(i + vec2(1.0, 0.0)), u.x),
			mix(fx_hash2(i + vec2(0.0, 1.0)), fx_hash2(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fx_fbm2(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 turn = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));
	for (int i = 0; i < 5; i++) {
		v += a * fx_noise2(p);
		p = turn * p * 2.02 + vec2(3.1, 1.7);
		a *= 0.5;
	}
	return v;
}

float fx_hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float fx_noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(fx_hash3(i), fx_hash3(i + vec3(1, 0, 0)), u.x), mix(fx_hash3(i + vec3(0, 1, 0)), fx_hash3(i + vec3(1, 1, 0)), u.x), u.y),
			mix(mix(fx_hash3(i + vec3(0, 0, 1)), fx_hash3(i + vec3(1, 0, 1)), u.x), mix(fx_hash3(i + vec3(0, 1, 1)), fx_hash3(i + vec3(1, 1, 1)), u.x), u.y), u.z);
}

float fx_fbm3(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * fx_noise3(p);
		p = p * 2.03 + vec3(1.7, 9.2, 4.1);
		a *= 0.5;
	}
	return v;
}

vec3 fx_fire_ramp(float h, vec3 edge, vec3 fire, vec3 core) {
	vec3 c = mix(edge * 0.35, edge, smoothstep(0.0, 0.22, h));
	c = mix(c, fire, smoothstep(0.18, 0.5, h));
	c = mix(c, core, smoothstep(0.48, 0.8, h));
	c = mix(c, vec3(1.0, 0.97, 0.9), smoothstep(0.82, 1.0, h));
	return c * (0.5 + 3.2 * h * h);
}
