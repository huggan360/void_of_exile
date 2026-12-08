class_name SurfaceHorizon
extends Node3D
## What lies past the edge of the Surface: far off across the sea (the
## world's sea plane reaches OCEAN_REACH) stand hazy mountain ranges with
## open water between them. Nothing out there is reachable; it only has to
## look right, from the Mother Mount's summit and from the shore at the
## world's end alike. Clients only.

const OCEAN_REACH := 50000.0   # how far the sea plane reaches (IslandWorld)
const RANGE_NEAR := 9000.0     # the mountain ring, from the map's centre
const RANGE_FAR := 15500.0
const SEGMENTS := 2048         # round the ring (~37 m apart at its middle)
const RINGS := 64              # across the ring (~100 m apart)

var _noise := FastNoiseLite.new()
var _detail := FastNoiseLite.new()


static func build(sea_y: float) -> SurfaceHorizon:
	var horizon := SurfaceHorizon.new()
	horizon.name = "Horizon"
	horizon._build_ranges(sea_y)
	return horizon


## Mountain islands in a broken ring far out at sea: long ranges with sharp
## ridges and snow on the peaks, and wide gaps of open water between them.
func _build_ranges(sea_y: float) -> void:
	_noise.seed = 7417
	_noise.frequency = 1.0
	_noise.fractal_octaves = 3
	_detail.seed = 9203
	_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_detail.fractal_octaves = 4
	_detail.frequency = 1.0 / 1500.0
	_detail.fractal_gain = 0.55
	_detail.fractal_lacunarity = 2.1
	var heights := PackedFloat32Array()
	heights.resize((SEGMENTS + 1) * (RINGS + 1))
	var points := PackedVector3Array()
	points.resize(heights.size())
	for i in SEGMENTS + 1:
		var a := TAU * float(i % SEGMENTS) / SEGMENTS
		var d := Vector2.from_angle(a)
		# Along the ring: where a range stands (and how high), where the sea is open.
		var along := _noise.get_noise_2d(d.x * 2.2, d.y * 2.2)
		var mass := smoothstep(-0.08, 0.3, along)
		var tall := 0.55 + 0.45 * _noise.get_noise_2d(d.x * 5.0 + 31.0, d.y * 5.0)
		# The range's spine wanders in and out across the ring.
		var spine := lerpf(RANGE_NEAR + 1500.0, RANGE_FAR - 2000.0, 0.5 + 0.5 * _noise.get_noise_2d(d.x * 3.1 - 17.0, d.y * 3.1))
		var width := 1800.0 + 1400.0 * (0.5 + 0.5 * _noise.get_noise_2d(d.x * 4.0, d.y * 4.0 + 50.0))
		for j in RINGS + 1:
			var r := lerpf(RANGE_NEAR, RANGE_FAR, float(j) / RINGS)
			var p := d * r
			var across := exp(-pow((r - spine) / width, 2.0))
			# Ridged noise sharpened: crests and gullies, not smooth domes.
			var ridge := pow(clampf(0.5 + 0.5 * _detail.get_noise_2d(p.x, p.y), 0.0, 1.0), 1.6)
			var h := mass * across * (300.0 + 800.0 * tall) * (0.3 + 0.95 * ridge) - 40.0
			var at := i * (RINGS + 1) + j
			heights[at] = h
			points[at] = Vector3(p.x, sea_y + h, p.y)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SEGMENTS:
		for j in RINGS:
			var q := [i * (RINGS + 1) + j, (i + 1) * (RINGS + 1) + j, (i + 1) * (RINGS + 1) + j + 1, i * (RINGS + 1) + j + 1]
			# Leave out the quads that lie wholly under the sea.
			if heights[q[0]] < 0.0 and heights[q[1]] < 0.0 and heights[q[2]] < 0.0 and heights[q[3]] < 0.0: continue
			for at: int in [q[0], q[2], q[1], q[0], q[3], q[2]]:
				st.set_color(_ground_color(heights[at], at))
				st.add_vertex(points[at])
	st.generate_normals()
	var ranges := MeshInstance3D.new()
	ranges.name = "FarRanges"
	ranges.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/horizon_range.gdshader")
	ranges.material_override = mat
	ranges.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ranges)


## Forest low down, bare rock higher, snow on the tops (broken by the hash).
func _ground_color(h: float, at: int) -> Color:
	var jitter := SurfaceMap.hash01(at, 0, 611) * 0.08
	var forest := Color(0.2, 0.3, 0.2)
	var rock := Color(0.38, 0.38, 0.42)
	var snow := Color(0.86, 0.89, 0.94)
	var c := forest.lerp(rock, smoothstep(80.0, 320.0, h + jitter * 400.0))
	c = c.lerp(snow, smoothstep(520.0, 640.0, h + jitter * 500.0))
	if h < 4.0: c = Color(0.62, 0.58, 0.48)  # a beach where it meets the sea
	return c.lightened(jitter)
