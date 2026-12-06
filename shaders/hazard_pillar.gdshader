shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The column of light a blast circle throws up (HazardLook.blast): brightest at
// the floor and at its silhouette, streaks racing upwards, gone in half a second.

uniform vec4 tint : source_color = vec4(1.0, 0.3, 0.2, 1.0);
uniform float intensity = 1.0;
uniform float height = 7.0;

varying float rise;
varying float around;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	rise = VERTEX.y / height + 0.5;
	around = atan(VERTEX.z, VERTEX.x);
}

void fragment() {
	float fall = pow(1.0 - clamp(rise, 0.0, 1.0), 1.6);
	float edge = 1.0 - abs(dot(NORMAL, VIEW));
	float streaks = smoothstep(0.45, 1.0, noise(vec2(around * 5.0, rise * 5.0 - TIME * 9.0)));
	vec3 col = tint.rgb * (0.6 + 1.6 * edge * edge + streaks * 1.2) * fall + vec3(1.0) * pow(fall, 6.0) * 1.5;
	ALBEDO = col * intensity;
}
