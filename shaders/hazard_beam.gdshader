shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A boss beam while it burns (HazardLook): a white-hot core, coloured glow,
// energy flowing along it. Drawn on two crossed sheets so it reads from any angle.
// UV.x runs along the beam, UV.y across the sheet.

uniform vec4 tint : source_color = vec4(1.0, 0.3, 0.2, 1.0);
uniform float intensity = 1.0;
uniform float length_m = 10.0;
uniform float soft_top = 0.0;  // curtains fade towards their top edge

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	float across = abs(UV.y - 0.5) * 2.0;
	if (soft_top > 0.5) across = 1.0 - UV.y;  // a curtain: bright at the floor
	float core = exp(-across * across * 22.0);
	float glow = exp(-across * across * 3.5);
	float m = UV.x * length_m;
	float flow = noise(vec2(m * 0.9 - TIME * 16.0, UV.y * 4.0));
	float streak = smoothstep(0.62, 1.0, noise(vec2(m * 0.3 - TIME * 24.0, UV.y * 9.0)));
	float ends = smoothstep(0.0, 0.02, UV.x) * (1.0 - smoothstep(0.98, 1.0, UV.x));
	float flicker = 0.88 + 0.12 * noise(vec2(TIME * 30.0, 0.0));
	vec3 col = tint.rgb * (glow * 0.9 + flow * glow * 0.8 + streak * glow * 1.2) * 1.8 + vec3(1.0, 0.97, 0.92) * core * 2.2;
	ALBEDO = col * intensity * ends * flicker;
}
