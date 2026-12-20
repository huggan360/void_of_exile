shader_type spatial;
#include "res://shaders/include/roof_cut.gdshaderinc"
uniform float glow = 0.0;
uniform bool leaves = false;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (leaves) VERTEX.x += sin(TIME * 1.1 + world.x * 0.7 + world.z) * 0.025 * max(0.0, VERTEX.y);
}
void fragment() {
	float rim = 1.0;
	if (!IN_SHADOW_PASS) rim = cut_roof(world, FRAGCOORD.xy, -VERTEX.z);
	vec3 cell = floor(world * 4.0);
	float grain = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	vec3 col = COLOR.rgb * (0.90 + grain * 0.18);
	ALBEDO = col * rim;
	ROUGHNESS = 0.85;
	EMISSION = col * glow * (0.9 + 0.1 * sin(TIME * 3.0 + world.x + world.z));
}
