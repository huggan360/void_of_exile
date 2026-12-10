shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec2 panel_size = vec2(600.0, 400.0);
uniform float corner_radius = 8.0;
uniform bool colored_fields = false;
varying vec4 item_color;
#include "res://shaders/menu_fields.gdshaderinc"
void vertex() { item_color = COLOR; }
void fragment() {
	float radius = min(corner_radius, min(panel_size.x, panel_size.y) * 0.5);
	vec2 half_size = panel_size * 0.5;
	vec2 q = abs(UV * panel_size - half_size) - half_size + vec2(radius);
	float edge = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
	float mask = 1.0 - smoothstep(-0.75, 0.75, edge);
	vec3 backdrop = colored_fields ? menu_fields(UV) : textureLod(screen_tex, SCREEN_UV, 4.2).rgb;
	COLOR = vec4(backdrop, mask) * item_color;
}
