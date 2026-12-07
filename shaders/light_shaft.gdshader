shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A shaft of daylight falling through a crack in a cave's vault (CavernHub):
// an open cylinder, bright at its top and in its middle, soft at its edges,
// with dust drifting slowly through it.

uniform vec3 color : source_color = vec3(1.0, 0.94, 0.8);
uniform float strength = 0.1;

float h21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), VIEW));
	float body = pow(facing, 4.0);
	float down = 1.0 - UV.y;  // 1 at the top of the cylinder
	float along = smoothstep(0.0, 0.6, UV.y) * (0.2 + 0.8 * down * down);
	vec2 cell = floor(vec2(UV.x * 80.0, UV.y * 240.0 + TIME * 6.0));
	float dust = step(0.985, h21(cell)) * 0.8;
	ALBEDO = color * (body * along + dust * body) * strength;
}
