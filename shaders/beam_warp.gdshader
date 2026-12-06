shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The air round a plasma beam (MagicBeam): the world behind it is bent and
// dragged along the beam, strongest at the sheath's edge, as if the beam
// were tearing through the light itself.
#include "res://shaders/fire_common.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength = 0.03;
uniform float intensity = 1.0;
uniform float open = 1.0;
uniform float beam_length = 9.0;

varying float along;

void vertex() {
	along = VERTEX.y + 0.5;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float edge = pow(1.0 - facing, 1.5);
	vec2 flow = vec2(fx_noise2(vec2(UV.x * 6.0, along * beam_length * 1.5 - TIME * 12.0)),
			fx_noise2(vec2(UV.x * 6.0 + 7.0, along * beam_length * 1.5 - TIME * 10.0))) - 0.5;
	float shown = (1.0 - smoothstep(open - 0.05, open + 0.01, along)) * smoothstep(0.0, 0.05, along);
	vec2 off = (NORMAL.xy * edge * 1.2 + flow * 1.4) * strength * intensity * shown;
	vec3 behind = textureLod(screen_tex, SCREEN_UV - off, 0.6).rgb;
	ALBEDO = behind;
	ALPHA = clamp(edge * 2.0 + 0.3, 0.0, 1.0) * shown * intensity;
}
