shader_type canvas_item;
render_mode unshaded;
// One layered art plate of the launch cinematic. Every layer is drawn by the
// same CanvasItem, so this mask applies to the whole plate: it opens as a soft
// circle (in pixels) around `reveal_center`, the light the camera dives into.
uniform vec2 reveal_center = vec2(800.0, 450.0);
uniform float reveal_radius = 100000.0;
uniform float reveal_soft = 160.0;
uniform float exposure = 1.0;
// Below 1 lifts the shadows of a dark picture and keeps its highlights.
uniform float lift = 1.0;
// How much the edges darken (the intro plates carry their own light: 0).
uniform float vignette = 0.28;
uniform float flash = 0.0;
uniform vec2 screen_size = vec2(1600.0, 900.0);

void fragment() {
	// COLOR already holds the texture times the modulate: sampling TEXTURE
	// again would square every pixel (a ~2.0 gamma, far too dark).
	vec4 art = COLOR;
	float d = distance(FRAGCOORD.xy, reveal_center);
	float mask = 1.0 - smoothstep(reveal_radius - reveal_soft, reveal_radius, d);
	// Cinematic grade: lift the glow points, keep the shadows deep.
	vec3 c = pow(max(art.rgb, vec3(0.0)), vec3(lift)) * exposure;
	// Keep colour in the lifted shadows instead of a milky grey.
	c = mix(vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), c, 1.0 + (1.0 - lift) * 0.6);
	vec2 sv = FRAGCOORD.xy / screen_size - 0.5;
	c *= 1.0 - smoothstep(0.4, 0.9, length(sv * vec2(1.0, 1.2))) * vignette;
	float rim = 1.0 - smoothstep(0.0, reveal_soft * 1.2, abs(d - reveal_radius + reveal_soft * 0.5));
	c += flash * mix(vec3(1.0, 0.99, 0.95), vec3(0.776, 0.961, 0.4), 0.35) * rim * rim;
	COLOR = vec4(c, art.a * mask);
}
