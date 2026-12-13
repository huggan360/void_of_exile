shader_type canvas_item;
render_mode unshaded;
// The Chronicler's backdrop. On the shelf of stories: the interface's own three
// colour fields. Inside a story (art_mix -> 1): that story's art, deeply blurred
// and darkened, drifting with the timeline's scroll, mist rolling through it, a
// few motes of light rising, and a soft band of light where the timeline runs.
#include "res://shaders/menu_fields.gdshaderinc"

uniform sampler2D art : source_color, filter_linear_mipmap, repeat_disable;
uniform bool has_art = false;
uniform vec2 art_size = vec2(720.0, 1080.0);
uniform vec2 screen_size = vec2(1920.0, 1080.0);
uniform float art_mix : hint_range(0.0, 1.0) = 0.0;
uniform float parallax = 0.0;
uniform float spine_y = 0.7;
uniform vec4 accent : source_color = vec4(0.776, 0.961, 0.4, 1.0);
uniform vec4 tint : source_color = vec4(0.32, 0.36, 0.62, 1.0);
varying vec4 item_color;

void vertex() { item_color = COLOR; }

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) { v += a * noise(p); p = p * 2.07 + vec2(3.1, 7.7); a *= 0.5; }
	return v;
}

vec3 story(vec2 uv) {
	vec2 px = uv * screen_size;
	// Cover the screen, a little larger so the scroll can carry it sideways.
	float fit = max(screen_size.x / art_size.x, screen_size.y / art_size.y) * 1.18;
	vec2 auv = (px - screen_size * 0.5) / (art_size * fit) + 0.5;
	auv.x += parallax * 0.06;
	auv.y += 0.04;
	vec3 col = has_art ? textureLod(art, clamp(auv, 0.0, 1.0), 4.6).rgb : vec3(0.0);
	if (!has_art) {
		float c = fbm(uv * vec2(2.6, 1.6) + vec2(parallax * 0.4, TIME * 0.01));
		col = mix(vec3(0.03, 0.035, 0.04), tint.rgb * 0.7, smoothstep(0.35, 0.9, c));
	}
	vec3 graphite = vec3(0.06, 0.072, 0.078);
	col = mix(col * 0.5, graphite, 0.32);
	// Rolling mist.
	vec2 m = uv * vec2(3.0, 2.0) + vec2(TIME * 0.018 + parallax * 0.25, 0.0);
	float mist = fbm(m + fbm(m * 0.7 - TIME * 0.012));
	col += smoothstep(0.45, 0.95, mist) * 0.07 * mix(vec3(1.0), tint.rgb + 0.3, 0.5);
	// Light along the timeline.
	float band = exp(-pow((uv.y - spine_y) * 7.0, 2.0));
	col += band * 0.06 * mix(vec3(1.0), accent.rgb, 0.35);
	// Rising motes in a few drifting layers.
	for (int layer = 0; layer < 3; layer++) {
		float s = 26.0 + float(layer) * 18.0;
		vec2 g = uv * vec2(s * screen_size.x / screen_size.y, s);
		g.y += TIME * (0.25 + float(layer) * 0.12);
		g.x += parallax * (1.0 + float(layer)) * 4.0 + sin(TIME * 0.3 + float(layer)) * 0.3;
		vec2 cell = floor(g);
		vec2 f = fract(g) - 0.5;
		float h = hash(cell + float(layer) * 7.0);
		if (h > 0.93) {
			vec2 o = vec2(hash(cell + 1.3), hash(cell + 2.9)) - 0.5;
			float r = length(f - o * 0.6);
			float tw = 0.6 + 0.4 * sin(TIME * (1.0 + h * 3.0) + h * 40.0);
			col += exp(-r * r * 160.0) * 0.38 * tw * mix(vec3(1.0, 0.97, 0.85), accent.rgb, step(0.975, h));
		}
	}
	vec2 v = uv - vec2(0.5, 0.55);
	col *= 1.0 - dot(v * vec2(1.1, 1.4), v * vec2(1.1, 1.4)) * 0.9;
	return col;
}

void fragment() {
	vec3 fields = menu_fields(UV);
	vec3 col = art_mix > 0.001 ? mix(fields, story(UV), art_mix) : fields;
	COLOR = vec4(col, 1.0) * item_color;
}
