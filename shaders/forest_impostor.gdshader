shader_type spatial;
render_mode skip_vertex_transform, cull_disabled;
// Directional captures of the actual voxel models; far trees are two
// triangles, with 8 bearings and 3 elevations per species/biome atlas.
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 frames[24];
instance uniform vec2 lod_band = vec2(450.0, 2000.0);
varying float tree_distance;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - root;
	tree_distance = length(to_eye);
	vec3 direction = normalize(to_eye);
	float yaw = atan(MODEL_MATRIX[2].x, MODEL_MATRIX[2].z);
	float bearing = atan(direction.x, direction.z) - yaw;
	int column = int(floor(fract(bearing / TAU) * 8.0 + 0.5)) % 8;
	float elevation = asin(clamp(direction.y, -1.0, 1.0));
	int row = clamp(int(floor(elevation / radians(25.0) + 0.5)), 0, 2);
	vec4 bounds = frames[row * 8 + column];
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), direction));
	vec3 up = cross(direction, right);
	float scale = length(MODEL_MATRIX[1].xyz);
	vec2 plane = mix(bounds.xy, bounds.zw, VERTEX.xy + vec2(0.5));
	vec3 world = root + (right * plane.x + up * plane.y) * scale;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	// Baked face shading preserves volume; a canopy normal takes world light.
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(0.0, 1.0, 0.0) + direction * 0.35), 0.0)).xyz);
	UV = (UV + vec2(float(column), float(row))) / vec2(8.0, 3.0);
	if (tree_distance < lod_band.x - 12.0 || tree_distance > lod_band.y + 100.0) VERTEX = vec3(0.0);
}

void fragment() {
	float noise = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (noise >= smoothstep(lod_band.x - 12.0, lod_band.x + 12.0, tree_distance)) discard;
	if (noise < smoothstep(lod_band.y - 100.0, lod_band.y + 100.0, tree_distance)) discard;
	vec4 color = texture(atlas, UV);
	ALBEDO = color.rgb;
	ALPHA = color.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
}
