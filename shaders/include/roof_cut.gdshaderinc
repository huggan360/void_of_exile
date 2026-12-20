// Shared overhead section. x = height, y = window multiplier, z = enabled,
// w = dark cut-edge width in metres. Cameras retain complete shadow casters.
global uniform vec4 see_through;
global uniform vec4 roof_cut;

float cut_roof(vec3 world, vec2 frag, float depth) {
	if (roof_cut.z < 0.5 || see_through.z <= 0.0) return 1.0;
	float radius = see_through.z * roof_cut.y;
	// The expanded existing window reveals the player's surrounding room.
	bool section = distance(frag, see_through.xy) < radius && depth < see_through.w + 24.0;
	if (!section) return 1.0;
	if (world.y > roof_cut.x) discard;
	return mix(0.38, 1.0, smoothstep(0.0, roof_cut.w, roof_cut.x - world.y));
}
