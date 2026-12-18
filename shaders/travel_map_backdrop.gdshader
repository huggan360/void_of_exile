shader_type canvas_item;
// The travel map's painted world (TravelMapScreen): fills the screen (cover),
// breathes in a slow zoom, leans a little with the mouse (parallax) and has
// soft cloud shadows sliding over it.

uniform sampler2D art : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 art_size = vec2(1920.0, 1080.0);
uniform vec2 rect_size = vec2(1920.0, 1080.0);
uniform vec2 parallax = vec2(0.0);  // -1..1, from the mouse
uniform float shift = 0.012;  // how far the parallax moves the art (of its size)
uniform float shadow = 0.22;

float hash(vec2 p) {  // no sin(): it loses precision on big numbers
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
	return v;
}

void fragment() {
	// Cover: the art fills the rect, cropped on the long side.
	float rect_aspect = rect_size.x / rect_size.y;
	float art_aspect = art_size.x / art_size.y;
	vec2 uv = UV - 0.5;
	if (rect_aspect > art_aspect) uv.y *= art_aspect / rect_aspect;
	else uv.x *= rect_aspect / art_aspect;
	float breathe = 1.0 / (1.045 + 0.015 * sin(TIME * 0.05));
	uv = uv * breathe + 0.5 - parallax * shift + vec2(sin(TIME * 0.023), cos(TIME * 0.019)) * 0.004;
	vec3 c = texture(art, uv).rgb;
	// Cloud shadows drifting over the land.
	vec2 q = uv * vec2(art_aspect, 1.0) * 2.2 + vec2(TIME * 0.006, TIME * 0.002);
	float s = smoothstep(0.5, 0.78, fbm(q + fbm(q * 0.7) * 0.6));
	c *= 1.0 - shadow * s;
	COLOR = vec4(c, 1.0);
}
