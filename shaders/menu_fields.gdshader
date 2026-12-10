shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/menu_fields.gdshaderinc"
void fragment() {
	COLOR = vec4(menu_fields(UV), 1.0);
}
