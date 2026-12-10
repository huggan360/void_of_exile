shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec2 bar_size = vec2(420.0, 21.0);
uniform float progress = 1.0;
uniform float trail = 1.0;
uniform vec4 fill_color : source_color = vec4(0.94, 0.4, 0.46, 1.0);
uniform vec4 highlight_color : source_color = vec4(1.0, 0.7, 0.75, 1.0);
uniform float shine = -1.0;
varying vec4 item_color;
void vertex() { item_color = COLOR; }
float rounded_mask(vec2 point, vec2 extent, float radius) {
	vec2 q = abs(point - extent * 0.5) - extent * 0.5 + vec2(radius);
	float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
	return 1.0 - smoothstep(-0.65, 0.65, d);
}
void fragment() {
	vec2 p = UV * bar_size;
	float radius = min(4.0, bar_size.y * 0.5);
	float silhouette = rounded_mask(p, bar_size, radius);
	float width = max(0.0, progress * bar_size.x);
	float ghost_width = max(width, trail * bar_size.x);
	float fill = width > 0.0 ? rounded_mask(p, vec2(width, bar_size.y), min(radius, width * 0.5)) : 0.0;
	float ghost = ghost_width > 0.0 ? rounded_mask(p, vec2(ghost_width, bar_size.y), min(radius, ghost_width * 0.5)) : 0.0;
	vec3 backdrop = textureLod(screen_tex, SCREEN_UV, 4.2).rgb;
	vec3 color = mix(backdrop, vec3(0.204,0.224,0.231), 0.68);
	color = mix(color, fill_color.rgb, ghost * 0.28);
	vec3 face = mix(fill_color.rgb * 0.86, highlight_color.rgb, (1.0 - UV.y) * 0.35);
	float sweep = shine >= 0.0 ? max(0.0, 1.0 - abs(UV.x - shine) * 9.0) * 0.1 : 0.0;
	color = mix(color, face + vec3(sweep), fill);
	COLOR = vec4(color, silhouette) * item_color;
}
