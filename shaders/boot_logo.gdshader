shader_type canvas_item;
render_mode unshaded;
// Studio and engine marks in the launch cinematic. `reveal` materialises the
// mark out of drifting dust with a lime edge, `sweep` runs a diagonal sheen
// across the silver, `glow` lifts the lime seam.
uniform float reveal : hint_range(0.0, 1.0) = 1.0;
uniform float sweep = -1.0;
uniform float glow = 0.0;
uniform vec3 lime = vec3(0.776, 0.961, 0.4);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec4 art = texture(TEXTURE, UV);
	// Dissolve front: noisy, biased upwards so the mark builds from the base.
	float n = noise(UV * 18.0) * 0.6 + noise(UV * 55.0) * 0.4;
	float field = n * 0.55 + (1.0 - UV.y) * 0.45;
	float front = reveal * 1.25 - 0.1;
	float body = smoothstep(front, front - 0.06, field);
	float edge = smoothstep(front + 0.05, front, field) - body;
	// Lime seam: bright, saturated green-yellow pixels of the authored mark.
	float seam = smoothstep(0.25, 0.6, art.g - max(art.r * 0.55, art.b) ) * art.a;
	// Diagonal sheen across the silver only.
	float band = UV.x * 0.8 + UV.y * 0.6;
	float sheen = exp(-pow((band - sweep) * 7.0, 2.0)) * (1.0 - seam) * 0.55;
	vec3 c = art.rgb * (1.0 + sheen) + sheen * 0.25 + lime * seam * glow * 0.9;
	c += lime * edge * 1.6;
	COLOR = vec4(c, art.a * (body + edge)) * COLOR;
}
