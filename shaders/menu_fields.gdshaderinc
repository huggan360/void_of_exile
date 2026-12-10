// Three broad color fields. No photographic surface or painted scenery.
vec3 menu_fields(vec2 uv) {
	float diagonal = uv.x + uv.y * 0.22;
	vec3 graphite = vec3(0.16, 0.18, 0.19);
	vec3 lime = vec3(0.776, 0.961, 0.4);
	vec3 ivory = vec3(0.91, 0.925, 0.89);
	vec3 color = diagonal > 1.08 ? ivory : diagonal > 0.94 ? lime : graphite;
	return color * (0.97 + 0.03 * (1.0 - uv.y));
}
