shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
// A small health bar over an enemy (EnemyHealthBar): always facing the camera,
// a dark outlined trough with cut corners, the health in red with a light top
// edge, and a pale trail of the damage just taken. One material for all;
// each bar sets its own values.
instance uniform float fill = 1.0;
instance uniform float trail = 1.0;
instance uniform float alpha = 1.0;
uniform vec2 size = vec2(1.1, 0.14);

void vertex() {
	// Billboard: keep the position, face the camera.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * size;  // metres across the bar
	float edge = 0.03;
	// Cut corners: drop the triangles at each end.
	float cut = size.y * 0.45;
	float corner = min(p.x, size.x - p.x) + min(p.y, size.y - p.y);
	if (corner < cut * 0.5) discard;
	bool border = p.x < edge || p.x > size.x - edge || p.y < edge || p.y > size.y - edge || corner < cut * 0.5 + edge;
	float x = (p.x - edge) / (size.x - edge * 2.0);
	vec3 col = vec3(0.05, 0.04, 0.07);
	float a = 0.82;
	if (border) {
		col = vec3(0.01, 0.01, 0.02);
		a = 1.0;
	} else if (x < fill) {
		float v = 1.0 - (p.y - edge) / (size.y - edge * 2.0);  // 1 at the top
		col = mix(vec3(0.32, 0.01, 0.03), vec3(0.78, 0.04, 0.07), smoothstep(0.0, 0.7, v));
		col += vec3(0.25, 0.08, 0.06) * step(0.8, v);
		a = 1.0;
	} else if (x < trail) {
		col = vec3(1.0, 0.88, 0.75);
		a = 0.9;
	}
	ALBEDO = col;
	ALPHA = a * alpha;
}
