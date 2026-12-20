shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;
global uniform vec4 see_through;
global uniform vec4 roof_cut;
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

// A small tent filter resolves the stipple before transparent effects and HUD.
// Sample only the annulus, without generating a full chain of screen mipmaps.
void fragment() {
	float radius = see_through.z * roof_cut.y;
	float d = distance(FRAGCOORD.xy, see_through.xy) / max(1.0, radius);
	if (roof_cut.z < 0.5 || radius < 1.0 || d < 0.77 || d > 1.20) discard;
	vec2 step_px = vec2(1.45) / VIEWPORT_SIZE;
	vec3 color = texture(screen, SCREEN_UV).rgb * 0.2;
	for (int i = 0; i < 8; i++) {
		float angle = float(i) * 0.78539816;
		color += texture(screen, SCREEN_UV + vec2(cos(angle), sin(angle)) * step_px).rgb * 0.1;
	}
	ALBEDO = color;
	ALPHA = smoothstep(0.77, 0.91, d) * (1.0 - smoothstep(1.06, 1.20, d));
}
