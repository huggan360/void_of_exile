shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;

group_uniforms Color;
uniform vec3 primary_color : source_color;
uniform vec3 secondary_color : source_color;
uniform vec3 tertiary_color : source_color;
uniform float emission : hint_range(0.0, 10.0, 0.01) = 3.0;

group_uniforms Noise;
uniform sampler2D noise_texture;
uniform float noise_twist = 3.0;
uniform vec2 scroll_speed = vec2(0.0, 1.0);
uniform float beam_length = 4.0;

group_uniforms Pulse;
uniform float pulse_speed = 30.0;
uniform float pulse_strength = 0.05;
uniform float pulse_frequency = 30.0;

group_uniforms General;
uniform float open_amount : hint_range(0.0, 1.0, 0.01) = 1.0;
uniform float speed_scale : hint_range(0.0, 1.0, 0.01) = 1.0;

group_uniforms Transparency;
uniform float edge_softness : hint_range(0.0, 1.0, 0.01) = 0.5;

void vertex() {
	float pulse_base = UV.y;
	float pulse = sin((pulse_base * pulse_frequency) - (TIME*speed_scale) * pulse_speed) * pulse_strength;
	VERTEX += (NORMAL * pulse);
}

void fragment() {
	vec2 uv = UV * vec2(2.0, beam_length * 0.65);
	uv.x += UV.y * noise_twist;
	uv.x += sin(UV.y * beam_length * 1.3 - TIME * 3.0) * 0.12;
	uv -= (vec2((TIME*speed_scale)) * scroll_speed);
	
	float broad = texture(noise_texture, uv).r;
	float noise = mix(broad, texture(noise_texture, uv * 2.3 + broad * 0.3).r, 0.3);
	vec3 color = mix(tertiary_color, secondary_color, smoothstep(0.2, 0.55, noise));
	color = mix(color, primary_color, smoothstep(0.62, 0.85, noise));
	
	ALBEDO = color * emission;
	
	float alpha = noise;
	float open_mask = UV.y*1.0;
	open_mask = clamp(1.0 - smoothstep(open_amount - 0.1, open_amount + 0.1, open_mask), 0.0, 1.0);
	alpha *= open_mask;
	alpha = smoothstep(0.7 - (edge_softness * 0.7), 0.7 + (edge_softness * 0.3), alpha);
	
	ALPHA = alpha;
}

