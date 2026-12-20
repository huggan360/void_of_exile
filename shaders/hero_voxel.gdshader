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
// Joint frame in authored voxel units. w is signed bend radius, or 0
// for the chest. A zero scale disables deformation on rigid accessories.
instance uniform vec4 joint_frame = vec4(0.0);
instance uniform vec3 joint_scale = vec3(0.0);
instance uniform vec4 joint_rotation = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec4 ankle = vec4(0.0, 0.0, 0.0, 1.0);
varying vec4 face_rotation;
varying float cloth;

vec3 rotate_by(vec4 q, vec3 v) {
	return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}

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
	vec4 rest = vec4(0.0, 0.0, 0.0, 1.0);
	face_rotation = rest;
	if (joint_scale.x > 0.0) {
		vec3 p = VERTEX * joint_scale + joint_frame.xyz;
		float r = joint_frame.w;
		if (r == 0.0) {
			face_rotation = normalize(mix(rest, joint_rotation, smoothstep(0.0, 4.8, p.y)));
			p = rotate_by(face_rotation, p);
		} else if (p.y / r < 1.0) {
			// Each half evaluates the same quadratic arc from its own end.
			// The shared ring is halfway around the elbow or knee, even in IK.
			float t = clamp(0.5 * (1.0 - p.y / r), 0.0, 0.5);
			vec3 end = vec3(0.0, r, 0.0);
			vec3 center = end * (1.0-t) * (1.0-t) - rotate_by(joint_rotation, end) * t * t;
			face_rotation = normalize(mix(rest, joint_rotation, t));
			p.y = 0.0;
			// Taper both sleeve widths into a common ring. Leave boots intact.
			if (joint_scale.y > 1.1) {
				p.xz *= mix(vec2(1.0), vec2(0.91, 0.87) / joint_scale.xz, 2.0*t);
			}
			p = center + rotate_by(face_rotation, p);
		}
		if (ankle.w < 1.0) {
			float weight = smoothstep(0.0, -joint_frame.y, -local_pos.y - joint_frame.y);
			vec4 q = normalize(mix(rest, ankle, weight));
			vec3 sole = vec3(0.0, joint_frame.y, 0.0);
			p = sole + rotate_by(q, p - sole);
			face_rotation = vec4(q.w * face_rotation.xyz + face_rotation.w * q.xyz +
				cross(q.xyz, face_rotation.xyz), q.w * face_rotation.w - dot(q.xyz, face_rotation.xyz));
		}
		VERTEX = (p - joint_frame.xyz) / joint_scale;
	}
}

void fragment() {
	vec3 n = normalize(local_normal);
	vec3 cell = floor(local_pos - n * 0.5);
	vec3 colour = srgb_to_linear(COLOR.rgb) * (1.0 + (hash3(cell) - 0.5) * jitter);
	float rim;
	vec3 bent = voxel_bevel_normal(n, fract(local_pos), COLOR.a, bevel_radius, length(fwidth(local_pos)), rim);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(rotate_by(normalize(face_rotation), bent), 0.0)).xyz);
	ALBEDO = colour * (1.0 + bevel_light * rim * rim);
	ROUGHNESS = 0.85;
	EMISSION = colour * (glow_strength + glow_boost + garment_glow * step(0.5, cloth));
}
