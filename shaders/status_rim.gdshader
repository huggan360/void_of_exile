shader_type spatial;
// A status on a voxel body (material_overlay): a soft glowing rim in the
// status colour, faint bands of light climbing the body, a gentle pulse.
// `fill` washes the whole body a little (ice frosts it). Additive, so the
// character always stays recognisable.
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.5, 0.8, 1.0, 1.0);
uniform float glow = 2.2;        // rim brightness (over 1 blooms)
uniform float fill = 0.0;        // whole-body wash 0..1
uniform float bands = 0.35;      // climbing light bands
uniform float band_speed = 0.7;  // + up, - down (debuffs sink)
uniform float pulse = 0.25;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 3.0);
	float breathe = 1.0 - pulse + pulse * (0.5 + 0.5 * sin(TIME * 3.2));
	float y = world.y * 2.6 - TIME * band_speed;
	float band = smoothstep(0.85, 1.0, fract(y)) * (0.6 + 0.4 * sin(world.x * 3.0 + world.z * 2.0 + TIME));
	// Additive: it only lights the body up, its own colours stay readable.
	float light = (rim * 0.55 + band * bands + fill * 0.45) * breathe;
	ALBEDO = tint.rgb * light * glow * 0.5;
}
