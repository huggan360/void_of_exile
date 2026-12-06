// Glass helpers for the shield shaders: the world behind bent by `off` and
// split into colour by `split`, blurred by `blur`; and a sharp highlight.
// The shader must declare `screen_tex` (hint_screen_texture) before including.

vec3 shield_behind(vec2 screen_uv, vec2 off, float split, float blur) {
	return vec3(textureLod(screen_tex, screen_uv - off * (1.0 + split), blur).r,
			textureLod(screen_tex, screen_uv - off, blur).g,
			textureLod(screen_tex, screen_uv - off * (1.0 - split), blur).b);
}

float shield_spec(vec3 view, vec3 normal, float sharp) {
	return pow(max(dot(reflect(-view, normal), normalize(vec3(-0.35, 0.75, 0.55))), 0.0), sharp);
}
