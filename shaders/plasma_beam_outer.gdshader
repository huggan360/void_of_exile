shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The plasma round a beam (MagicBeam): ragged, twisting tongues of energy
// racing out along it, burning from a deep tertiary colour through the spell's
// colour to white, torn at the edges; thin lightning filaments crackle and jump
// through it, and the whole sheath writhes. `open` runs it out from the caster.
#include "res://shaders/fire_common.gdshaderinc"

uniform vec3 primary_color : source_color = vec3(0.85, 0.97, 1.0);
uniform vec3 secondary_color : source_color = vec3(0.3, 0.7, 1.0);
uniform vec3 tertiary_color : source_color = vec3(0.05, 0.15, 0.6);
uniform float intensity = 1.0;
uniform float open = 1.0;
uniform float beam_length = 9.0;
uniform float speed = 1.0;

varying float along;
varying vec2 tube;

void vertex() {
	along = VERTEX.y + 0.5;
	tube = normalize(VERTEX.xz + vec2(0.0001));
	float t = TIME * speed;
	float writhe = fx_noise2(vec2(along * beam_length * 0.8 - t * 6.0, atan(VERTEX.z, VERTEX.x) * 1.5)) - 0.5;
	float taper = smoothstep(0.0, 0.06, along) * (1.0 - smoothstep(0.9, 1.0, along) * 0.5);
	VERTEX.xz *= (1.0 + writhe * 0.55) * (0.35 + 0.65 * taper);
}

void fragment() {
	float t = TIME * speed;
	float around = UV.x;
	vec2 uv = vec2(around * 3.0 + along * beam_length * 0.35, along * beam_length * 0.9 - t * 9.0);
	vec2 warp = vec2(fx_fbm2(uv * 0.7), fx_fbm2(uv * 0.7 + vec2(5.3, 1.7))) - 0.5;
	float n = fx_fbm2(uv + warp * 1.6);
	float fine = fx_noise2(uv * 3.0 + warp * 2.0 - vec2(0.0, t * 6.0));
	float body = clamp(n * 1.2 + fine * 0.25 - 0.15, 0.0, 1.0);
	float facing = abs(dot(NORMAL, VIEW));
	// Lightning: a few thin lines winding round the sheath, flickering on and off.
	float jump = floor(t * 14.0);
	float bolt = 0.0;
	for (int k = 0; k < 3; k++) {
		float lane = fract(around * 3.0 + float(k) * 0.33 + along * beam_length * (0.25 + float(k) * 0.07) - t * (1.5 + float(k)));
		float jag = (fx_noise2(vec2(along * beam_length * 3.0 + jump * 3.1 + float(k) * 9.0, float(k))) - 0.5) * 0.35;
		bolt += (1.0 - smoothstep(0.0, 0.035, abs(lane - 0.5 - jag))) * step(0.35, fx_hash2(vec2(jump, float(k))));
	}
	vec3 col = mix(tertiary_color, secondary_color, smoothstep(0.1, 0.5, body));
	col = mix(col, primary_color, smoothstep(0.55, 0.9, body));
	float alpha = smoothstep(0.32, 0.62, body) * (0.35 + 0.65 * facing);
	float shown = 1.0 - smoothstep(open - 0.05, open + 0.01, along);
	vec3 light = col * alpha * 2.4 + mix(primary_color, vec3(1.0), 0.6) * bolt * 3.0;
	ALBEDO = light * intensity * shown * smoothstep(0.0, 0.03, along);
}
