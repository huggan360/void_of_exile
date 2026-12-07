class_name SkyPlanets
extends RefCounted
## The worlds of Space as the Surface sees them (shaders/world_sky.gdshader):
## the havens you can fly to and the Pale Eye looming low over the gloam. Each
## hangs at its true compass bearing from the Surface (SpaceLayout.PLANETS,
## the Surface lies under all of Space). Its height is lowered into the band
## the over-the-shoulder camera sees (they are really almost overhead), and
## its size grows with its real size seen from the Surface.

## id: [look, height in degrees, ring tilt (0 = no ring), spin speed]. Looks:
## 0 forest continents, 1 crystal terraces, 2 banded giant, 3 ocean, 4 city
## lights, 5 the watching eye.
const SHOWN := {
	tidewell = [3, 26.0, 0.0, 0.012],
	amberfall = [2, 38.0, 0.42, 0.02],
	verdance = [0, 30.0, 0.0, 0.015],
	rosamund = [1, 18.0, 0.0, 0.01],
	vesperis = [4, 33.0, 0.0, 0.008],
	pale_eye = [5, 13.0, 0.0, 0.0],
}
## How much bigger than life they are drawn, and the limits (degrees of radius).
const SIZE_SCALE := 3.0
const SIZE_MIN := 5.0
const SIZE_MAX := 10.0


static func apply(mat: ShaderMaterial) -> void:
	var dirs: Array[Vector4] = []
	var looks: Array[Vector4] = []
	var base: Array[Color] = []
	var light: Array[Color] = []
	var dark: Array[Color] = []
	var accent: Array[Color] = []
	var eye := Vector3(0, SpaceLayout.SURFACE_Y, 0)
	for p: Dictionary in SpaceLayout.PLANETS:
		if not SHOWN.has(p.id) or dirs.size() >= 6: continue
		var row: Array = SHOWN[p.id]
		var to: Vector3 = (p.center as Vector3) - eye
		var bearing := atan2(to.x, to.z)
		var height := deg_to_rad(float(row[1]))
		var dir := Vector3(sin(bearing) * cos(height), sin(height), cos(bearing) * cos(height))
		var real := rad_to_deg(float(p.radius) / to.length())
		var radius := deg_to_rad(clampf(real * SIZE_SCALE, SIZE_MIN, SIZE_MAX))
		dirs.append(Vector4(dir.x, dir.y, dir.z, radius))
		looks.append(Vector4(float(row[0]), float(row[2]), float(dirs.size()) * 0.37, float(row[3])))
		var colors := _colors(p.id, p.palette)
		base.append(colors[0])
		light.append(colors[1])
		dark.append(colors[2])
		accent.append(colors[3])
	mat.set_shader_parameter("planet_count", dirs.size())
	mat.set_shader_parameter("planet_dir", dirs)
	mat.set_shader_parameter("planet_look", looks)
	mat.set_shader_parameter("planet_base", base)
	mat.set_shader_parameter("planet_light", light)
	mat.set_shader_parameter("planet_dark", dark)
	mat.set_shader_parameter("planet_accent", accent)
	mat.set_shader_parameter("noise_a", _noise(3, 0.006, 5))
	mat.set_shader_parameter("noise_b", _noise(11, 0.016, 4))


## A soft seamless noise picture the sky samples instead of computing noise
## per pixel (planets, nebulae, clouds, the moon).
static func _noise(seed: int, frequency: float, octaves: int) -> NoiseTexture2D:
	var source := FastNoiseLite.new()
	source.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	source.seed = seed
	source.frequency = frequency
	source.fractal_octaves = octaves
	source.domain_warp_enabled = true
	source.domain_warp_amplitude = 18.0
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 256
	tex.seamless = true
	tex.generate_mipmaps = false
	tex.noise = source
	return tex


## [base, light, dark, accent] from the planet's own palette.
static func _colors(id: String, palette: Array) -> Array[Color]:
	var pal: Array[Color] = []
	for hex in palette: pal.append(Color(str(hex)))
	match id:
		"verdance": return [pal[0], Color("e6f4dc"), pal[2], Color("2a8f86")]   # green land, white cloud, aqua sea
		"tidewell": return [pal[0], pal[4], pal[0].darkened(0.5), pal[2]]       # blue sea, white cloud, sand isles
		"amberfall": return [pal[1], pal[4], pal[2], pal[5]]                    # amber bands, honey storm
		"rosamund": return [pal[0], pal[1], pal[2], pal[3]]                     # pink terraces, blue crystal
		"vesperis": return [pal[0], pal[3], pal[2], pal[1]]                     # dark plains, pink air, amber lights
		"pale_eye": return [pal[0], pal[1], pal[2], pal[4]]                     # grey-blue, red eye
	return [pal[0], pal[1], pal[2], pal[3]]


## Towards the true sun (under the horizon at night), crossing from east to
## west through the day, for the planets' phases.
static func sun_direction(yaw_degrees: float) -> Vector3:
	var t := DayNight.time()
	var height := asin(clampf(DayNight.sun(t), -1.0, 1.0))
	var yaw := deg_to_rad(yaw_degrees) + (t - 0.5) * PI
	return Vector3(sin(yaw) * cos(height), sin(height), cos(yaw) * cos(height))
