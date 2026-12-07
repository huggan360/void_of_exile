shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The Mother Tree's magic (MotherTree): ghostly golden light seeping out of the
// ground, along the roots, and spiralling up the trunk into the crown. Each
// ribbon is a strip (UV.x across, UV.y metres along from the ground); torn
// wisps of noise drift up it, never solid, fading at both ends and its edges.
// Past `detail_fade` metres it holds a steady faint glow (cheap from afar).

uniform vec3 color : source_color = vec3(1.0, 0.7, 0.24);
uniform vec3 pale : source_color = vec3(1.0, 0.86, 0.55);
uniform float strength = 0.65;
uniform float speed = 2.4;        // metres per second the wisps rise
uniform float length_m = 120.0;   // the ribbon's length
uniform float seed = 0.0;
uniform float detail_fade = 220.0;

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

void fragment() {
	float sd = seed + UV2.x * 1.37;  // each ribbon its own wisps
	float across = UV.x;
	float along = UV.y;
	float edge = pow(sin(clamp(across, 0.0, 1.0) * 3.14159), 2.4);
	float ends = smoothstep(0.0, 6.0, along) * (1.0 - smoothstep(length_m - 18.0, length_m, along));
	float near = 1.0 - smoothstep(detail_fade * 0.6, detail_fade, length(VERTEX));
	vec2 q = vec2(across * 2.2 + sd, along * 0.12 - TIME * speed * 0.12 + sd * 5.0);
	float wisp = vnoise(q) * 0.6 + vnoise(q * 2.3 + 7.1) * 0.3 + vnoise(q * 5.1 - 3.3) * 0.1;
	wisp = smoothstep(0.32, 0.95, wisp);
	// Brighter pulses climbing now and then, like breath.
	float breath = pow(0.5 + 0.5 * sin(along * 0.08 - TIME * speed * 0.08 + sd * 3.0), 6.0);
	float glow = mix(0.25, wisp * (0.7 + breath * 1.3), near) * edge * ends;
	ALBEDO = mix(color, pale, wisp * 0.5 + breath * 0.3) * glow * strength;
}
