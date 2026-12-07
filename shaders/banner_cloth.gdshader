shader_type spatial;
render_mode cull_disabled;
// A hanging banner (MotherTemple, WorldProps): rich cloth in `cloth`, a gold
// border and a gold compass star in the middle, rippling in the wind. The quad
// hangs from its top edge (UV.y = 0 at the top).

uniform vec3 cloth : source_color = vec3(0.36, 0.16, 0.6);
uniform vec3 trim : source_color = vec3(0.95, 0.76, 0.36);
uniform float wind = 1.0;

void vertex() {
	float hang = UV.y;
	float wave = sin(TIME * 1.7 + UV.y * 5.0 + UV.x * 2.0) * 0.18 + sin(TIME * 2.9 + UV.y * 9.0) * 0.06;
	VERTEX.z += wave * hang * wind;
	VERTEX.x += sin(TIME * 1.1 + UV.y * 3.0) * 0.05 * hang * wind;
}

float star(vec2 p, float points, float inner) {
	float a = atan(p.y, p.x);
	float r = length(p);
	float k = abs(fract(a / 6.2831853 * points) - 0.5) * 2.0;
	float edge = mix(inner, 1.0, pow(k, 3.0));
	return step(r, edge);
}

void fragment() {
	vec2 uv = UV;
	// A swallowtail: the bottom is cut in a V.
	if (uv.y > 0.88 + abs(uv.x - 0.5) * 0.24) discard;
	vec3 col = cloth * (0.85 + 0.15 * sin(uv.x * 80.0) * 0.5);
	float border = step(uv.x, 0.06) + step(0.94, uv.x) + step(uv.y, 0.05);
	vec2 c = (uv - vec2(0.5, 0.42)) * vec2(1.0, 2.6) / 0.36;
	float emblem = star(c, 4.0, 0.22) * (1.0 - step(length(c), 0.16)) + step(abs(length(c) - 0.72), 0.04);
	col = mix(col, trim, clamp(border + emblem, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = 0.8;
	EMISSION = trim * clamp(emblem, 0.0, 1.0) * 0.25;
	BACKLIGHT = cloth * 0.5;
}
