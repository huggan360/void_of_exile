// A narrow graphite glass rim shared by world and space maps.
uniform sampler2D frame_screen : hint_screen_texture, filter_linear_mipmap;
uniform vec4 frame_surface : source_color = vec4(0.20392, 0.22353, 0.23137, 0.68);
bool minimap_rim(vec2 p, float edge, vec2 screen_uv, out vec3 color) {
	float radius = length(p);
	if (radius > edge) {
		color = mix(textureLod(frame_screen,screen_uv,4.2).rgb,frame_surface.rgb,frame_surface.a);
		return true;
	}
	color = vec3(0.0);
	return false;
}
