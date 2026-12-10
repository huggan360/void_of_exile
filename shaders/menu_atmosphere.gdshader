shader_type canvas_item;
render_mode unshaded;
// Subtle drifting light over authored game art. No screen read or geometry rebuild.
void fragment() {
	vec2 uv = UV;
	uv += vec2(sin(TIME * 0.035), cos(TIME * 0.028)) * 0.0015;
	vec4 art = texture(TEXTURE, clamp(uv, vec2(0.002), vec2(0.998)));
	float left_shade = 0.72 * (1.0 - smoothstep(0.0, 0.55, UV.x));
	float bottom_shade = smoothstep(0.55, 1.0, UV.y) * 0.3;
	float vignette = smoothstep(0.25, 0.8, distance(UV, vec2(0.6, 0.4))) * 0.2;
	art.rgb *= 1.0 - max(left_shade, bottom_shade) - vignette;
	COLOR = art;
}
