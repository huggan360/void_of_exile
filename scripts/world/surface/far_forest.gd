class_name FarForest
extends Node3D
## The actual forest at a distance: same tree sites, species, palette, yaw
## and size as SurfaceFlora. Real voxel meshes nearby, directional captures
## of those same meshes far away. No invented trees.
## Site planning runs on workers; tiles and species use MultiMesh batches.
##
## The real 3D trees (TREE_FAR to MESH_TO from the eye) come in CELL-sized
## batches that exist only while their cell overlaps that ring: a whole tile's
## trees in one batch sent every tree through the GPU (dropped in the vertex
## shader), over half of a frame's triangles while walking. The impostor cards
## further out stay one batch per tile and species.

const TILE := 256
const CELL := 64
## A cell's batch is made when its cell comes this close to the 3D ring and
## freed this far beyond it (no making and freeing on a border).
const RING_MARGIN := 16.0
const RING_KEEP := 48.0
const FAR := 2000.0
const MESH_TO := 320.0
## The 3D ring in two bands: half-size voxels (LOD2) out to MID_TO, quarter-size
## (LOD4, 1 m voxels on most trees: a few pixels there) from MID_TO to MESH_TO.
## The outer band is the bigger area; LOD4 has about a quarter of the triangles.
const MID_TO := 200.0
var generator: IslandGenerator
var _tiles := {}
var _jobs := {}
var _results := {}
var _wanted := {}
var _pending: Array = []
var _lock := Mutex.new()
## Per kind the near and far instance transforms (worked out once on the main
## thread from the model), so workers can fill whole buffers.
var _locals := {}
var _timer := 0.0
var _at := Vector2.ZERO
var _bands: Array[Dictionary] = []
## Per tile: {cell (Vector2i, CELL grid) -> [{kind, buffer, bounds}]} the 3D
## trees of each cell, kept on the CPU until the cell comes into the ring.
var _tile_cells := {}
## "cell|kind" -> its batch while its cell is in the ring.
var _near := {}
var _near_check := 0.0
var _uploads: Array[Dictionary] = []
const UPLOAD_BUDGET_USEC := 1000
const BANDS_PER_FRAME := 64
var _band_cursor := 0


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
		var tp := Time.get_ticks_usec() if FrameTrace.enabled else 0
		_plan()
		if FrameTrace.enabled: FrameTrace.record("far/plan", tp)
	var visibility_started := Time.get_ticks_usec() if FrameTrace.enabled else 0
	_update_bands()
	_near_check -= delta
	if _near_check <= 0.0 or _near_backlog:
		_near_check = 0.1
		_update_near()
	if FrameTrace.enabled: FrameTrace.record("far/visibility", visibility_started)
	for key: Vector2i in _jobs.keys():
		if not WorkerThreadPool.is_task_completed(_jobs[key]): continue
		WorkerThreadPool.wait_for_task_completion(_jobs[key])
		_jobs.erase(key)
		_lock.lock()
		var groups: Dictionary = _results.get(key, {})
		_results.erase(key)
		_lock.unlock()
		var tb := Time.get_ticks_usec() if FrameTrace.enabled else 0
		if _wanted.has(key): _queue_upload(key, groups)
		if FrameTrace.enabled: FrameTrace.record("far/build", tb)
		break
	var upload_started := Time.get_ticks_usec()
	while not _uploads.is_empty():
		var upload: Dictionary = _uploads.pop_front()
		if is_instance_valid(upload.root) and _wanted.has(upload.key):
			var tb := Time.get_ticks_usec() if FrameTrace.enabled else 0
			var spent := Time.get_ticks_usec()
			_build_kind(upload.root, upload.key, upload.kind, upload.entry)
			GpuUploads.spend(spent)
			if FrameTrace.enabled: FrameTrace.record("far/upload", tb)
		if Time.get_ticks_usec() - upload_started >= FrameBudget.usec(UPLOAD_BUDGET_USEC) or not GpuUploads.has_time(): break
	while _jobs.size() < 2 and not _pending.is_empty():
		var key: Vector2i = _pending.pop_front()
		if _tiles.has(key) or _jobs.has(key) or not _wanted.has(key): continue
		ForestImpostors.load_index()  # workers only read it
		_jobs[key] = WorkerThreadPool.add_task(_gather.bind(key))


