shader_type spatial;
// The swirl inside an upright dungeon gate, drawn as pixel art: a turning
// spiral of three colours round a dark eye, a one-pixel rim and sparkles.
// The opening shape matches DungeonPortalStyles._half() exactly, so the voxel
// frame built round it always fits.
render_mode unshaded, cull_disabled, shadows_disabled;

uniform vec3 dark : source_color = vec3(0.1, 0.05, 0.2);
uniform vec3 mid : source_color = vec3(0.45, 0.25, 1.0);
uniform vec3 bright : source_color = vec3(0.6, 0.95, 1.0);
uniform vec3 rim : source_color = vec3(1.0);
uniform vec2 quad = vec2(1.34, 2.05);  // the mesh, wider than the shape when it leans
uniform vec2 size = vec2(1.24, 2.05);
uniform int profile = 0;     // see DungeonPortalStyles: ARCH, POINTED, RECT, OVAL, DIAMOND, KEYHOLE, RIFT
uniform float shoulder = 0.7;
uniform float curve = 2.0;
uniform float lean = 0.0;    // metres of sideways drift per metre of height
uniform float jag_seed = 0.0;
uniform float px = 0.06;
uniform float core = 0.5;    // height of the eye, 0..1
uniform float arms = 3.0;
uniform float twist = 2.2;
uniform float speed = 0.35;
uniform float opening = 1.0;
uniform float fade = 1.0;

float jag(float y, float side) {
	return 0.8 + 0.2 * fract((floor(y / 0.12) + jag_seed + side * 7.0) * 0.618034);
}

float half_w(float y, float side) {
	float w = size.x * 0.5;
	float h = size.y;
	if (y < 0.0 || y > h) return -1.0;
	float sh = shoulder * h;
	float t = clamp((y - sh) / max(h - sh, 0.001), 0.0, 1.0);
	if (profile == 0) return y <= sh ? w : w * sqrt(max(0.0, 1.0 - t * t));
	if (profile == 1) return y <= sh ? w : w * (1.0 - pow(t, curve));
	if (profile == 2) return w;
	if (profile == 3) {
		float o = (y - h * 0.5) / (h * 0.5);
		return w * sqrt(max(0.0, 1.0 - o * o));
	}
	if (profile == 4) return w * (1.0 - abs(y - h * 0.5) / (h * 0.5));
	if (profile == 5) {
		float cy = h - w;
		float top = y >= cy - w ? sqrt(max(0.0, w * w - (y - cy) * (y - cy))) : -1.0;
		float stem = y <= cy ? w * (0.45 + 0.25 * (1.0 - y / cy)) : -1.0;
		return max(top, stem);
	}
	return w * (0.25 + 0.75 * pow(max(sin(3.14159265 * y / h), 0.0), 0.6)) * jag(y, side);
}

bool inside(vec2 p) {
	float x = p.x - lean * p.y;
	return x >= -half_w(p.y, -1.0) && x <= half_w(p.y, 1.0);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * quad.x, (1.0 - UV.y) * quad.y);
	vec2 cell = floor(p / px);
	p = (cell + 0.5) * px;
	vec2 c = vec2(lean * size.y * core, size.y * core);
	vec2 q = c + (p - c) / max(opening, 0.001);
	if (!inside(q)) discard;
	bool edge = !inside(q + vec2(px, 0.0)) || !inside(q - vec2(px, 0.0))
		|| !inside(q + vec2(0.0, px)) || !inside(q - vec2(0.0, px));
	vec2 d = (p - c) / vec2(size.x * 0.5, size.y * 0.5);
	float r = length(d);
	float a = atan(d.y, d.x);
	float s = fract(a / 6.2831853 * arms + r * twist - TIME * speed);
	vec3 col = s < 0.42 ? dark : (s < 0.76 ? mid : bright * 1.25);
	// A dark eye in the middle, brightening out towards the rim.
	col = mix(col, dark * 0.3, smoothstep(0.42, 0.05, r));
	float twinkle = hash(cell + floor(TIME * 5.0) * vec2(3.1, 7.7));
	if (twinkle > 0.986) col = mix(col, vec3(1.0), 0.75);
	if (edge) col = rim * 1.2;
	ALBEDO = col * fade;
}
