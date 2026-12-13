shader_type canvas_item;
// Round minimap: a smooth 2D picture of the world (one texel per block,
// painted once as you explore, filtered smooth) that slides and turns
// underneath the arrow. It is see-through: the world behind shows blurred
// through it, and a thin glass rim rings it. Unexplored ground fades dark.

uniform sampler2D map_tex : filter_linear, repeat_disable;
uniform sampler2D explored_tex : filter_linear, repeat_disable;
uniform vec2 map_origin;      // world x/z of texel (0, 0)
uniform float map_size = 512.0;
uniform vec2 center;          // world x/z at the middle of the minimap
uniform float view_radius = 40.0;  // blocks from the middle to the map's edge
uniform float rotation = 0.0;
uniform float art_pixels = 70.0;   // kept for the space map and older callers
uniform vec3 unexplored : source_color = vec3(0.04, 0.045, 0.08);
uniform float map_edge = 0.971591;  // narrow glass rim
uniform float opacity = 0.86;       // how much map covers the blurred world behind
// Past the map's edge: the open sea carries on (the Surface), else dark.
uniform bool sea_outside = false;
uniform vec3 sea_color : source_color = vec3(0.13, 0.3, 0.5);
// In a town: a top-down picture of its buildings (WorldMap3D.city_picture),
// laid over the map with a soft shadow, fading in as you arrive.
uniform sampler2D city_tex : filter_linear_mipmap, repeat_disable;
uniform vec2 city_origin;
uniform float city_size = 1.0;
uniform float city_fade = 0.0;
#include "res://shaders/minimap_frame.gdshaderinc"

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float aa = max(fwidth(r), 1e-4);
	if (r > 1.0) {
		discard;
	}
	vec3 back = textureLod(frame_screen, SCREEN_UV, 3.6).rgb;
	vec3 rim;
	minimap_rim(vec2(1.0, 0.0), map_edge, SCREEN_UV, rim);

	float c = cos(rotation);
	float s = sin(rotation);
	vec2 q = p / map_edge;
	vec2 world = center + vec2(q.x * c - q.y * s, q.x * s + q.y * c) * view_radius;
	vec2 uv = (world - map_origin) / map_size;
	vec3 color = texture(map_tex, uv).rgb;
	float explored = texture(explored_tex, uv).r;
	bool outside = any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)));
	if (outside) {
		explored = 0.0;
	}
	if (outside && sea_outside) {
		color = sea_color;
		explored = 1.0;
	}
	color = mix(unexplored, color, smoothstep(0.2, 0.55, explored));
	if (city_fade > 0.001) {
		vec2 cuv = (world - city_origin) / city_size;
		if (all(greaterThan(cuv, vec2(0.0))) && all(lessThan(cuv, vec2(1.0)))) {
			vec4 b = texture(city_tex, cuv);
			float shade = texture(city_tex, cuv - vec2(1.6, 1.6) / city_size).a;
			color *= 1.0 - shade * 0.35 * city_fade;
			color = mix(color, b.rgb, b.a * city_fade);
		}
	}
	// Rich, vivid colours (like the world map): more saturation and a little contrast.
	float lum = dot(color, vec3(0.299, 0.587, 0.114));
	color = clamp((mix(vec3(lum), color, 1.3) - 0.45) * 1.1 + 0.48, 0.0, 1.0);
	// Darker towards the rim, so markers on it read.
	color *= 1.0 - smoothstep(map_edge * 0.75, map_edge, r) * 0.1;
	color = mix(back, color, opacity);

	// Map to the narrow gray glass rim, blended smooth.
	float to_rim = smoothstep(map_edge - aa, map_edge + aa, r);
	color = mix(color, rim, to_rim);
	COLOR = vec4(color, 1.0 - smoothstep(1.0 - aa, 1.0, r));
}
