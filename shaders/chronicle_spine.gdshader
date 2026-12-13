shader_type canvas_item;
render_mode unshaded;
// The timeline's spine: a lime line of light where the story has been told,
// with pulses flowing toward the chapter being told now and a breathing spark
// there; a faint dashed grey line where it has not been told yet; fading out
// at both ends. Sizes in pixels along the rect.

uniform float length_px = 2000.0;
uniform float height_px = 48.0;
uniform float done_to = 0.0;
uniform float now_at = -1.0;
uniform vec4 accent : source_color = vec4(0.776, 0.961, 0.4, 1.0);
varying vec4 item_color;

void vertex() { item_color = COLOR; }

void fragment() {
	vec2 p = UV * vec2(length_px, height_px);
	float d = abs(p.y - height_px * 0.5);
	float ends = smoothstep(0.0, 160.0, p.x) * smoothstep(0.0, 160.0, length_px - p.x);
	// Ahead: dashed and quiet.
	float dash = step(0.45, fract(p.x / 16.0));
	float ahead = (1.0 - smoothstep(0.6, 1.4, d)) * dash * 0.32;
	vec3 col = vec3(0.78, 0.82, 0.8);
	float alpha = ahead;
	// Told: core, glow, and pulses travelling forward.
	float told = 1.0 - smoothstep(done_to - 6.0, done_to + 6.0, p.x);
	float core = 1.0 - smoothstep(1.0, 2.2, d);
	float glow = exp(-d / 5.5) * 0.45;
	float pulse = pow(0.5 + 0.5 * sin((p.x - TIME * 140.0) / 46.0), 10.0);
	float lit = (core + glow * (0.7 + 0.8 * pulse)) * told;
	col = mix(col, mix(accent.rgb, vec3(1.0, 1.0, 0.92), core * pulse * 0.6), clamp(lit * 2.0, 0.0, 1.0));
	alpha = max(alpha, clamp(lit, 0.0, 1.0));
	// The chapter being told now.
	if (now_at >= 0.0) {
		vec2 q = p - vec2(now_at, height_px * 0.5);
		float breathe = 0.75 + 0.25 * sin(TIME * 2.4);
		float spark = exp(-dot(q, q) / (220.0 * breathe)) * 0.8 + exp(-abs(q.y) / 3.0) * exp(-abs(q.x) / 60.0) * 0.4;
		col = mix(col, accent.rgb, clamp(spark, 0.0, 1.0));
		alpha = max(alpha, clamp(spark, 0.0, 1.0));
	}
	COLOR = vec4(col, alpha * ends) * item_color;
}