## Sweep visibility in small groups instead of touching every forest batch
## on the same half-second frame. New batches receive visibility immediately.
func _update_bands() -> void:
	for i in mini(BANDS_PER_FRAME, _bands.size()):
		if _bands.is_empty(): break
		if _band_cursor >= _bands.size(): _band_cursor = 0
		var band: Dictionary = _bands[_band_cursor]
		if not is_instance_valid(band.node):
			_bands.remove_at(_band_cursor)
			continue
		band.node.visible = _rect_in_band(band.rect, float(band.begin) - 12.0, float(band.end) + 100.0)
		_band_cursor += 1


## Whether some point of `rect` (metres, xz) lies between `begin` and `end` from the eye.
func _rect_in_band(rect: Rect2, begin: float, end: float) -> bool:
	var nearest := _at.distance_to(_at.clamp(rect.position, rect.end))
	var farthest := 0.0
	for corner: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y), rect.end]:
		farthest = maxf(farthest, _at.distance_to(corner))
	return farthest >= begin and nearest <= end


var _near_backlog := false


## Makes the 3D batches of cells coming into the ring (within the GPU upload
## budget) and frees those that left it.
func _update_near() -> void:
	var begin := SurfaceFlora.TREE_FAR * GraphicsSettings.view_scale()
	_near_backlog = false
	for key: String in _near.keys():
		var entry: Dictionary = _near[key]
		if not is_instance_valid(entry.node):
			_near.erase(key)
		elif not _rect_in_band(entry.rect, float(entry.band.x) - RING_KEEP, float(entry.band.y) + RING_KEEP):
			entry.node.queue_free()
			_near.erase(key)
	# Only the tiles round the ring (a few), found from the grid.
	var reach := MESH_TO + RING_MARGIN
	var lo := Vector2i(floori((_at.x - reach + SurfaceMap.HALF) / TILE), floori((_at.y - reach + SurfaceMap.HALF) / TILE))
	var hi := Vector2i(floori((_at.x + reach + SurfaceMap.HALF) / TILE), floori((_at.y + reach + SurfaceMap.HALF) / TILE))
	for tz in range(lo.y, hi.y + 1):
		for tx in range(lo.x, hi.x + 1):
			_ring_tile(Vector2i(tx, tz), begin)
			if _near_backlog: return


## _update_near for one tile: its cells in the ring get their 3D batches.
func _ring_tile(tile: Vector2i, begin: float) -> void:
	if not _tile_cells.has(tile): return
	var root: Node3D = _tiles.get(tile)
	if not is_instance_valid(root): return
	var cells: Dictionary = _tile_cells[tile]
	var mid := maxf(MID_TO, begin + 24.0)
	for cell: Vector2i in cells:
		var rect := Rect2(Vector2(cell * CELL), Vector2.ONE * CELL)
		if not _rect_in_band(rect, begin - RING_MARGIN, MESH_TO + RING_MARGIN): continue
		for band: Vector2 in [Vector2(begin, mid), Vector2(mid, MESH_TO)]:
			if not _rect_in_band(rect, band.x - RING_MARGIN, band.y + RING_MARGIN): continue
			var outer := band.x > begin
			for tree: Dictionary in cells[cell]:
				var key := "%d,%d|%s|%d" % [cell.x, cell.y, tree.kind, int(outer)]
				if _near.has(key): continue
				if not GpuUploads.has_time():
					_near_backlog = true
					return
				var spent := Time.get_ticks_usec()
				_near[key] = {node = _near_batch(root, tree, band, outer), rect = rect, band = band}
				GpuUploads.spend(spent)


