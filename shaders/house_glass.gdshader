shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never, specular_schlick_ggx;
// The fellowship houses' window panes (FellowshipHouse): clear glass with a
// faint sky-blue cast and a bright edge reflection, so you see into the rooms
// by day; at night they glow in the house's window colour (`tint`), like
// lamplight behind them (`night` 0..1, set by the house from DayNight).

instance uniform vec4 tint = vec4(1.0);
instance uniform float night = 0.0;

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 3.0);
	ALBEDO = mix(vec3(0.72, 0.86, 0.95), tint.rgb, night * 0.6);
	ROUGHNESS = 0.05;
	SPECULAR = 0.85;
	METALLIC = 0.0;
	EMISSION = tint.rgb * night * 1.1;
	ALPHA = clamp(0.14 + fresnel * 0.55 + night * 0.45, 0.0, 0.92);
}
