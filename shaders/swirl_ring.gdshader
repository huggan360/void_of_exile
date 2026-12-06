shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A whirling ring of energy (MagicBeam's emitter, casting circles): a bright
// comet arc chasing round a faint ring, wisps peeling off it. Drawn on a torus;
// the arc's angle comes from the torus's position round its centre.
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 ring_color : source_color = vec3(0.4, 0.8, 1.0);
uniform float intensity = 1.0;
uniform float spin = 5.0;
uniform float arcs = 2.0;
uniform float seed = 0.0;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float ang = atan(local_pos.z, local_pos.x) / 6.2831853 + 0.5;
	float head = fract(ang * arcs - TIME * spin * 0.15 + seed);
	float comet = pow(head, 6.0) * (1.0 - smoothstep(0.96, 1.0, head));
	float wisps = smoothstep(0.55, 0.9, fx_noise2(vec2(ang * 40.0 + seed * 9.0, TIME * 3.0)));
	float facing = abs(dot(NORMAL, VIEW));
	vec3 col = ring_color * (0.15 + comet * 3.2 + wisps * comet * 1.5) + vec3(1.0) * pow(comet, 3.0) * 2.5;
	ALBEDO = col * intensity * (0.5 + 0.5 * facing);
}
