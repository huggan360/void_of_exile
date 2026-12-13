shader_type canvas_item;
// The round local map on planets and at the Nexus (SpaceLocalMap): the
// painted atlas around you, drawn smooth and see-through over the blurred
// world like the Surface minimap, inside the same narrow gray glass rim.
uniform bool nexus_mode = false;
uniform bool map_ready = false;
uniform float planet_radius = 1000.0;
uniform float view_radius = 32.0;
uniform float atlas_span = 58.0;
uniform float art_pixels = 88.0;
uniform float map_edge = 0.971591;
uniform float opacity = 0.86;
uniform vec3 view_origin = vec3(0.0);
uniform vec3 atlas_origin = vec3(0.0);
uniform vec3 view_up = vec3(0,1,0);
uniform vec3 view_right = vec3(1,0,0);
uniform vec3 view_back = vec3(0,0,1);
uniform vec3 atlas_up = vec3(0,1,0);
uniform vec3 atlas_right = vec3(1,0,0);
uniform vec3 atlas_back = vec3(0,0,1);
#include "res://shaders/minimap_frame.gdshaderinc"
void fragment() {
	vec2 p = UV*2.0-1.0;
	float r = length(p);
	float aa = max(fwidth(r), 1e-4);
	if (r>1.0) discard;
	vec3 back = textureLod(frame_screen, SCREEN_UV, 3.6).rgb;
	vec3 rim;
	minimap_rim(vec2(1.0, 0.0), map_edge, SCREEN_UV, rim);
	vec3 color = vec3(0.07,0.10,0.12);
	if (map_ready) {
		vec2 offset = p/map_edge*view_radius;
		vec3 local;
		if (nexus_mode) {
			local = view_origin-atlas_origin+view_right*offset.x+view_back*offset.y;
		} else {
			float angle = length(offset)/planet_radius;
			vec3 tangent = normalize(view_right*offset.x+view_back*offset.y+vec3(0.000001));
			vec3 direction = normalize(view_up*cos(angle)+tangent*sin(angle));
			vec3 radial = direction-atlas_up*dot(atlas_up,direction);
			float arc = atan(length(radial),clamp(dot(atlas_up,direction),-1.0,1.0));
			local = length(radial)>0.000001 ? normalize(radial)*arc*planet_radius : vec3(0.0);
		}
		vec2 coord = vec2(dot(local,atlas_right),dot(local,atlas_back))/atlas_span*0.5+0.5;
		color = texture(TEXTURE,clamp(coord,vec2(0.0),vec2(1.0))).rgb;
	}
	// Rich, vivid colours (like the world map): more saturation and a little contrast.
	float lum = dot(color, vec3(0.299, 0.587, 0.114));
	color = clamp((mix(vec3(lum), color, 1.3) - 0.45) * 1.1 + 0.48, 0.0, 1.0);
	color *= 1.0 - smoothstep(map_edge * 0.75, map_edge, r) * 0.1;
	color = mix(back, color, opacity);
	color = mix(color, rim, smoothstep(map_edge - aa, map_edge + aa, r));
	COLOR = vec4(color, 1.0 - smoothstep(1.0 - aa, 1.0, r));
}
