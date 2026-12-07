class_name FarTerrain
extends Node3D
## The far view: the whole Surface beyond the loaded voxels, so from the Mother
## Mount's summit (or anywhere) the land runs on to the horizon.
##   ground   256 m tiles of the baked heights (shaders/far_terrain.gdshader),
##            coloured by the world map: 8 m detail within FINE_RANGE, 32 m
##            beyond, skirts hiding the seams; it sinks under the real voxels
##            near the camera
##   forests  voxel tree stand-ins (shaders/far_trees.gdshader) where the map
##            grows forest, coloured by biome, from where the real trees end
##   towns    every house as a wall block and a roof, from where real houses end
## All one-off on clients; each tile and each group is one draw call, culled by
## visibility range.

const TILE := 256
const FINE_STEP := 8
const COARSE_STEP := 32
const FINE_RANGE := 900.0
const TREES_FROM := 175.0
const TREES_TO := 1700.0
const TREE_STEP := 12
const HOUSES_FROM := 290.0
const HOUSES_TO := 2600.0
const MAP_SIZE := 1024
const SKIRT := 10.0

## Canopy colours of the far forests, by biome.
const CANOPY := {Biomes.WOODS: Color(0.3, 0.5, 0.2), Biomes.JUNGLE: Color(0.16, 0.42, 0.14), Biomes.FOSEN: Color(0.2, 0.33, 0.28),
	Biomes.BLUELAY: Color(0.26, 0.38, 0.6), Biomes.DEEP_DARK: Color(0.1, 0.12, 0.08), Biomes.DOOM: Color(0.18, 0.14, 0.12),
	Biomes.MOONMOOR: Color(0.55, 0.6, 0.62), Biomes.EMBERLEAF: Color(0.78, 0.38, 0.12), Biomes.SHATTERPEAKS: Color(0.24, 0.34, 0.4),
	Biomes.GOLDSTEPPE: Color(0.56, 0.52, 0.22), Biomes.PALE_RUINS: Color(0.72, 0.7, 0.64), Biomes.BEACH: Color(0.32, 0.5, 0.22)}
const CHERRY := Color(0.92, 0.62, 0.78)
const ROOFS := [Color(0.62, 0.22, 0.18), Color(0.26, 0.36, 0.56), Color(0.42, 0.3, 0.22), Color(0.5, 0.3, 0.46), Color(0.34, 0.36, 0.4)]

var near_radius := 128.0
var _material: ShaderMaterial
var _heights := PackedFloat32Array()
var _n := 0


## world: the IslandWorld or the world editor's stand-in (generator.map).
static func build(world: Object) -> FarTerrain:
	var far := FarTerrain.new()
	far.name = "FarTerrain"
	far._build(world.generator.map)
	return far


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
	_forests(map)
	_towns(map)


func _height(i: int, j: int) -> float:
	return _heights[clampi(j, 0, _n - 1) * _n + clampi(i, 0, _n - 1)]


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


## Voxel tree stand-ins over the far forests, one MultiMesh per tile.
func _forests(map: SurfaceMap) -> void:
	var tree := _tree_mesh()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/far_trees.gdshader")
	# Each stand-in hides itself where the real trees still stand (SurfaceFlora.TREE_FAR).
	mat.set_shader_parameter("near_cut", SurfaceFlora.TREE_FAR * _view_scale() - 25.0)
	mat.set_shader_parameter("far_cut", TREES_TO)
	var half := SurfaceMap.HALF
	var tiles := SurfaceMap.N / TILE
	for tz in tiles:
		for tx in tiles:
			var xforms: Array[Transform3D] = []
			var colors: Array[Color] = []
			var ox := tx * TILE - half
			var oz := tz * TILE - half
			for z in range(oz, oz + TILE, TREE_STEP):
				for x in range(ox, ox + TILE, TREE_STEP):
					var h1 := _hash(x, z, 1)
					var px := x + int(h1 * TREE_STEP)
					var pz := z + int(_hash(x, z, 2) * TREE_STEP)
					var density := map.cell_flora(px, pz)
					if density < 0.42 or _hash(x, z, 3) > density: continue
					var biome := map.cell_biome(px, pz)
					if not CANOPY.has(biome) or map.cell_water(px, pz) > 0 or map.cell_flags(px, pz) & (SurfaceMap.ROAD | SurfaceMap.TOWN): continue
					var color: Color = CANOPY[biome]
					if biome == Biomes.WOODS and Vector2(px, pz).length() < IslandGenerator.MOUNT_RADIUS:
						color = CHERRY if _hash(x, z, 4) < 0.7 else color
					color = color.lightened((_hash(x, z, 5) - 0.5) * 0.18)
					var size := 0.8 + _hash(x, z, 6) * 0.6
					var y := map.cell_height(px, pz) / float(SurfaceMap.FINE) - 0.3
					xforms.append(Transform3D(Basis(Vector3.UP, h1 * TAU).scaled(Vector3.ONE * size), Vector3(px - (ox + TILE * 0.5), y, pz - (oz + TILE * 0.5))))
					colors.append(color)
			if xforms.is_empty(): continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = tree
			mm.instance_count = xforms.size()
			for i in xforms.size():
				mm.set_instance_transform(i, xforms[i])
				mm.set_instance_color(i, colors[i])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = mat
			mmi.position = Vector3(ox + TILE * 0.5, 0, oz + TILE * 0.5)
			mmi.visibility_range_end = TREES_TO + TILE
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)


## A blocky tree: a trunk and two stacked canopy blocks (the shader colours them).
func _tree_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b: Array in [[Vector3(-0.35, 0, -0.35), Vector3(0.35, 2.6, 0.35)], [Vector3(-2.2, 2.4, -2.2), Vector3(2.2, 5.4, 2.2)],
			[Vector3(-1.4, 5.4, -1.4), Vector3(1.4, 6.8, 1.4)]]:
		_box(st, b[0], b[1])
	return st.commit()


func _box(st: SurfaceTool, lo: Vector3, hi: Vector3) -> void:
	var c := [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(lo.x, hi.y, lo.z),
		Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]
	for face: Array in [[0, 3, 2, 1, Vector3.FORWARD], [4, 5, 6, 7, Vector3.BACK], [0, 4, 7, 3, Vector3.LEFT],
			[1, 2, 6, 5, Vector3.RIGHT], [3, 7, 6, 2, Vector3.UP], [0, 1, 5, 4, Vector3.DOWN]]:
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_normal(face[4])
			st.add_vertex(c[face[idx]])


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