## A cell's 3D trees for one band: LOD2 in the inner band, LOD4 in the outer,
## dithered into each other (and into the impostors at MESH_TO) over 12 m.
func _near_batch(root: Node3D, tree: Dictionary, band: Vector2, outer: bool) -> MultiMeshInstance3D:
	var parts := (tree.kind as String).split("|")
	var prefab := ObstacleLibrary.get_prefab(parts[0])
	var biome := Biomes.get_biome(int(parts[1]))
	var batch := _batch(root, null, prefab.lod_mesh_for(biome, 4 if outer else 2), VoxModel.material(),
		tree.buffer4 if outer else tree.buffer, band.x, band.y, prefab.height, tree.bounds)
	if outer: batch.set_instance_shader_parameter("lod_blend", 12.0)
	batch.set_instance_shader_parameter("lod_end_blend", 12.0)
	batch.visible = true
	return batch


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
			(_tiles[key] as Node).queue_free()  # its cells' 3D batches go with it
			_tiles.erase(key)
			_tile_cells.erase(key)
	_uploads = _uploads.filter(func(u: Dictionary) -> bool: return is_instance_valid(u.root) and _wanted.has(u.key))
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
	# The instance buffers are worked out here too (once a kind's model is
	# known): filling thousands of transforms on the main thread stalled a
	# frame by up to ~28 ms each time a forest tile came in.
	_lock.lock()
	var locals := _locals.duplicate()
	_lock.unlock()
	var out := {}
	for kind: String in groups:
		var transforms: Array = groups[kind]
		var entry := {transforms = transforms}
		# A new species' impostor atlas is decoded here with its mipmaps (on the
		# main thread that stalled a frame by up to ~75 ms); its texture is made
		# on the main thread within the upload budget (_build_kind): made here,
		# its upload ran unbudgeted on the main thread (GpuUploads).
		if not ForestImpostors.has_material(kind):
			var atlas := ForestImpostors.atlas_image(kind)
			if atlas != null: entry.atlas = atlas
		if not locals.has(kind):
			var prefab := ObstacleLibrary.get_prefab(kind.split("|")[0])
			var local := Transform3D(Basis.from_scale(Vector3.ONE * prefab.voxel_size * 2.0), prefab.mesh_offset() - Vector3.ONE * prefab.voxel_size)
			var coarse := Transform3D(Basis.from_scale(Vector3.ONE * prefab.voxel_size * 8.0), prefab.mesh_offset() - Vector3.ONE * prefab.voxel_size * 7.0)
			var captured := ForestImpostors.has_material(kind) or entry.has("atlas")
			locals[kind] = [local, Transform3D.IDENTITY if captured else coarse, _lod_local(prefab, 4)]
		entry.far = _buffer(transforms, locals[kind][1])
		entry.bounds = _origins(transforms)
		# The 3D trees by CELL, each cell's buffer ready for its batch.
		var by_cell := {}
		for t: Transform3D in transforms:
			var cell := Vector2i(floori(t.origin.x / CELL), floori(t.origin.z / CELL))
			if not by_cell.has(cell): by_cell[cell] = []
			by_cell[cell].append(t)
		var cells := {}
		for cell: Vector2i in by_cell:
			cells[cell] = {kind = kind, buffer = _buffer(by_cell[cell], locals[kind][0]),
				buffer4 = _buffer(by_cell[cell], locals[kind][2]), bounds = _origins(by_cell[cell])}
		entry.cells = cells
		out[kind] = entry
	_lock.lock()
	_results[key] = out
	_lock.unlock()


## Where a prefab's LOD mesh (voxels `factor` times bigger) sits in an instance.
static func _lod_local(prefab: ObstacleLibrary.Prefab, factor: int) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3.ONE * prefab.voxel_size * factor), prefab.mesh_offset() - Vector3.ONE * prefab.voxel_size * (factor - 1))


## The box round the transforms' origins and their largest scale ([AABB, scale]):
## a batch's custom AABB once grown by the tree's size (without one Godot visits
## every tree on the main thread).
static func _origins(transforms: Array) -> Array:
	var lo: Vector3 = transforms[0].origin
	var hi := lo
	var scale := 0.0
	for t: Transform3D in transforms:
		lo = lo.min(t.origin)
		hi = hi.max(t.origin)
		scale = maxf(scale, t.basis.get_scale().y)
	return [AABB(lo, hi - lo), scale]


## A MultiMesh buffer (3x4 rows) of every transform times `local`.
static func _buffer(transforms: Array, local: Transform3D) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(transforms.size() * 12)
	var i := 0
	for t: Transform3D in transforms:
		var m := t * local
		buf[i] = m.basis.x.x; buf[i + 1] = m.basis.y.x; buf[i + 2] = m.basis.z.x; buf[i + 3] = m.origin.x
		buf[i + 4] = m.basis.x.y; buf[i + 5] = m.basis.y.y; buf[i + 6] = m.basis.z.y; buf[i + 7] = m.origin.y
		buf[i + 8] = m.basis.x.z; buf[i + 9] = m.basis.y.z; buf[i + 10] = m.basis.z.z; buf[i + 11] = m.origin.z
		i += 12
	return buf


