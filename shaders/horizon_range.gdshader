shader_type spatial;
render_mode cull_back, specular_disabled;
// The far mountain ranges round the Surface's sea (SurfaceHorizon): vertex
// coloured rock, forest and snow, lit by the sun and moon, and veiled in the
// sky's own haze by distance (FOG), so they stand soft on the horizon.

global uniform vec3 horizon_haze;
uniform float haze_near = 4000.0;
uniform float haze_far = 26000.0;
uniform float haze_min = 0.45;
uniform float haze_max = 0.9;

varying float dist;

void vertex() {
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.95;
	float k = mix(haze_min, haze_max, smoothstep(haze_near, haze_far, dist));
	FOG = vec4(horizon_haze, k);
}
