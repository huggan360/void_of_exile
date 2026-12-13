shader_type canvas_item;
// The world map fades out at its edges into the menu's glass behind it.
uniform float edge = 0.09;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 d = min(UV, 1.0 - UV);
	float fade = smoothstep(0.0, edge, d.x) * smoothstep(0.0, edge * 1.5, d.y);
	COLOR = vec4(c.rgb, c.a * fade);
}
