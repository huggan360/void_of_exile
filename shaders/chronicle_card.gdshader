shader_type canvas_item;
render_mode unshaded;
// One story card of the Chronicler's book: the tale's art cover-fitted into a
// chamfered glass card, darkened under its title, with a lime rim and a single
// sheen sweep on hover, a soft outer glow while selected, grey and frosted while
// locked. The rect is `pad` larger than the card on every side for the glow and
// the shadow. Without art it paints a slow nebula in `tint`.

uniform sampler2D art : source_color, filter_linear_mipmap, repeat_disable;
uniform bool has_art = false;
uniform vec2 card_size = vec2(300.0, 440.0);
uniform vec2 art_size = vec2(720.0, 1080.0);
uniform float pad = 28.0;
uniform float hover : hint_range(0.0, 1.0) = 0.0;
uniform float selected : hint_range(0.0, 1.0) = 0.0;
uniform float locked : hint_range(0.0, 1.0) = 0.0;
uniform float dim : hint_range(0.0, 1.0) = 0.0;
uniform float sheen = -1.0;
uniform vec2 tilt = vec2(0.0);
uniform vec4 accent : source_color = vec4(0.776, 0.961, 0.4, 1.0);
uniform vec4 tint : source_color = vec4(0.32, 0.36, 0.62, 1.0);
uniform float corner = 8.0;
uniform float chamfer = 28.0;
uniform float shade_start = 0.42;
uniform float shade_strength = 0.94;
uniform float art_focus_y = 0.38;
uniform float seed = 0.0;
varying vec4 item_color;

void vertex() { item_color = COLOR; }

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 17.0) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
	return v;
}

// Signed distance to the card: a rounded rect with its top-right corner cut.
float card_sdf(vec2 p) {
	vec2 half_size = card_size * 0.5;
	vec2 q = abs(p - half_size) - half_size + vec2(corner);
	float rounded = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - corner;
	float cut = (chamfer - ((card_size.x - p.x) + p.y)) * 0.70710678;
	return max(rounded, cut);
}

void fragment() {
	vec2 full = card_size + vec2(pad * 2.0);
	vec2 p = UV * full - vec2(pad);
	vec2 cuv = p / card_size;
	float d = card_sdf(p);

	// Art, cover-fitted around its focus, eased in on hover and leaning toward the mouse.
	float fit = max(card_size.x / art_size.x, card_size.y / art_size.y);
	vec2 span = art_size * fit;
	vec2 focus = vec2(0.5, art_focus_y);
	vec2 auv = (p - card_size * focus) / span + focus;
	float zoom = 1.04 + 0.05 * hover;
	auv = (auv - focus) / zoom + focus + tilt * 0.012 * hover;
	vec3 col;
	if (has_art) {
		col = texture(art, auv).rgb;
	} else {
		vec2 n = cuv * vec2(2.2, 3.2) + vec2(seed * 3.1, TIME * 0.03);
		float cloud = fbm(n + fbm(n * 1.6 + TIME * 0.02) * 1.4);
		col = mix(vec3(0.05, 0.06, 0.07), tint.rgb, smoothstep(0.35, 0.85, cloud));
		col += pow(max(hash(floor(p / 3.0)) - 0.985, 0.0) * 60.0, 2.0) * vec3(0.9, 0.95, 1.0);
	}

	// Locked: drained of colour and frosted. Dimmed: stepped back while another is chosen.
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(luma) * vec3(0.62, 0.66, 0.68), locked * 0.82);
	col += locked * 0.06 * (noise(p * 0.35) - 0.5);
	col *= 1.0 - 0.5 * dim;
	col *= 0.9 + 0.12 * hover;

	// Graphite under the title, a breath of shade under the chips, a vignette.
	vec3 graphite = vec3(0.055, 0.068, 0.072);
	float low = smoothstep(shade_start, 1.0, cuv.y);
	col = mix(col, graphite, low * shade_strength);
	col = mix(col, graphite, smoothstep(0.2, 0.0, cuv.y) * 0.35);
	vec2 v = cuv - 0.5;
	col *= 1.0 - dot(v, v) * 0.55;

	// One diagonal sheen sweeping across on hover.
	float band = (cuv.x * 0.8 + cuv.y * 0.6) - sheen;
	col += exp(-band * band * 90.0) * 0.16 * vec3(1.0, 1.0, 0.95) * (1.0 - locked * 0.7);

	// Lime rim inside the edge.
	float inside = max(-d, 0.0);
	float rim = exp(-inside / 2.2) * (0.35 * hover + 0.9 * selected) + exp(-inside / 18.0) * 0.12 * selected;
	col = mix(col, accent.rgb, clamp(rim, 0.0, 1.0) * (1.0 - locked * 0.6));
	col += (hash(p + fract(TIME) * 13.0) - 0.5) * 0.018;

	float mask = 1.0 - smoothstep(-0.7, 0.7, d);
	// Outside: a soft shadow below, a lime aura while chosen.
	float out_d = max(d, 0.0);
	// Both fade out well inside the rect, so its edge never shows.
	vec2 edge_px = min(UV, 1.0 - UV) * full;
	float fade = smoothstep(0.0, pad * 0.6, min(edge_px.x, edge_px.y));
	float shadow = exp(-max(card_sdf(p - vec2(0.0, 8.0 + 6.0 * hover)), 0.0) / 7.0) * 0.5 * (1.0 - mask) * fade;
	float aura = exp(-out_d / 8.0) * selected * 0.6 * (1.0 - mask) * fade;
	vec4 outer = vec4(mix(vec3(0.0), accent.rgb, aura / max(aura + shadow, 0.001)), clamp(shadow + aura, 0.0, 1.0));
	COLOR = mix(outer, vec4(col, 1.0), mask) * item_color;
}
