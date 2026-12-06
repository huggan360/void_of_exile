shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// Rimeheart's compact rolling form. The Battle pack's noisy blue ribbons
// wrap this cobalt heart; fast whorls make its spin readable on a sphere.
#include "res://shaders/fire_common.gdshaderinc"
varying vec3 direction;
void vertex() {
	direction = normalize(VERTEX);
	VERTEX *= 1.0 + sin(TIME * 13.0 + VERTEX.y * 6.0) * 0.015;
}
void fragment() {
	vec3 d = normalize(direction);
	float longitude = atan(d.z, d.x);
	float roll = longitude * 3.0 + d.y * 9.0 - TIME * 28.0;
	float noise = fx_fbm3(d * 3.0 + vec3(TIME * 0.4, -TIME * 1.7, 0.0));
	float streak = pow(max(sin(roll + noise * 5.0), 0.0), 12.0);
	float rim = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 2.2);
	vec3 blue = mix(vec3(0.005, 0.018, 0.15), vec3(0.015, 0.16, 0.7), noise);
	blue += vec3(0.02, 0.45, 1.0) * rim * 1.8;
	blue += mix(vec3(0.015, 0.3, 0.9), vec3(0.45, 0.9, 1.0), streak) * streak * 1.4;
	ALBEDO = blue;
}
