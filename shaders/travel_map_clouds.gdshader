shader_type canvas_item;
render_mode blend_mix;
// One layer of clouds over the travel map (TravelMapScreen stacks three):
// soft billowing clouds of gradient noise (rotated every octave, so no grid
// shows), lit from the upper left with bright tops and a cooler shaded
// underside, drifting, and shifting with the mouse more the nearer the layer
// is, so the painted world below reads as far away.

uniform vec2 rect_size = vec2(1920.0, 1080.0);
uniform vec2 parallax = vec2(0.0);  // -1..1, from the mouse
uniform float depth = 0.5;  // 0 far .. 1 near: bigger, softer, faster, more parallax
uniform float cover = 0.5;  // how much of the sky is cloud
uniform float opacity = 0.8;
uniform float seed = 0.0;
// Where clouds may gather: 1 along the edges and corners, `centre` in the middle.
uniform float centre = 0.35;
uniform vec3 lit : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 shade : source_color = vec3(0.7, 0.76, 0.88);

// A hash without sin(): sin of big numbers loses precision on the GPU and
// shows as straight-edged facets in the fine octaves.
vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

vec2 grad(vec2 p) {
	float a = hash22(p + seed * 17.0).x * 6.2831853;
	return vec2(cos(a), sin(a));
}

float gnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = dot(grad(i), f);
	float b = dot(grad(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0));
	float c = dot(grad(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0));
	float d = dot(grad(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0));
	return 0.5 + 0.75 * mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p, float detail) {
	mat2 turn = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	float v = 0.0;
	float a = 0.5;
	float total = 0.0;
	for (int i = 0; i < 6; i++) {
		float w = a * (i < 3 ? 1.0 : detail);
		v += w * gnoise(p);
		total += w;
		p = turn * p * 2.02 + vec2(3.1, 1.7);
		a *= 0.5;
	}
	return v / total;
}

void fragment() {
	float aspect = rect_size.x / rect_size.y;
	vec2 uv = UV + parallax * mix(0.004, 0.045, depth);
	float scale = mix(3.2, 2.0, depth);
	float detail = mix(1.0, 0.7, depth);  // near clouds are softer, out of focus
	vec2 p = uv * vec2(aspect, 1.0) * scale + vec2(TIME * mix(0.006, 0.02, depth), TIME * 0.002) + seed;
	vec2 warp = vec2(fbm(p * 0.35 + TIME * 0.01, 0.3), fbm(p * 0.35 - TIME * 0.008 + 4.0, 0.3));
	vec2 q = p + (warp - 0.5) * 0.8;
	float d = fbm(q, detail);
	// Light from the upper left: thicker cloud toward the light is the lit top.
	float toward = fbm(q + vec2(-0.12, -0.16), detail);
	float soft = mix(0.1, 0.24, depth);
	float edge = 0.6 - cover * 0.3;
	float a = smoothstep(edge, edge + soft, d);
	// Denser middles catch more light; the side toward the sun a little more.
	float light = clamp(0.35 + (d - edge) * 1.6 + (d - toward) * 2.2, 0.0, 1.0);
	vec3 c = mix(shade, lit, light);
	// Keep the middle clearer than the rim.
	vec2 m = abs(UV - 0.5) * 2.0;
	float rim = smoothstep(0.25, 1.05, max(m.x * 0.92, m.y));
	a *= mix(centre, 1.0, rim) * opacity;
	COLOR = vec4(c, a);
}
