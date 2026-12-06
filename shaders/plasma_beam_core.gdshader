shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The white-hot heart of a plasma beam (MagicBeam): blinding where you look
// into it, coloured at its edge, with bulges of power pulsing out along it.
// `open` 0..1 runs it out from the caster.
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 primary_color : source_color = vec3(0.4, 0.8, 1.0);
uniform float intensity = 1.0;
uniform float open = 1.0;
uniform float beam_length = 9.0;

varying float along;

void vertex() {
	along = VERTEX.y + 0.5;
	float pulse = sin(along * beam_length * 2.4 - TIME * 28.0) * 0.18 + sin(along * beam_length * 0.9 - TIME * 11.0) * 0.12;
	VERTEX.xz *= 1.0 + pulse;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float shown = 1.0 - smoothstep(open - 0.04, open + 0.01, along);
	float tip = smoothstep(0.0, 0.015, along);
	vec3 col = mix(primary_color * 2.2, vec3(1.0, 0.98, 0.95) * 4.0, pow(facing, 1.5));
	ALBEDO = col * intensity * shown * tip;
}
