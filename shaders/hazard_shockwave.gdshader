shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A ring of light racing outwards along the floor where a blast went off.
// `wave` is the ring's radius as a share of the quad's half size.

uniform vec4 tint : source_color = vec4(1.0, 0.3, 0.2, 1.0);
uniform float wave = 0.3;
uniform float intensity = 1.0;
uniform float thickness = 0.08;

void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	// Everything fades well inside the quad, so its square edge never shows.
	float keep = 1.0 - smoothstep(0.8, 0.95, r);
	float ring = exp(-pow((r - wave) / thickness, 2.0));
	float inner = (1.0 - smoothstep(0.0, wave, r)) * 0.2;
	ALBEDO = (tint.rgb * (ring * 2.4 + inner) + vec3(1.0) * ring * 0.8) * intensity * keep;
}
