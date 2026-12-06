shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A lotus of healing light (MagicEffects.heal): two rings of glassy petals
// that open from a bud, glow from their hearts out to bright rims with a
// shimmer of rainbow film, then fade as the healing rises out of them.
// The petals are bent into shape here: COLOR.r = petal angle (0..1),
// COLOR.g = ring (0 inner, 1 outer), UV.x across the petal, UV.y along it.
uniform vec3 tint : source_color = vec3(0.35, 1.0, 0.62);
uniform vec3 heart : source_color = vec3(1.0, 0.92, 0.6);
uniform float phase = 0.0;   // 0 bud .. 1 gone
uniform float size = 1.0;

varying float ring;

void vertex() {
	ring = COLOR.g;
	float bloom = smoothstep(0.0, 0.35, phase);
	float angle = COLOR.r * 6.2831853 + ring * 0.3927;
	float len = mix(0.75, 1.05, ring) * size;
	float tilt = mix(0.12, mix(0.85, 1.2, ring), bloom);   // radians out from upright
	float v = UV.y;
	float across = (UV.x - 0.5) * 2.0 * sin(3.14159 * v) * mix(0.28, 0.36, ring) * size;
	float cup = sin(3.14159 * v) * 0.12 * size;
	vec3 out_dir = vec3(cos(angle), 0.0, sin(angle));
	vec3 side = vec3(-sin(angle), 0.0, cos(angle));
	vec3 along = out_dir * sin(tilt) + vec3(0.0, cos(tilt), 0.0);
	VERTEX = along * v * len - out_dir * cup * cos(tilt) + side * across + vec3(0.0, 0.05, 0.0);
	VERTEX *= mix(0.6, 1.0, bloom);
}

void fragment() {
	float v = UV.y;
	float x = abs(UV.x - 0.5) * 2.0;
	float rim = smoothstep(0.55, 1.0, x) + smoothstep(0.85, 1.0, v);
	float vein = exp(-x * 14.0) * (1.0 - v);
	vec3 film = 0.5 + 0.5 * cos(6.2831853 * (v * 0.8 + x * 0.4 + TIME * 0.2 + vec3(0.0, 0.33, 0.67)));
	float fade = smoothstep(0.0, 0.1, phase) * (1.0 - smoothstep(0.65, 1.0, phase));
	vec3 col = mix(heart * 1.6, tint, smoothstep(0.0, 0.6, v)) * (0.35 + 0.4 * (1.0 - v))
			+ tint * rim * 1.3 + film * rim * 0.4 + heart * vein * 1.4;
	ALBEDO = col * fade * (ring > 0.5 ? 0.85 : 1.0);
}
