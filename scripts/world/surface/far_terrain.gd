class_name FarTerrain
extends MeshInstance3D
## The far view (shaders/far_terrain.gdshader): the whole Surface as one coarse
## mesh of its baked heights every STEP metres, coloured by the world map, so
## from the Mother Mount's summit (or anywhere) the land runs on to the horizon
## instead of ending where the voxels stop loading. Near the camera it sinks
## under the real voxel terrain. One draw call; built once on clients.

const STEP := 16
const MAP_SIZE := 1024  # the colour picture, down from the baked map

var near_radius := 128.0


## world: the IslandWorld or the world editor's stand-in (generator.map).
static func build(world: Object) -> FarTerrain:
	var far := FarTerrain.new()
	far.name = "FarTerrain"
	var map: SurfaceMap = world.generator.map
	var n := SurfaceMap.N / STEP + 1
	var half := SurfaceMap.HALF
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for j in n:
		for i in n:
			var mx := mini(i * STEP - half, half - 1)
			var mz := mini(j * STEP - half, half - 1)
			var h := map.cell_height(mx, mz) / float(SurfaceMap.FINE)
			var w := map.cell_water(mx, mz) / float(SurfaceMap.FINE)
			heights[j * n + i] = maxf(h, w - 0.3)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	verts.resize(n * n)
	normals.resize(n * n)
	for j in n:
		for i in n:
			var h := heights[j * n + i]
			verts[j * n + i] = Vector3(i * STEP - half, h, j * STEP - half)
			var hx := heights[j * n + mini(i + 1, n - 1)] - heights[j * n + maxi(i - 1, 0)]
			var hz := heights[mini(j + 1, n - 1) * n + i] - heights[maxi(j - 1, 0) * n + i]
			normals[j * n + i] = Vector3(-hx, 2.0 * STEP, -hz).normalized()
	var index := PackedInt32Array()
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			index.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	far.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/far_terrain.gdshader")
	var picture := load_picture()
	if picture != null:
		picture.resize(MAP_SIZE, MAP_SIZE, Image.INTERPOLATE_BILINEAR)
		picture.generate_mipmaps()
		mat.set_shader_parameter("map_color", ImageTexture.create_from_image(picture))
	mat.set_shader_parameter("world_size", float(SurfaceMap.N))
	far.material_override = mat
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The vertex shader moves it; never cull it by its own bounds.
	far.extra_cull_margin = 200.0
	return far


## The whole Surface as one picture (baked with the map).
static func load_picture() -> Image:
	var file := FileAccess.open(SurfaceMap.DIR + "map.bin.gz", FileAccess.READ)
	if file == null: return null
	var size := SurfaceMap.N
	var pixels := file.get_buffer(file.get_length()).decompress(size * size * 3, FileAccess.COMPRESSION_GZIP)
	if pixels.size() != size * size * 3: return null
	return Image.create_from_data(size, size, false, Image.FORMAT_RGB8, pixels)


func set_near_radius(metres: float) -> void:
	near_radius = metres
	(material_override as ShaderMaterial).set_shader_parameter("near_radius", metres)
