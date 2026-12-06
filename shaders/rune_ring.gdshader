shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A ring of runes turning round the shield like a gyroscope (MagicShield):
// a band of light with bright rails along both edges, glyphs written round it
// in light, and a pulse of energy racing round. Drawn on an open cylinder
// (UV.x round it, UV.y across the band). `style` 2 (plasma) burns and
// crackles, 1 (hex) uses clean tech marks instead of glyphs.
#include "res://shaders/hazard_runes.gdshaderinc"

uniform vec3 ring_color : source_color = vec3(0.4, 0.7, 1.0);
uniform vec3 glyph_color : source_color = vec3(0.85, 0.95, 1.0);
uniform float intensity = 1.0;
uniform float glyphs = 28.0;     // glyphs round the ring
uniform float flow = 1.0;        // speed of the racing pulse
uniform int style = 0;
uniform float seed = 0.0;

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float rails = hz_band(v, 0.0, 0.1, 0.04) + hz_band(v, 0.9, 1.0, 0.04);
	float body = hz_band(v, 0.1, 0.9, 0.05);
	float cell_pos = u * glyphs;
	float cell = floor(cell_pos);
	vec2 cuv = vec2(fract(cell_pos), (v - 0.2) / 0.6);
	float mark = 0.0;
	if (cuv.y > 0.0 && cuv.y < 1.0) {
		if (style == 1) {
			// Tech: short bars and dots, like a readout.
			float bar = hz_band(cuv.y, 0.35, 0.65, 0.04) * step(0.3, hz_hash(vec2(cell, seed)));
			mark = bar * hz_band(cuv.x, 0.2, 0.8, 0.04);
		} else {
			mark = hz_rune(cuv, cell + seed * 17.0);
		}
	}
	// A pulse of light racing round, and a slow shimmer.
	float pulse = pow(0.5 + 0.5 * sin((u * 6.2831853 - TIME * 3.0 * flow) * 2.0), 12.0);
	float shimmer = hz_noise(vec2(u * 40.0 + TIME * 2.0, v * 3.0));
	vec3 col = ring_color * (rails * 1.6 + body * (0.12 + 0.15 * shimmer) + pulse * body * 1.2)
			+ glyph_color * mark * (1.1 + pulse * 1.5);
	if (style == 2) {
		float crackle = 1.0 - smoothstep(0.0, 0.06, abs(hz_noise(vec2(u * 60.0 - TIME * 8.0, v * 4.0 + TIME * 3.0)) - 0.5));
		col += mix(ring_color, vec3(1.0, 0.9, 0.8), 0.5) * crackle * body * 1.6;
	}
	ALBEDO = col * intensity;
}
