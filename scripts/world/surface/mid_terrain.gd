class_name MidTerrain
extends Node3D
## The middle distance: real-looking voxel land between the loaded 0.25 m
## voxels and the far view (FarTerrain). 64 m tiles of blocky columns sampled
## from the baked map (metres, including feature walls and
## bridge decks): 1 m columns out to LOD1_TO, 2 m out to LOD2_TO. They
## draw with the terrain's own material (surface_terrain.gdshader, SurfaceBlocks
## palette and real textures by block id), so they look like the voxels near
## you, cliffs in the biome's rock; rivers and lakes get water. Near tiles
## blend into the real voxels without bending the terrain. Tiles are built
## on worker threads nearest first and freed when far. Clients only.

const TILE := 64
const LOD1_TO := 360.0
const LOD2_TO := 800.0
const CHECK := 0.3
const MAX_JOBS := 3
const SKIRT := 6.0

var world: Object
var near_radius := 128.0
var _material: ShaderMaterial
var _water: ShaderMaterial
var _tiles := {}       # Vector3i (tx, tz, step) -> MeshInstance3D
var _jobs := {}        # Vector3i -> task id
var _results := {}     # Vector3i -> a prepared mesh (GpuUploads.prepare, filled by workers)
var _lock := Mutex.new()
var _timer := 0.0
var _center := Vector2.INF
var _wanted := {}
var _pending: Array = []
var _coverage_dirty := false


static func create(p_world: Object) -> MidTerrain:
	var mid := MidTerrain.new()
	mid.name = "MidTerrain"
	mid.world = p_world
	mid._material = SurfaceBlocks.material().duplicate() as ShaderMaterial
	mid._water = SurfaceWater.sea_material().duplicate() as ShaderMaterial
	return mid


func set_near_radius(metres: float) -> void:
	near_radius = metres
	_material.set_shader_parameter("lod_near_radius", metres)
	_water.set_shader_parameter("lod_near_radius", metres)


func update(pos: Vector3, delta: float) -> void:
	_center = Vector2(pos.x, pos.z)
	_material.set_shader_parameter("lod_origin", _center)
	_water.set_shader_parameter("lod_origin", _center)
	_finish_jobs()
	_timer -= delta
	if _timer <= 0.0:
		_timer = CHECK
		_plan_tiles()
	# Refill as soon as workers finish; waiting CHECK for each batch left
	# minutes of coarse fallback on screen after arriving at a new place.
	while _jobs.size() < MAX_JOBS and not _pending.is_empty():
		var key: Vector3i = _pending.pop_front()
		if not _wanted.has(key) or _tiles.has(key) or _jobs.has(key): continue
		_jobs[key] = WorkerThreadPool.add_task(_build.bind(key))
	if _coverage_dirty:
		_coverage_dirty = false
		if world is IslandWorld and world.far_terrain != null:
			world.far_terrain.set_middle_tiles(_tiles)


func _plan_tiles() -> void:
	_wanted.clear()
	var half := SurfaceMap.HALF
	var reach := ceili(LOD2_TO / TILE) + 1
	var ctx := floori((_center.x + half) / TILE)
	var ctz := floori((_center.y + half) / TILE)
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var tx := ctx + dx
			var tz := ctz + dz
			if tx < 0 or tz < 0 or tx >= SurfaceMap.N / TILE or tz >= SurfaceMap.N / TILE: continue
			var c := Vector2(tx * TILE - half + TILE * 0.5, tz * TILE - half + TILE * 0.5)
			var d := c.distance_to(_center)
			if d > LOD2_TO + TILE * 0.71: continue
			if d < near_radius * 0.6 - TILE * 0.71: continue
			var step := 1 if d < LOD1_TO else 2
			_wanted[Vector3i(tx, tz, step)] = d
	for key: Vector3i in _tiles.keys():
		if _wanted.has(key): continue
		var other := Vector3i(key.x, key.y, 3 - key.z)
		if _wanted.has(other) and not _tiles.has(other): continue
		(_tiles[key] as Node).queue_free()
		_tiles.erase(key)
		_coverage_dirty = true
	_pending.clear()
	for key: Vector3i in _wanted:
		if not _tiles.has(key) and not _jobs.has(key): _pending.append(key)
	_pending.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return _wanted[a] < _wanted[b])


func _finish_jobs() -> void:
	for key: Vector3i in _jobs.keys():
		if not WorkerThreadPool.is_task_completed(_jobs[key]): continue
		# The upload waits for a frame with GPU budget left (GpuUploads).
		if not GpuUploads.has_time(): return
		WorkerThreadPool.wait_for_task_completion(_jobs[key])
		_jobs.erase(key)
		_lock.lock()
		var prepared: RefCounted = _results.get(key)
		_results.erase(key)
		_lock.unlock()
		if prepared == null or not _wanted.has(key): continue
		var upload_started := Time.get_ticks_usec()
		var mesh := GpuUploads.build(prepared)
		GpuUploads.spend(upload_started)
		if mesh == null: continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(key.x * TILE - SurfaceMap.HALF + TILE * 0.5, 0, key.y * TILE - SurfaceMap.HALF + TILE * 0.5)
		add_child(mi)
		if _tiles.has(key): (_tiles[key] as Node).queue_free()
		_tiles[key] = mi
		_coverage_dirty = true
		break  # one tile into the scene per frame


func _exit_tree() -> void:
	for key: Vector3i in _jobs: WorkerThreadPool.wait_for_task_completion(_jobs[key])
	_jobs.clear()


