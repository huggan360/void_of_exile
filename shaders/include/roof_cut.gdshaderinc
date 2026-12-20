// Shared overhead section. x = height, y = window multiplier, z = enabled,
// w = cut-edge width in metres. Cameras retain complete shadow casters.
global uniform vec4 see_through;
global uniform vec4 roof_cut;

// All layers use the same screen-space threshold so overlapping roof boards
// fade as one surface and keep writing depth wherever they remain visible.
float section_noise(vec2 pixel) {
	return fract(52.9829189 * fract(dot(floor(pixel), vec2(0.06711056, 0.00583715))));
}

float cut_roof(vec3 world, vec2 frag, float depth) {
	if (roof_cut.z < 0.5 || see_through.z <= 0.0) return 1.0;
	float radius = see_through.z * roof_cut.y;
	float d = distance(frag, see_through.xy) / radius;
	float opening = (1.0 - smoothstep(0.81, 1.16, d))
		* (1.0 - smoothstep(21.0, 27.0, depth - see_through.w));
	if (world.y > roof_cut.x && opening > section_noise(frag)) discard;
	float band = 1.0 - smoothstep(0.0, roof_cut.w, abs(roof_cut.x - world.y));
	return 1.0 - 0.45 * opening * band;
}
