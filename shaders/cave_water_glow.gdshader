shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The Rootwell's lake (CavernHub): a thin sheet over the water where its light
// lives: drifting caustic veins of cyan and violet, brighter round the roots'
// spirit light, and a low mist that thickens towards the far shore.

uniform vec3 glow_a : source_color = vec3(0.15, 0.75, 0.9);
uniform vec3 glow_b : source_color = vec3(0.55, 0.35, 1.0);
uniform float strength = 0.22;
uniform float mist = 0.0;      // 1: this sheet is the mist layer instead

float h21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), u.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), u.x), u.y);
}

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 q = wp.xz * 0.06;
	float n1 = vnoise(q + vec2(TIME * 0.03, TIME * 0.02));
	float n2 = vnoise(q * 2.3 - vec2(TIME * 0.025, -TIME * 0.035) + n1);
	float dist = length(VERTEX);
	float fade = 1.0 - smoothstep(180.0, 320.0, dist);
	if (mist > 0.5) {
		float m = smoothstep(0.35, 0.9, vnoise(q * 0.6 + vec2(TIME * 0.01, 0.0)) * 0.6 + n2 * 0.4);
		ALBEDO = mix(glow_a, vec3(0.75, 0.85, 1.0), 0.6) * m * 0.12 * strength * (0.4 + 0.6 * smoothstep(20.0, 120.0, dist)) * fade;
	} else {
		// Caustic veins: where two drifting noises cross their middles.
		float vein = smoothstep(0.03, 0.0, abs(n1 - n2)) * (0.35 + 0.65 * vnoise(q * 0.7 - TIME * 0.02));
		float spark = step(0.998, h21(floor(wp.xz * 1.5) + floor(TIME * 2.0)));
		vec3 col = mix(glow_a, glow_b, smoothstep(0.3, 0.7, vnoise(q * 0.4 + 9.0)));
		ALBEDO = (col * (vein * 0.7 + 0.03) + col * spark * 0.6) * strength * fade;
	}
}
