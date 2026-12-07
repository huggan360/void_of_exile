shader_type spatial;
render_mode cull_back;
// Far stand-ins (FarTerrain): blocky voxel trees (a dark trunk under the
// instance's canopy colour, lighter on top) or, with `houses`, plain houses in
// the instance's colour. Each instance shows only between near_cut and far_cut
// metres from the camera, measured for itself, so it never stands inside the
// real trees and houses nearby.

uniform vec3 trunk : source_color = vec3(0.3, 0.22, 0.16);
uniform bool houses = false;
uniform float near_cut = 190.0;
uniform float far_cut = 1700.0;

varying float local_y;

void vertex() {
	local_y = VERTEX.y;
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float d = length(origin.xz - CAMERA_POSITION_WORLD.xz);
	// Grow in from nothing over 25 m past near_cut, so the hand-over is soft.
	float show = smoothstep(near_cut, near_cut + 25.0, d) * (1.0 - step(far_cut, d));
	VERTEX *= show;
}

void fragment() {
	vec3 canopy = COLOR.rgb;
	float up = clamp(dot((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz, vec3(0.0, 1.0, 0.0)), -1.0, 1.0);
	vec3 col = houses ? canopy * (0.85 + 0.15 * up) : (local_y < 2.4 ? trunk : canopy * (0.82 + 0.22 * up));
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