func _queue_upload(key: Vector2i, groups: Dictionary) -> void:
	var root := Node3D.new()
	add_child(root)
	_tiles[key] = root
	for kind: String in groups:
		_uploads.append({root = root, key = key, kind = kind, entry = groups[kind]})


func _build_kind(root: Node3D, key: Vector2i, kind: String, entry: Dictionary) -> void:
	var parts := kind.split("|")
	var prefab := ObstacleLibrary.get_prefab(parts[0])
	var biome := Biomes.get_biome(int(parts[1]))
	var transforms: Array = entry.transforms
	# Keep real 3D silhouettes through the middle distance. Beyond that,
	# the actual tree's directional captures replace thousands of vertices.
	var offset := prefab.mesh_offset() - Vector3.ONE * prefab.voxel_size
	var local := Transform3D(Basis.from_scale(Vector3.ONE * prefab.voxel_size * 2.0), offset)
	var impostor := ForestImpostors.material(kind, entry.get("atlas"))
	var coarse := Transform3D(Basis.from_scale(Vector3.ONE * prefab.voxel_size * 8.0), prefab.mesh_offset() - Vector3.ONE * prefab.voxel_size * 7.0)
	var far_local := Transform3D.IDENTITY if impostor != null else coarse
	if not _locals.has(kind):
		_lock.lock()
		_locals[kind] = [local, far_local, _lod_local(prefab, 4)]
		_lock.unlock()
	var far_buf: PackedFloat32Array = entry.far if entry.has("far") else _buffer(transforms, far_local)
	var bounds: Array = entry.bounds if entry.has("bounds") else _origins(transforms)
	# The 3D trees wait by cell until their cell comes into the ring (_update_near).
	var cells: Dictionary = _tile_cells.get(key, {})
	for cell: Vector2i in entry.get("cells", {}):
		if not cells.has(cell): cells[cell] = []
		cells[cell].append(entry.cells[cell])
	_tile_cells[key] = cells
	if impostor != null:
		_batch(root, key, ForestImpostors.mesh(), impostor, far_buf, MESH_TO, FAR, prefab.height, bounds)
	else:
		# An unbaked custom model still renders, using its own coarse mesh.
		var far := _batch(root, key, prefab.lod_mesh_for(biome, 8), VoxModel.material(), far_buf, MESH_TO, FAR, prefab.height, bounds)
		far.set_instance_shader_parameter("lod_blend", 12.0)
		far.set_instance_shader_parameter("lod_end_blend", 100.0)


## A batch of `buffer`'s instances. `key`: the tile of a per-tile batch, whose
## visibility the band sweep keeps (null for a cell's 3D batch: _update_near).
func _batch(root: Node3D, key: Variant, mesh: Mesh, material: ShaderMaterial, buffer: PackedFloat32Array,
		begin: float, end: float, height: float, bounds: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = buffer.size() / 12
	mm.buffer = buffer
	# The trees stand at most their (scaled) height from their origins; the
	# impostor quads spread as far (see extra_cull_margin).
	mm.custom_aabb = (bounds[0] as AABB).grow(height * float(bounds[1]) + 4.0)
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = mm
	batch.material_override = material
	batch.set_instance_shader_parameter("lod_band", Vector2(begin, end))
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# The vertex shader expands impostor quads into the source model's bounds.
	batch.extra_cull_margin = height + 4.0
	root.add_child(batch)
	if key is Vector2i:
		var rect := Rect2(Vector2((key as Vector2i) * TILE - Vector2i.ONE * SurfaceMap.HALF), Vector2.ONE * TILE)
		batch.visible = _rect_in_band(rect, begin - 12.0, end + 100.0)
		_bands.append({node = batch, rect = rect, begin = begin, end = end})
	return batch


func _exit_tree() -> void:
	for task: int in _jobs.values(): WorkerThreadPool.wait_for_task_completion(task)
	_jobs.clear()