## Worker: one tile's columns (land surface 0, water surface 1).
func _build(key: Vector3i) -> void:
	var gen: IslandGenerator = world.get("generator")
	var map: SurfaceMap = gen.map
	var step := key.z
	var half := SurfaceMap.HALF
	var ox := key.x * TILE - half
	var oz := key.y * TILE - half
	var n := TILE / step
	var atlas := float(SurfaceBlocks.COUNT * 2)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var wverts := PackedVector3Array()
	var wnormals := PackedVector3Array()
	var wuvs := PackedVector2Array()
	var wcolors := PackedColorArray()
	# Sample a ring one cell wider so the sides at the tile's edge are right.
	var heights := PackedFloat32Array()
	var tops := PackedInt32Array()
	var waters := PackedFloat32Array()
	var biomes := PackedInt32Array()
	var m := n + 2
	heights.resize(m * m)
	tops.resize(m * m)
	waters.resize(m * m)
	biomes.resize(m * m)
	for j in m:
		for i in m:
			var x := ox + (i - 1) * step + step / 2
			var z := oz + (j - 1) * step + step / 2
			var d: Array = gen._detail(x, z)
			# _detail is in metres; map heights are in quarter-metre voxels.
			var h := map.cell_height(x, z) / float(SurfaceMap.FINE)
			var block := int(d[2])
			if gen._shape_grid.has(Vector2i(x >> IslandGenerator.FEATURE_CELL_SHIFT, z >> IslandGenerator.FEATURE_CELL_SHIFT)):
				var shaped: Variant = gen._feature_detail(x, z)
				if shaped != null:
					var top := gen.top_of(x, z)
					h = float(top.x) + 1.0
					block = top.y
			# Bridge decks live in the fine overlay map, not in _detail.
			var deck: Variant = map.decks.get(Vector2i(x * SurfaceMap.FINE, z * SurfaceMap.FINE))
			if deck != null and float(deck) / SurfaceMap.FINE > h:
				h = float(deck) / SurfaceMap.FINE
				block = SurfaceBlocks.PLANKS
			heights[j * m + i] = h
			tops[j * m + i] = block
			waters[j * m + i] = map.cell_water(x, z) / float(SurfaceMap.FINE)
			biomes[j * m + i] = map.cell_biome(x, z)
	for j in range(1, n + 1):
		for i in range(1, n + 1):
			var k := j * m + i
			var h := heights[k]
			var x0 := float((i - 1) * step - TILE / 2)
			var z0 := float((j - 1) * step - TILE / 2)
			var top := tops[k]
			var uv := Vector2((top * 2 + 0.5) / atlas, 0.5)
			_quad(verts, normals, uvs, colors, Vector3(x0, h, z0), Vector3(step, 0, 0), Vector3(0, 0, step), Vector3.UP, uv)
			if waters[k] > h + 0.05:
				_quad(wverts, wnormals, wuvs, wcolors, Vector3(x0, waters[k], z0), Vector3(step, 0, 0), Vector3(0, 0, step), Vector3.UP, Vector2.ZERO)
			var rock: int = gen._deep.get(biomes[k], SurfaceBlocks.STRATA_GREY)
			for side: Array in [[Vector2i(-1, 0), Vector3(0, 0, 0), Vector3(0, 0, step), Vector3.LEFT],
					[Vector2i(1, 0), Vector3(step, 0, step), Vector3(0, 0, -step), Vector3.RIGHT],
					[Vector2i(0, -1), Vector3(step, 0, 0), Vector3(-step, 0, 0), Vector3.FORWARD],
					[Vector2i(0, 1), Vector3(0, 0, step), Vector3(step, 0, 0), Vector3.BACK]]:
				var o: Vector2i = side[0]
				var edge := (i + o.x == 0) or (i + o.x == n + 1) or (j + o.y == 0) or (j + o.y == n + 1)
				var hn := heights[(j + o.y) * m + i + o.x] - (SKIRT if edge else 0.0)
				if hn >= h: continue
				var drop := h - hn
				var block := top if drop < 0.6 else rock
				var suv := Vector2((block * 2 + 0.5) / atlas, 0.5)
				var a: Vector3 = Vector3(x0, hn, z0) + side[1]
				_quad(verts, normals, uvs, colors, a, side[2], Vector3(0, drop, 0), side[3], suv)
	var land := []
	land.resize(Mesh.ARRAY_MAX)
	land[Mesh.ARRAY_VERTEX] = verts
	land[Mesh.ARRAY_NORMAL] = normals
	land[Mesh.ARRAY_TEX_UV] = uvs
	land[Mesh.ARRAY_COLOR] = colors
	var water := []
	water.resize(Mesh.ARRAY_MAX)
	water[Mesh.ARRAY_VERTEX] = wverts
	water[Mesh.ARRAY_NORMAL] = wnormals
	# Converted here (converting a 64 m tile's arrays on the main thread cost up
	# to ~11 ms); the mesh itself is made on the main thread within the GPU
	# upload budget: made here, its upload ran unbudgeted on the main thread.
	var prepared := GpuUploads.prepare([land, water], [_material, _water])
	_lock.lock()
	_results[key] = prepared
	_lock.unlock()


## Two triangles from `a` along u and v, facing `normal` (winding chosen to face it).
static func _quad(verts: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array, colors: PackedColorArray,
		a: Vector3, u: Vector3, v: Vector3, normal: Vector3, uv: Vector2) -> void:
	var b := a + u
	var c := a + u + v
	var d := a + v
	var tri := [a, b, c, a, c, d] if u.cross(v).dot(normal) < 0.0 else [a, c, b, a, d, c]
	for p: Vector3 in tri:
		verts.append(p)
		normals.append(normal)
		uvs.append(uv)
		colors.append(Color.WHITE)
