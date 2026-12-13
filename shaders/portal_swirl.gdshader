shader_type spatial;
// An opaque well of dark magic: slow smoke, orbiting sigils and fine luminous
// filaments. No screen reads, particles or extra lights per layer.
render_mode unshaded, cull_disabled, shadows_disabled;

uniform vec3 color_a : source_color = vec3(0.45, 0.25, 1.0);
uniform vec3 color_b : source_color = vec3(0.2, 0.85, 1.0);
uniform vec2 size = vec2(3.0, 5.5);
uniform float arch_start = 0.73;
uniform float arch_radius = 0.5;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), u.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0)), u.x), u.y);
}

float smoke(vec2 p) {
	float n = noise(p) * 0.57;
	p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p;
	n += noise(p + 7.3) * 0.28;
	n += noise(p * 2.0 - 3.8) * 0.15;
	return n;
}

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * size.x, (1.0 - UV.y) * size.y);
	float arch_y = arch_start * size.y;
	float r_arch = arch_radius * size.x;
	float edge = size.x * 0.5 - abs(p.x);
	if (p.y > arch_y) edge = r_arch - length(p - vec2(0.0, arch_y));
	if (edge < 0.0) discard;
	edge = min(edge, p.y);
	vec2 q = (p - vec2(0.0, size.y * 0.49)) / vec2(size.x * 0.5, size.y * 0.49);
	float radius = length(q);
	float angle = atan(q.y, q.x);
	float t = TIME * 0.32;
	float cloud = smoke(q * 3.1 + vec2(t * 0.35, -t * 0.5));
	float twist = angle + radius * 4.0 - t + cloud * 1.2;
	float threads = pow(max(0.0, sin(twist * 4.0 + cloud * 5.0)), 22.0);
	threads *= smoothstep(0.12, 0.35, radius) * (1.0 - smoothstep(0.85, 1.3, radius));
	float wisps = pow(max(0.0, sin(twist * 7.0 - radius * 11.0 + t)), 12.0) * cloud * 0.25;
	float well = smoothstep(0.12, 0.44, radius);
	vec3 ink = mix(vec3(0.004, 0.002, 0.012), color_a * 0.055, cloud * well);
	vec3 spectral = mix(color_a, color_b, smoothstep(0.65, 1.0, cloud) * 0.65);
	// Broken rotating markings, kept fine and dim so the opening reads dark.
	float band = exp(-abs(radius - 0.76) * 160.0);
	float marks = step(0.42, fract((angle + t * 0.18) * 5.72958));
	float sigil = band * marks * 0.2;
	float rim = exp(-max(edge, 0.0) * 28.0) * (0.25 + 0.2 * cloud);
	float pulse = 0.88 + 0.12 * sin(TIME * 0.9 + radius * 5.0);
	vec3 magic = spectral * (threads * 1.3 + wisps + sigil + rim) * pulse * well;
	ALBEDO = ink + magic;  // unshaded materials output albedo directly
	EMISSION = magic;
	ROUGHNESS = 1.0;
}
