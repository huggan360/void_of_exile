class_name FarForest
extends Node3D
## The actual forest at a distance: same tree sites, species, palette, yaw
## and size as SurfaceFlora. Real voxel meshes nearby, directional captures
## of those same meshes far away. No invented trees.
## Site planning runs on workers; tiles and species use MultiMesh batches.

const TILE := 256
const FAR := 2000.0
const MESH_TO := 320.0
var generator: IslandGenerator
var _tiles := {}
var _jobs := {}
var _results := {}
var _wanted := {}
var _pending: Array = []
var _lock := Mutex.new()
var _timer := 0.0
var _at := Vector2.ZERO
var _bands: Array[Dictionary] = []


static func create(gen: IslandGenerator) -> FarForest:
	var forest := FarForest.new()
	forest.name = "FarForest"
	forest.generator = gen
	return forest


func update(eye: Vector3, delta: float) -> void:
	RenderingServer.global_shader_parameter_set("lod_eye", eye)
	_at = Vector2(eye.x, eye.z)
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.5
		_plan()
		for band in _bands:
			if not is_instance_valid(band.node): continue
			var distance: float = _at.distance_to(band.center)
			band.node.visible = distance + 240.0 >= float(band.begin) and distance - 240.0 <= float(band.end)
		_bands = _bands.filter(func(band: Dictionary) -> bool: return is_instance_valid(band.node))
	for key: Vector2i in _jobs.keys():
		if not WorkerThreadPool.is_task_completed(_jobs[key]): continue
		WorkerThreadPool.wait_for_task_completion(_jobs[key])
		_jobs.erase(key)
		_lock.lock()
		var groups: Dictionary = _results.get(key, {})
		_results.erase(key)
		_lock.unlock()
		if _wanted.has(key): _build(key, groups)
		break  # mesh uploads stay bounded per frame
	while _jobs.size() < 2 and not _pending.is_empty():
		var key: Vector2i = _pending.pop_front()
		if _tiles.has(key) or _jobs.has(key) or not _wanted.has(key): continue
		_jobs[key] = WorkerThreadPool.add_task(_gather.bind(key))


func _plan() -> void:
	_wanted.clear()
	var count := SurfaceMap.N / TILE
	for z in count:
		for x in count:
			var key := Vector2i(x, z)
			var center := Vector2(x * TILE - SurfaceMap.HALF + TILE * 0.5, z * TILE - SurfaceMap.HALF + TILE * 0.5)
			var distance := center.distance_to(_at)
			if distance < FAR + TILE * 0.71: _wanted[key] = distance
	for key: Vector2i in _tiles.keys():
		if not _wanted.has(key):
			(_tiles[key] as Node).queue_free()
			_tiles.erase(key)
	_pending.clear()
	for key: Vector2i in _wanted:
		if not _tiles.has(key) and not _jobs.has(key): _pending.append(key)
	_pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _wanted[a] < _wanted[b])


func _gather(key: Vector2i) -> void:
	var area := Rect2i(key * TILE - Vector2i.ONE * SurfaceMap.HALF, Vector2i.ONE * TILE)
	var groups := {}
	for site: Dictionary in generator.tree_sites(area, [], 0.0):
		var kind := "%s|%d" % [site.prefab, site.biome]
		if not groups.has(kind): groups[kind] = []
		groups[kind].append(Transform3D(Basis(Vector3.UP, site.yaw).scaled(Vector3.ONE * float(site.scale)), site.pos))
	_lock.lock()
	_results[key] = groups
	_lock.unlock()


func _build(key: Vector2i, groups: Dictionary) -> void:
	var root := Node3D.new()
	add_child(root)
	_tiles[key] = root
	for kind: String in groups:
		var parts := kind.split("|")
		var prefab := ObstacleLibrary.get_prefab(parts[0])
		var biome := Biomes.get_biome(int(parts[1]))
		var transforms: Array = groups[kind]
		# Keep real 3D silhouettes through the middle distance. Beyond that,
		# the actual tree's directional captures replace thousands of vertices.
		var offset := prefab.mesh_offset() - Vector3.ONE * prefab.voxel_size
		var local := Transform3D(Basis.from_scale(Vector3.ONE * prefab.voxel_size * 2.0), offset)
		var near := _batch(root, key, prefab.lod_mesh_for(biome), VoxModel.material(), transforms, local,
			SurfaceFlora.TREE_FAR * GraphicsSettings.view_scale(), MESH_TO, prefab.height)
		near.set_instance_shader_parameter("lod_end_blend", 12.0)
		var impostor := ForestImpostors.material(kind)
		if impostor != null:
			_batch(root, key, ForestImpostors.mesh(), impostor, transforms, Transform3D.IDENTITY, MESH_TO, FAR, prefab.height)
		else:
			# An unbaked custom model still renders, using its own coarse mesh.
			var coarse := Transform3D(Basis.from_scale(Vector3.ONE * prefab.voxel_size * 8.0), prefab.mesh_offset() - Vector3.ONE * prefab.voxel_size * 7.0)
			var far := _batch(root, key, prefab.lod_mesh_for(biome, 8), VoxModel.material(), transforms, coarse, MESH_TO, FAR, prefab.height)
			far.set_instance_shader_parameter("lod_blend", 12.0)
			far.set_instance_shader_parameter("lod_end_blend", 100.0)


func _batch(root: Node3D, key: Vector2i, mesh: Mesh, material: ShaderMaterial, transforms: Array,
		local: Transform3D, begin: float, end: float, height: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size(): mm.set_instance_transform(i, transforms[i] * local)
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = mm
	batch.material_override = material
	batch.set_instance_shader_parameter("lod_band", Vector2(begin, end))
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# The vertex shader expands impostor quads into the source model's bounds.
	batch.extra_cull_margin = height + 4.0
	root.add_child(batch)
	var center := Vector2(key * TILE - Vector2i.ONE * SurfaceMap.HALF) + Vector2.ONE * TILE * 0.5
	var distance := center.distance_to(_at)
	batch.visible = distance + 240.0 >= begin and distance - 240.0 <= end
	_bands.append({node = batch, center = center, begin = begin, end = end})
	return batch


func _exit_tree() -> void:
	for task: int in _jobs.values(): WorkerThreadPool.wait_for_task_completion(task)
	_jobs.clear()
