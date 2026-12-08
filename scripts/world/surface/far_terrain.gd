class_name FarTerrain
extends Node3D
## The far view: the whole Surface beyond the loaded voxels, so from the Mother
## Mount's summit (or anywhere) the land runs on to the horizon.
##   ground   256 m tiles of the baked heights (shaders/far_terrain.gdshader),
##            coloured by the world map: 8 m detail within FINE_RANGE, 32 m
##            beyond, with the same heights and coverage-aware handoff
##   forests  FarForest streams the actual trees in coarser voxel resolutions
##   towns    every house as a wall block and a roof, from where real houses end
## All one-off on clients; each tile and each group is one draw call, culled by
## visibility range.

const TILE := 256
const FINE_STEP := 8
const COARSE_STEP := 32
const FINE_RANGE := 900.0
const HOUSES_FROM := 290.0
const HOUSES_TO := 2600.0
const MAP_SIZE := 1024
const SKIRT := 10.0

const ROOFS := [Color(0.62, 0.22, 0.18), Color(0.26, 0.36, 0.56), Color(0.42, 0.3, 0.22), Color(0.5, 0.3, 0.46), Color(0.34, 0.36, 0.4)]

var near_radius := 128.0
var _material: ShaderMaterial
var _heights := PackedFloat32Array()
var _n := 0
var _forest: FarForest
var _middle_image: Image
var _middle_texture: ImageTexture


## world: the IslandWorld or the world editor's stand-in (generator.map).
static func build(world: Object) -> FarTerrain:
	var far := FarTerrain.new()
	far.name = "FarTerrain"
	far._build(world.generator.map)
	far._forest = FarForest.create(world.generator)
	far.add_child(far._forest)
	return far


func _process(delta: float) -> void:
	if not visible: return
	var camera := get_viewport().get_camera_3d()
	var t0 := Time.get_ticks_usec() if FrameTrace.enabled else 0
	if camera != null and _forest != null: _forest.update(camera.global_position, delta)
	if FrameTrace.enabled: FrameTrace.record("far/forest", t0)


func _build(map: SurfaceMap) -> void:
	var half := SurfaceMap.HALF
	_n = SurfaceMap.N / FINE_STEP + 1
	_heights.resize(_n * _n)
	for j in _n:
		for i in _n:
			var mx := mini(i * FINE_STEP - half, half - 1)
			var mz := mini(j * FINE_STEP - half, half - 1)
			var h := map.cell_height(mx, mz) / float(SurfaceMap.FINE)
			var w := map.cell_water(mx, mz) / float(SurfaceMap.FINE)
			_heights[j * _n + i] = maxf(h, w - 0.3)
	_material = ShaderMaterial.new()
	_material.shader = preload("res://shaders/far_terrain.gdshader")
	var picture := load_picture()
	if picture != null:
		picture.resize(MAP_SIZE, MAP_SIZE, Image.INTERPOLATE_BILINEAR)
		picture.generate_mipmaps()
		_material.set_shader_parameter("map_color", ImageTexture.create_from_image(picture))
	_material.set_shader_parameter("world_size", float(SurfaceMap.N))
	_middle_image = Image.create(SurfaceMap.N / MidTerrain.TILE, SurfaceMap.N / MidTerrain.TILE, false, Image.FORMAT_R8)
	_middle_image.fill(Color.BLACK)
	_middle_texture = ImageTexture.create_from_image(_middle_image)
	_material.set_shader_parameter("middle_coverage", _middle_texture)
	var tiles := SurfaceMap.N / TILE
	for tz in tiles:
		for tx in tiles:
			for fine in [true, false]:
				var mi := MeshInstance3D.new()
				mi.mesh = _tile_mesh(tx, tz, FINE_STEP if fine else COARSE_STEP)
				mi.material_override = _material
				mi.position = Vector3(tx * TILE - half + TILE * 0.5, 0, tz * TILE - half + TILE * 0.5)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.extra_cull_margin = 80.0  # the shader sinks it near the camera
				if fine:
					mi.visibility_range_end = FINE_RANGE + 60.0
					mi.visibility_range_end_margin = 60.0
				else:
					mi.visibility_range_begin = FINE_RANGE
					mi.visibility_range_begin_margin = 60.0
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
				add_child(mi)
	_towns(map)


func _height(i: int, j: int) -> float:
	return _heights[clampi(j, 0, _n - 1) * _n + clampi(i, 0, _n - 1)]


