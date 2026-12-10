shader_type canvas_item;
render_mode unshaded;

// Resolution-independent glass orb and silver cradle. Deliberately stationary.
uniform vec4 crystal_color : source_color = vec4(0.776, 0.961, 0.4, 1.0);
varying vec4 item_color;

void vertex() {
	item_color = COLOR;
}

void fragment() {
	vec2 p = (UV - vec2(0.5, 0.40)) / 0.34;
	float r = length(p);
	float orb_mask = 1.0 - smoothstep(0.985, 1.0, r);
	vec3 normal = normalize(vec3(p, sqrt(max(0.001, 1.0 - dot(p, p)))));
	float light = max(dot(normal, normalize(vec3(-0.55, -0.65, 0.8))), 0.0);
	vec3 orb = mix(vec3(0.075, 0.105, 0.095), vec3(0.23, 0.30, 0.25), light);
	float aura = exp(-dot(p * vec2(1.7, 1.1), p * vec2(1.7, 1.1)) * 2.0);
	orb += crystal_color.rgb * aura * 0.14;
	// Large clean facets rather than a magnified pixel silhouette.
	vec2 gem = p + vec2(0.0, 0.02);
	float diamond = abs(gem.x) * 1.25 + abs(gem.y) * 0.74;
	float gem_mask = 1.0 - smoothstep(0.46, 0.48, diamond);
	vec3 facet = gem.x < 0.0 ? mix(crystal_color.rgb, vec3(0.94, 1.0, 0.83), 0.48) : crystal_color.rgb * 0.66;
	if (gem.y > 0.05) facet *= 0.72;
	orb = mix(orb, facet, gem_mask * 0.96);
	float seam = exp(-abs(gem.x + gem.y * 0.16) * 65.0) * gem_mask;
	orb += crystal_color.rgb * seam * 0.25;
	float rim = smoothstep(0.90, 0.99, r);
	orb = mix(orb, mix(vec3(0.32, 0.40, 0.35), vec3(0.78, 0.84, 0.75), light), rim * 0.7);
	vec2 highlight = (p + vec2(0.34, 0.48)) * vec2(5.5, 9.0);
	orb += vec3(0.92, 0.98, 0.88) * exp(-dot(highlight, highlight)) * 0.62;
	// The orb rests on a restrained metal cradle with a recessed top.
	vec2 base = (UV - vec2(0.5, 0.79)) / vec2(0.30, 0.055);
	float base_radius = length(base);
	float base_mask = 1.0 - smoothstep(0.95, 1.0, base_radius);
	vec3 metal = mix(vec3(0.23, 0.29, 0.25), vec3(0.75, 0.80, 0.70), clamp(0.65 - base.x * 0.24 - base.y * 0.25, 0.0, 1.0));
	if (base_radius < 0.76 && base.y < 0.16) metal *= 0.45;
	vec3 color = mix(metal, orb, orb_mask);
	COLOR = vec4(color, max(orb_mask, base_mask)) * item_color;
}
