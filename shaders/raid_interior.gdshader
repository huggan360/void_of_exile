shader_type spatial;
#include "res://shaders/include/roof_cut.gdshaderinc"
uniform float glow = 0.0;
uniform bool leaves = false;
uniform bool display_piece = false;
uniform bool firefly = false;
varying vec3 world;
varying vec2 face;
varying flat vec2 extent;
varying flat float seed;

// Local coordinates keep detail attached to moving gears and bookcases.
float mottling(vec2 p) {
	vec3 v = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}
void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 local = VERTEX * size;
	extent = abs(NORMAL.y) > 0.5 ? size.xz : (abs(NORMAL.x) > 0.5 ? size.zy : size.xy);
	face = abs(NORMAL.y) > 0.5 ? local.xz : (abs(NORMAL.x) > 0.5 ? local.zy : local.xy);
	seed = float(INSTANCE_ID % 523);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (firefly) {
		float t = TIME + MODEL_MATRIX[3].x * 3.0;
		VERTEX.xyz += vec3(sin(t * 0.6), cos(t), sin(t * 0.7)) * 4.0;
	}
	if (leaves) VERTEX.x += sin(TIME * 1.1 + world.x * 0.7 + world.z) * 0.025 * max(0.0, VERTEX.y);
}
void fragment() {
	float rim = 1.0;
	if (!IN_SHADOW_PASS) {
		// In shoulder view a wall or a tall prop can sit between the lens
		// and the character. Keep the far side of the room and its roof.
		if (roof_cut.z < 0.5 && see_through.z > 0.0) {
			float d = distance(FRAGCOORD.xy, see_through.xy) / see_through.z;
			float front = smoothstep(0.4, 1.25, see_through.w + VERTEX.z);
			float fade = max(1.0 - smoothstep(0.33, 1.05, -VERTEX.z),
				front * (1.0 - smoothstep(0.42, 1.2, d)));
			if (section_noise(FRAGCOORD.xy) < fade) discard;
		}
		if (!display_piece) {
			rim = cut_roof(world, FRAGCOORD.xy, -VERTEX.z);
		} else if (roof_cut.z > 0.5 && -VERTEX.z < see_through.w && see_through.z > 0.0) {
			float d = distance(FRAGCOORD.xy, see_through.xy) / see_through.z;
			if (section_noise(FRAGCOORD.xy) < 1.0 - smoothstep(0.22, 0.48, d)) discard;
		}
	}
	int finish = int(round(COLOR.a * 3.0));
	vec2 grain_axis = extent.x < extent.y ? face.yx : face;
	float pixel = length(fwidth(face));
	vec2 border = extent * 0.5 - abs(face);
	float edge = min(border.x, border.y);
	float clarity = 1.0 - smoothstep(0.035, 0.115, pixel);
	float worn = (1.0 - smoothstep(0.0, 0.032, edge)) * clarity;
	float flake = mottling(floor(face * 7.0) + seed);
	float pattern = mix(0.89, 1.1, flake);
	if (finish == 1) {
		vec2 grain = floor(grain_axis * vec2(2.5, 24.0));
		pattern = 0.91 + 0.16 * flake + (mottling(grain + seed) - 0.5) * 0.34 * clarity;
	} else if (finish == 2) {
		vec2 threads = floor(face * 18.0);
		pattern = 0.96 + 0.08 * flake + (mod(threads.x + threads.y, 2.0) - 0.5) * 0.17 * clarity;
	} else if (finish == 3) {
		pattern = 0.98 + flake * 0.04;
		worn *= 1.8;
	}
	// The palette is authored in sRGB. Preserve bright accents while
	// restoring the deeper timber, moss and stone midtones.
	vec3 pigment = mix(COLOR.rgb, COLOR.rgb * COLOR.rgb, glow > 0.0 ? 0.0 : 0.72);
	vec3 col = pigment * (pattern + worn * 0.32);
	ALBEDO = col * rim;
	ROUGHNESS = 0.85;
	EMISSION = col * (0.17 + glow * (firefly ? 1.0 + sin(TIME * 2.0 + world.x) : 1.0)) * (0.9 + 0.1 * sin(TIME * 3.0 + world.x + world.z));
}