## The fallback disappears only under middle-distance tiles already on screen.
func set_middle_tiles(tiles: Dictionary) -> void:
	_middle_image.fill(Color.BLACK)
	for key: Vector3i in tiles:
		_middle_image.set_pixel(key.x, key.y, Color.WHITE)
	_middle_texture.update(_middle_image)


func set_view_origin(pos: Vector3) -> void:
	_material.set_shader_parameter("view_origin", Vector2(pos.x, pos.z))
	_material.set_shader_parameter("use_view_origin", true)


## One tile's mesh, vertices relative to the tile's centre, with a skirt round it.
func _tile_mesh(tx: int, tz: int, step: int) -> ArrayMesh:
	var k := step / FINE_STEP
	var m := TILE / step + 1
	var i0 := tx * TILE / FINE_STEP
	var j0 := tz * TILE / FINE_STEP
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var index := PackedInt32Array()
	for j in m:
		for i in m:
			var gi := i0 + i * k
			var gj := j0 + j * k
			verts.append(Vector3(i * step - TILE * 0.5, _height(gi, gj), j * step - TILE * 0.5))
			var hx := _height(gi + k, gj) - _height(gi - k, gj)
			var hz := _height(gi, gj + k) - _height(gi, gj - k)
			normals.append(Vector3(-hx, 2.0 * step, -hz).normalized())
	for j in m - 1:
		for i in m - 1:
			var a := j * m + i
			index.append_array([a, a + 1, a + m, a + 1, a + m + 1, a + m])
	# Skirt: every border vertex again, lower down, so no crack shows between details.
	var border: Array[int] = []
	for i in m: border.append(i)
	for j in range(1, m): border.append(j * m + m - 1)
	for i in range(m - 2, -1, -1): border.append((m - 1) * m + i)
	for j in range(m - 2, 0, -1): border.append(j * m)
	border.append(0)
	var base := verts.size()
	for b in border:
		verts.append(verts[b] - Vector3(0, SKIRT, 0))
		normals.append(normals[b])
	for s in border.size() - 1:
		var top_a := border[s]
		var top_b := border[s + 1]
		index.append_array([top_a, base + s, top_b, top_b, base + s, base + s + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Every house of every town as a wall block and a roof, one MultiMesh each.
func _towns(map: SurfaceMap) -> void:
	var walls := BoxMesh.new()
	walls.size = Vector3.ONE
	var roof := PrismMesh.new()
	roof.size = Vector3.ONE
	var wall_x: Array[Transform3D] = []
	var roof_x: Array[Transform3D] = []
	var roof_c: Array[Color] = []
	for s: Dictionary in map.data.get("settlements", []):
		for h: Dictionary in s.get("houses", []):
			var solid: Array = h.get("solid", [6, 6, 6])
			var w := float(solid[0])
			var tall := float(solid[1])
			var d := float(solid[2])
			var at := Vector3(float(h.pos[0]), float(h.pos[1]), float(h.pos[2]))
			var basis := Basis(Vector3.UP, float(h.get("yaw", 0.0)))
			var body := tall * 0.6
			wall_x.append(Transform3D(basis.scaled(Vector3(w * 0.9, body, d * 0.9)), at + Vector3(0, body * 0.5, 0)))
			roof_x.append(Transform3D(basis.scaled(Vector3(w, tall - body, d)), at + Vector3(0, body + (tall - body) * 0.5, 0)))
			roof_c.append(ROOFS[absi(hash(h.asset)) % ROOFS.size()])
	if wall_x.is_empty(): return
	for part in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = walls if part == 0 else roof
		var list: Array[Transform3D] = wall_x if part == 0 else roof_x
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
			mm.set_instance_color(i, Color(0.86, 0.8, 0.68) if part == 0 else roof_c[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/far_trees.gdshader")
		m.set_shader_parameter("houses", true)
		m.set_shader_parameter("near_cut", HOUSES_FROM)
		m.set_shader_parameter("far_cut", HOUSES_TO)
		mmi.material_override = m
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


func _view_scale() -> float:
	return 1.0 if Engine.is_editor_hint() else GraphicsSettings.view_scale()


static func _hash(x: int, z: int, salt: int) -> float:
	var n := x * 374761393 + z * 668265263 + salt * 982451653
	n = (n ^ (n >> 13)) * 1274126177
	return float((n ^ (n >> 16)) & 0xFFFF) / 65535.0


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
	_material.set_shader_parameter("near_radius", metres)
