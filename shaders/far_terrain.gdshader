shader_type spatial;
render_mode cull_back;
// The whole Surface far away (FarTerrain): one coarse mesh of the baked heights,
// coloured by the world map, so the land runs on to the horizon past the
// voxel terrain. Inside `near_radius` of the camera (where real voxels are
// loaded) it sinks out of sight beneath them; at the edge of that ring it
// rises to meet the real ground a little below it.

uniform sampler2D map_color : source_color, filter_linear_mipmap, repeat_disable;
uniform float near_radius = 128.0;
uniform float world_size = 4096.0;
uniform float sink = 1.2;   // metres under the real ground, so voxels always win

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = length(wp.xz - CAMERA_POSITION_WORLD.xz);
	float hide = 1.0 - smoothstep(near_radius * 0.82, near_radius * 1.02, d);
	VERTEX.y -= sink + hide * 60.0;
	UV = wp.xz / world_size + 0.5;
}

void fragment() {
	vec3 c = texture(map_color, UV).rgb;
	ALBEDO = c * 0.92;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
