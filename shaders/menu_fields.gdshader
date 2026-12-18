shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/menu_fields.gdshaderinc"
uniform vec3 accent : source_color = vec3(0.776, 0.961, 0.4);
void fragment() {
	COLOR = vec4(menu_fields_accent(UV, accent), 1.0);
}
