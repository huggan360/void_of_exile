shader_type canvas_item;
render_mode unshaded;
// One layered art plate of the launch cinematic. Every layer is drawn by the
// same CanvasItem, so this mask applies to the whole plate: it opens as a soft
// circle (in pixels) around `reveal_center`, the light the camera dives into.
uniform vec2 reveal_center = vec2(800.0, 450.0);
uniform float reveal_radius = 100000.0;
uniform float reveal_soft = 160.0;
uniform float exposure = 1.0;
uniform float flash = 0.0;
uniform vec2 screen_size = vec2(1600.0, 900.0);

void fragment() {
	vec4 art = texture(TEXTURE, UV) * COLOR;
	float d = distance(FRAGCOORD.xy, reveal_center);
	float mask = 1.0 - smoothstep(reveal_radius - reveal_soft, reveal_radius, d);
	// Cinematic grade: lift the glow points, keep the shadows deep.
	vec3 c = art.rgb * exposure;
	vec2 sv = FRAGCOORD.xy / screen_size - 0.5;
	c *= 1.0 - smoothstep(0.35, 0.85, length(sv * vec2(1.0, 1.2))) * 0.45;
	float rim = 1.0 - smoothstep(0.0, reveal_soft * 1.2, abs(d - reveal_radius + reveal_soft * 0.5));
	c += flash * mix(vec3(1.0, 0.99, 0.95), vec3(0.776, 0.961, 0.4), 0.35) * rim * rim;
	COLOR = vec4(c, art.a * mask);
}
