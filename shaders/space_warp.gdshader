shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Bends the light behind it and adds no colour of its own (SpaceWarp).
//   shape 0, lens:      a small black hole. The world behind is pulled in
//                       towards the middle and wound round it, so it squeezes
//                       into a bright rim and swirls; nothing at the edge.
//   shape 1, shockwave: a ring of bent light racing outwards (`wave` is its
//                       radius as a share of the quad's half size). The ring
//                       magnifies what it passes over, like a heat blast.
// `billboard` turns a QuadMesh to the camera; off, it lies in its mesh's own
// plane (a PlaneMesh on the floor for ground rings). The screen is read
// without mipmaps, so it costs one screen copy per frame and no blur chain.
// Materials use a very low render_priority: the warp draws first among the
// see-through things, so flames and sparks in front are never erased by it.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform int shape = 0;
uniform bool billboard = true;
uniform float bend = 0.3;          // how far light is bent, as a share of the radius
uniform float wave = 0.5;          // shockwave radius, share of the half size
uniform float thickness = 0.14;    // shockwave ring width, share of the half size
uniform float swirl = 1.6;         // lens: radians the middle is wound round
uniform float spin = 1.2;          // lens: how fast the winding turns
uniform float aberration = 0.1;    // red and blue part a little along the bend
uniform float intensity = 1.0;

varying vec3 rel_view;  // from the centre to this point, view space

void vertex() {
	if (billboard) {
		mat4 face = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = VIEW_MATRIX * face * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
				vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	}
	rel_view = (MODELVIEW_MATRIX * vec4(VERTEX, 0.0)).xyz;
}

vec2 turn(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float keep = 1.0 - smoothstep(0.78, 1.0, r);
	// This point's offset from the centre on screen (UV units), from its offset in view space.
	vec2 rel_uv = rel_view.xy * vec2(PROJECTION_MATRIX[0][0], -PROJECTION_MATRIX[1][1]) * 0.5 / max(-VERTEX.z, 0.05);
	float span = length(rel_uv) / max(r, 0.0001);  // the radius on screen
	vec2 out_dir = rel_uv / max(length(rel_uv), 0.00001);
	vec2 shift;
	if (shape == 0) {
		// Look further out the nearer the middle, so the world crowds into a rim,
		// and wind it round: stronger inside, turning slowly.
		float pull = bend * (1.0 / (r + 0.18) - 1.0 / 1.18) * (1.0 - r);
		float wind = swirl * pow(1.0 - min(r, 1.0), 2.0) + sin(TIME * spin + r * 6.0) * 0.12 * (1.0 - r);
		vec2 from_centre = turn(out_dir, wind) * (r + pull) * span;
		shift = from_centre - rel_uv;
	} else {
		// A lens ring: points just inside look outward, just outside look inward.
		float d = (r - wave) / max(thickness, 0.001);
		float lens = -d * exp(-d * d) * 1.6;
		float ripple = sin(r * 40.0 - TIME * 18.0) * 0.12 * exp(-d * d * 0.4);
		shift = out_dir * (lens + ripple) * bend * thickness * span * 4.0;
	}
	float k = keep * intensity;
	shift *= k;
	vec3 seen;
	seen.r = texture(screen_tex, SCREEN_UV + shift * (1.0 + aberration)).r;
	seen.g = texture(screen_tex, SCREEN_UV + shift).g;
	seen.b = texture(screen_tex, SCREEN_UV + shift * (1.0 - aberration)).b;
	ALBEDO = seen;
	// Fully opaque only where it bends; the untouched edge melts into the frame.
	ALPHA = clamp(k * 1.5, 0.0, 1.0);
}
