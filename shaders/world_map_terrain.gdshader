shader_type spatial;
render_mode cull_back, depth_draw_opaque, specular_schlick_ggx;
// The world map's terrain (WorldMap3D): a grid mesh lifted by the world's
// height map and coloured from the minimap's picture, lit by a warm sun
// (with shadows) for a bright, colourful relief map: rich land, turquoise
// shallows running into deep blue sea, soft contour lines close up and
// dark unexplored ground.

uniform sampler2D height_tex : filter_nearest, repeat_disable;
// Surface: the baked u16 voxel heights as RG8 (0.25 m steps); else meters in R.
uniform bool packed_u16 = false;
// The minimap's picture (one texel per block, for close up) and a smaller
// mipmapped copy for far away (the same texture where there is none).
uniform sampler2D map_tex : source_color, filter_linear, repeat_disable;
uniform sampler2D map_far : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D explored_tex : filter_linear, repeat_disable;
// Surface: the baked ground material per meter (SurfaceMap.Mat), for paving.
uniform sampler2D ground_tex : filter_nearest, repeat_disable;
uniform bool has_ground = false;
uniform vec2 map_origin;
uniform float map_size = 512.0;
uniform float height_scale = 1.5;
uniform float sea_y = -1000.0;
uniform float saturation = 1.3;
// Small worlds: one texel per block, drawn crisp with soft edges and a grain.
uniform bool crisp = false;
uniform vec3 shallow : source_color = vec3(0.2, 0.78, 0.82);
uniform vec3 deep : source_color = vec3(0.03, 0.25, 0.52);
uniform vec3 night : source_color = vec3(0.07, 0.08, 0.1);

varying vec3 wpos;

// Paving (plazas, tiles, sidewalks, cobbles, stairs, walls): 1; marble: 2; else 0.
int paving(vec2 world) {
	if (!has_ground) return 0;
	ivec2 dim = textureSize(ground_tex, 0);
	vec2 uv = (world - map_origin) / map_size;
	ivec2 t = ivec2(clamp(uv * vec2(dim), vec2(0.0), vec2(dim) - 1.0));
	int id = int(texelFetch(ground_tex, t, 0).r * 255.0 + 0.5);
	if (id == 45 || id == 48) return 2;
	if (id == 8 || id == 46 || id == 47 || id == 49 || id == 24 || id == 51) return 1;
	return 0;
}
varying float ground;

float raw_height(vec2 world) {
	vec2 uv = (world - map_origin) / map_size;
	if (packed_u16) {
		ivec2 dim = textureSize(height_tex, 0);
		ivec2 t = ivec2(clamp(uv * vec2(dim), vec2(0.0), vec2(dim) - 1.0));
		vec2 rg = texelFetch(height_tex, t, 0).rg;
		return (rg.r * 255.0 + rg.g * 255.0 * 256.0) * 0.25;
	}
	return textureLod(height_tex, uv, 0.0).r;
}

// Bilinear over the nearest texels (the packed bytes can't be filtered).
float height_at(vec2 world) {
	if (!packed_u16) return raw_height(world);
	vec2 f = fract(world - 0.5);
	vec2 b = floor(world - 0.5) + 0.5;
	float a = mix(raw_height(b), raw_height(b + vec2(1.0, 0.0)), f.x);
	float c = mix(raw_height(b + vec2(0.0, 1.0)), raw_height(b + vec2(1.0, 1.0)), f.x);
	return mix(a, c, f.y);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// A little blur at vertex spacing keeps cliffs from spiking.
	float h = height_at(w.xz) * 0.4 + (height_at(w.xz + vec2(3.0, 0.0)) + height_at(w.xz - vec2(3.0, 0.0))
		+ height_at(w.xz + vec2(0.0, 3.0)) + height_at(w.xz - vec2(0.0, 3.0))) * 0.15;
	ground = h;
	VERTEX.y = max(h, sea_y) * height_scale;
	wpos = vec3(w.x, VERTEX.y, w.z);
}

