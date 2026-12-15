shader_type spatial;
// A cloth mantle drawn from its simulated points (HeroCape): the mesh is a flat
// grid whose UV picks a spot between the points, so nothing is rebuilt per
// frame. The cape keeps the characters' voxel look: one texture pixel per
// voxel, sampled sharp, with the stepped hem cut out of the alpha.
render_mode cull_disabled;

const int MAX_POINTS = 128;
uniform sampler2D cape : source_color, filter_nearest_mipmap, repeat_disable;
uniform vec3 points[MAX_POINTS];
uniform int cols = 6;
uniform int rows = 7;
uniform vec2 pixels = vec2(10.0, 12.0);
uniform float glow = 0.0;  // the armour's glow (HeroCape.set_glow)
varying vec3 sheet_normal;

vec3 grid(vec2 uv) {
	vec2 f = clamp(uv, 0.0, 1.0) * vec2(float(cols - 1), float(rows - 1));
	ivec2 i = clamp(ivec2(floor(f)), ivec2(0), ivec2(cols - 2, rows - 2));
	vec2 t = f - vec2(i);
	vec3 a = points[i.y * cols + i.x];
	vec3 b = points[i.y * cols + i.x + 1];
	vec3 c = points[(i.y + 1) * cols + i.x];
	vec3 d = points[(i.y + 1) * cols + i.x + 1];
	return mix(mix(a, b, t.x), mix(c, d, t.x), t.y);
}

void vertex() {
	VERTEX = grid(UV);
	vec3 du = grid(UV + vec2(0.02, 0.0)) - grid(UV - vec2(0.02, 0.0));
	vec3 dv = grid(UV + vec2(0.0, 0.02)) - grid(UV - vec2(0.0, 0.02));
	sheet_normal = normalize(cross(du, dv));
	NORMAL = sheet_normal;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	// Colour from the sharp top level; what is cut out from the averaged
	// alpha, so fringe pixels squashed below a screen pixel fade out
	// instead of breaking into slivers.
	// Clamped: samples on the hem's very edge (MSAA) must not wrap round to
	// the opaque top row, which drew dotted lines along the hem.
	vec2 uv = clamp(UV, vec2(0.0), vec2(1.0) - 0.5 / pixels);
	vec4 c = textureLod(cape, uv, 0.0);
	if (texture(cape, uv).a < 0.5) discard;
	// The same slight per-voxel shade variation the voxel models have.
	float jitter = 1.0 + (hash(floor(uv * pixels)) - 0.5) * 0.08;
	ALBEDO = c.rgb * jitter;
	// A thin sheet: light whichever side is in view as that side.
	vec3 n = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(sheet_normal, 0.0)).xyz);
	NORMAL = dot(n, VIEW) < 0.0 ? -n : n;
	ROUGHNESS = 0.92;
	BACKLIGHT = c.rgb * 0.15;
	EMISSION = c.rgb * glow;
}
