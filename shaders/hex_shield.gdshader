shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The hex shield (MagicShield "hex", tech spells: iron, stormeye, prism,
// goldslinger, Bastion Matrix): armour of glass plates. Every hexagonal plate
// is its own pane, tilted a little, so the world behind breaks up into a
// mosaic; the seams glow with energy, light sweeps across the plates in
// scan bands, and plates round a hit flash white. It turns shots better than
// a bubble (MagicShield), but magic seeps through.
#include "res://shaders/fire_common.gdshaderinc"
#include "res://shaders/shield_body.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec3 cell_color : source_color = vec3(0.35, 0.65, 1.0);
uniform vec3 edge_color : source_color = vec3(0.75, 0.92, 1.0);
uniform float intensity = 1.0;
uniform float hex_scale = 2.4;
uniform float flicker = 1.0;
uniform float pulse = 0.0;

void vertex() {
	local_n = normalize(VERTEX);
	VERTEX = shield_deform(VERTEX, local_n, TIME * 0.5);
}

float hex_dist(vec2 p) {
	p = abs(p);
	return max(dot(p, normalize(vec2(1.0, 1.7320508))), p.x);
}

// x: distance to the plate's edge, yz: the plate's id.
vec3 hex_cell(vec2 uv) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 a = mod(uv, r) - h;
	vec2 b = mod(uv - h, r) - h;
	vec2 gv = dot(a, a) < dot(b, b) ? a : b;
	return vec3(0.5 - hex_dist(gv), uv - gv);
}

void fragment() {
	vec3 n = local_n;
	float t = TIME;
	// The lattice from the side it faces most (no stretching anywhere).
	vec3 an = abs(n);
	vec2 plane = an.y > max(an.x, an.z) ? n.xz : (an.x > an.z ? n.zy : n.xy);
	vec3 cell = hex_cell(plane * hex_scale * 2.2);
	float id = fx_hash2(cell.yz + sign(n.yx) * 7.0);
	float seam = 1.0 - smoothstep(0.0, 0.045, cell.x);
	float plate = smoothstep(0.02, 0.12, cell.x);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.4);
	// Each pane tilts its own way: the world behind breaks into a mosaic.
	vec2 tilt = (vec2(fx_hash2(cell.yz + 1.3), fx_hash2(cell.yz + 8.1)) - 0.5) * 0.03;
	vec2 off = (NORMAL.xy * (0.25 + rim) * 0.035 + tilt * plate) * intensity;
	vec3 behind = textureLod(screen_tex, SCREEN_UV - off, rim * 1.2).rgb;
	float scan = pow(0.5 + 0.5 * sin(n.y * 9.0 - t * 2.4 + id * 0.6), 18.0);
	float blink = step(0.965 - 0.03 * flicker, fract(id * 13.7 + floor(t * 2.5 + id * 5.0) * 0.37));
	float spec = pow(max(dot(reflect(-VIEW, NORMAL), normalize(vec3(-0.35, 0.75, 0.55))), 0.0), 50.0);
	float hits_glow = shield_hits(n);
	vec3 col = behind * mix(vec3(1.0), cell_color * 1.25, 0.25)
			+ cell_color * plate * (0.05 + id * 0.06 + scan * 0.5 + blink * 0.6)
			+ edge_color * seam * (0.9 + scan * 1.5 + pulse)
			+ edge_color * rim * 1.1
			+ vec3(1.0) * spec * plate * 2.0
			+ mix(edge_color, vec3(1.0), 0.5) * hits_glow * (0.6 + seam * 2.0 + plate * 0.8)
			+ vec3(1.0) * shield_front(n, TIME) * 2.0;
	ALBEDO = col;
	ALPHA = intensity * shield_shown(n, TIME);
}
