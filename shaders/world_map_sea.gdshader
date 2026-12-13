shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque, specular_schlick_ggx;
// The open sea around the world map's terrain: the same deep blue as the
// terrain's sea at its border, fading away in a wide circle so the map melts
// into the menu behind it however far you zoom out.

uniform vec3 deep : source_color = vec3(0.03, 0.25, 0.52);
uniform vec2 land_center;
uniform float land_half = 2048.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float r = length(wpos.xz - land_center) / land_half;  // 1.41 at the land's corners
	ALBEDO = deep;
	ROUGHNESS = 0.55;
	SPECULAR = 0.25;
	ALPHA = 1.0 - smoothstep(1.45, 2.6, r);
}
