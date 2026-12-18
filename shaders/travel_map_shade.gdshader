shader_type canvas_item;
// The travel map's shade over the painted world: a soft dark band at the top
// (the title), a deeper one at the bottom (the cards and the party) and, while
// a place's page is open, along the left edge under it. Kept soft so the
// world still reads through.

uniform float panel = 0.0;  // 0..1, the page's slide
uniform float panel_w = 0.3;  // the page's width with margins, of the screen

void fragment() {
	vec3 ink = vec3(0.02, 0.03, 0.05);
	float top = (1.0 - smoothstep(0.0, 0.24, UV.y)) * 0.5;
	float bottom = smoothstep(0.55, 1.0, UV.y) * 0.72;
	float left = (1.0 - smoothstep(panel_w * 0.6, panel_w * 1.35, UV.x)) * 0.55 * panel;
	float corner = (1.0 - smoothstep(0.0, 0.32, UV.x)) * smoothstep(0.6, 1.0, UV.y) * 0.3;
	float a = 1.0 - (1.0 - top) * (1.0 - bottom) * (1.0 - left) * (1.0 - corner);
	COLOR = vec4(ink, a);
}