void fragment() {
	vec2 uv = (wpos.xz - map_origin) / map_size;
	float h = ground;
	bool sea = h <= sea_y + 0.05;
	float e = 1.5;
	vec3 n = vec3(0.0, 1.0, 0.0);
	if (!sea) {
		float hl = height_at(wpos.xz - vec2(e, 0.0));
		float hr = height_at(wpos.xz + vec2(e, 0.0));
		float hd = height_at(wpos.xz - vec2(0.0, e));
		float hu = height_at(wpos.xz + vec2(0.0, e));
		n = normalize(vec3((hl - hr) * height_scale, 2.0 * e, (hd - hu) * height_scale));
	}

	float texel = length(fwidth(uv)) * map_size;  // blocks per screen pixel
	vec3 base;
	if (crisp) {
		// Sharp blocks: nearest within a block, a thin smooth seam between blocks.
		vec2 dim = vec2(textureSize(map_tex, 0));
		vec2 p = uv * dim;
		vec2 cell = floor(p + 0.5);
		vec2 f = p + 0.5 - cell;
		vec2 w = max(fwidth(p), vec2(1e-4));
		f = clamp((f - 0.5) / w * 0.6 + 0.5, 0.0, 1.0);
		base = textureLod(map_tex, (cell - 0.5 + f) / dim, 0.0).rgb;
		base = mix(base, texture(map_far, uv).rgb, smoothstep(0.9, 2.0, texel));
		// A fine grain per quarter block, fading out from afar.
		float grain = fract(sin(dot(floor(wpos.xz * 4.0), vec2(12.9898, 78.233))) * 43758.5453);
		base *= 1.0 + (grain - 0.5) * 0.09 * (1.0 - smoothstep(0.15, 0.5, texel));
	} else {
		base = mix(texture(map_tex, uv).rgb, texture(map_far, uv).rgb, smoothstep(0.8, 1.8, texel));
	}
	// The baked picture is shaded already; lift it and make it richer.
	float lum = dot(base, vec3(0.299, 0.587, 0.114));
	vec3 color = clamp(mix(vec3(lum), base, saturation) * 1.12, 0.0, 1.0);
	float rough = 0.85;
	if (sea) {
		// Turquoise over the shallows, deep blue further out.
		float depth = clamp((sea_y - h) / 4.0, 0.0, 1.0);
		color = mix(shallow, deep, smoothstep(0.0, 1.0, depth));
		// Towards the map's border the sea becomes the open sea around it
		// (WorldMap3D's sea plane), so the land's square edge never shows.
		vec2 border = abs(uv * 2.0 - 1.0);
		color = mix(color, deep, smoothstep(0.55, 0.97, max(border.x, border.y)));
		rough = 0.55;
	} else {
		// Paved ground as stone instead of flat white (marble a little cooler).
		int pave = paving(wpos.xz);
		if (pave > 0) {
			vec3 stone = pave == 2 ? vec3(0.56, 0.56, 0.62) : vec3(0.52, 0.45, 0.37);
			// A slight per-stone variation, no joint lines.
			vec2 tile = floor(wpos.xz / (pave == 2 ? 2.0 : 1.5));
			float speckle = fract(sin(dot(tile, vec2(12.9898, 78.233))) * 43758.5453);
			color = stone * (0.95 + 0.07 * speckle);
		}
		// Soft contour lines, only once close enough to read them.
		float minor_c = h / 10.0;
		float w1 = max(fwidth(minor_c), 1e-4);
		float minor = 1.0 - smoothstep(0.0, w1 * 1.2, abs(fract(minor_c + 0.5) - 0.5));
		minor *= 1.0 - smoothstep(0.08, 0.25, w1);
		color = mix(color, color * 0.72, minor * 0.5);
	}
	float explored = texture(explored_tex, uv).r;
	color = mix(night, color, smoothstep(0.2, 0.55, explored));

	ALBEDO = color;
	ROUGHNESS = rough;
	SPECULAR = sea ? 0.25 : 0.15;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
