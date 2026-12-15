shader_type spatial;
// Player characters (HeroModel, meshed by HeroMesher): palette colours with a
// slight per-voxel shade variation, and the Surface terrain's rounded open
// edges in the light. Vertex alpha holds the edge mask; UV.x marks the cloth
// an armour recoloured (EquipmentAppearance), which its glow lights.
#include "res://shaders/include/voxel_bevel.gdshaderinc"

uniform float bevel_radius : hint_range(0.0, 0.5) = 0.3;
uniform float bevel_light : hint_range(0.0, 0.5) = 0.12;
uniform float jitter = 0.07;
uniform float glow_strength = 0.0;
instance uniform float glow_boost = 0.0;    // as voxel_model.gdshader
instance uniform float garment_glow = 0.0;  // the armour's glow on its cloth
instance uniform float actor = 0.0;         // VoxModel.mark_actor (never cut by the see-through window)
varying float cloth;

varying vec3 local_pos;
varying vec3 local_normal;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
	cloth = UV.x;
}

void fragment() {
	vec3 n = normalize(local_normal);
	vec3 cell = floor(local_pos - n * 0.5);
	vec3 colour = srgb_to_linear(COLOR.rgb) * (1.0 + (hash3(cell) - 0.5) * jitter);
	float rim;
	vec3 bent = voxel_bevel_normal(n, fract(local_pos), COLOR.a, bevel_radius, length(fwidth(local_pos)), rim);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(bent, 0.0)).xyz);
	ALBEDO = colour * (1.0 + bevel_light * rim * rim);
	ROUGHNESS = 0.85;
	EMISSION = colour * (glow_strength + glow_boost + garment_glow * step(0.5, cloth));
}
