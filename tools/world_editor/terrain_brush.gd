@tool
class_name TerrainBrush
extends RefCounted
## Sculpting and painting the Surface in the world editor (addons/world_painter
## sends the mouse here). Edits change the baked map itself, one metre column
## at a time: height (in 0.25 m voxels) and ground material. They are kept as
## realm/surface/edits.bin.gz (records of x, z, height change, paint), which the
## baker re-applies after every bake, and Save also patches the live map layers
## so the game shows them at once.
##   raise / lower  lift or sink the ground under the brush
##   smooth         ease it towards its neighbours' average
##   flatten        bring it to the height where the stroke began
##   paint          lay a ground material (stone tiles, cobbles, grass...)

const EDITS := "res://realm/surface/edits.bin.gz"

var map: SurfaceMap
var generator: IslandGenerator
## Vector2i column -> [height change in voxels, paint material or -1]
var edits := {}
var _stroke := {}        # Vector2i -> [height before, ground before] (for undo)
var _strokes: Array = []
var _flatten_to := -1
var _touched := {}       # 4 m tiles to refresh
var _box := Rect2i()     # metre columns changed since the last refresh
var dirty := false       # edits the terrain's native generator has not seen yet


func _init(p_generator: IslandGenerator) -> void:
	generator = p_generator
	map = p_generator.map
	_load_edits()


func _load_edits() -> void:
	edits.clear()
	if not FileAccess.file_exists(EDITS): return
	var file := FileAccess.open(EDITS, FileAccess.READ)
	var raw := file.get_buffer(file.get_length())
	var count := raw.decompress_dynamic(64 * 1024 * 1024, FileAccess.COMPRESSION_GZIP)
	for i in count.size() / 8:
		var x := count.decode_s16(i * 8)
		var z := count.decode_s16(i * 8 + 2)
		edits[Vector2i(x, z)] = [count.decode_s16(i * 8 + 4), count.decode_s16(i * 8 + 6)]


func begin(at: Vector3) -> void:
	_stroke = {}
	_flatten_to = roundi(at.y * SurfaceMap.FINE)


## One dab of the brush round `at` (metres), radius in metres, strength 0..4.
func dab(at: Vector3, mode: String, radius: float, strength: float, paint := -1) -> void:
	var r := ceili(radius)
	var cx := floori(at.x)
	var cz := floori(at.z)
	var changes := {}
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := Vector2i(cx + dx, cz + dz)
			var d := Vector2(dx, dz).length() / maxf(radius, 0.5)
			if d > 1.0 or not map.inside(c.x, c.y): continue
			var fall := 1.0 - d * d * (3.0 - 2.0 * d)
			var h := map.cell_height(c.x, c.y)
			var target := h
			match mode:
				"raise": target = h + maxi(1, roundi(strength * fall))
				"lower": target = h - maxi(1, roundi(strength * fall))
				"smooth":
					var sum := 0
					for oz in range(-1, 2):
						for ox in range(-1, 2): sum += map.cell_height(c.x + ox, c.y + oz)
					target = roundi(lerpf(h, sum / 9.0, clampf(strength * 0.25 * fall, 0.0, 1.0)))
				"flatten": target = roundi(lerpf(h, _flatten_to, clampf(strength * 0.3 * fall, 0.0, 1.0)))
				"paint":
					if paint >= 0 and (fall > 0.35 or SurfaceMap.hash01(c.x, c.y, 77) < fall * 2.0):
						_remember(c)
						map.ground[map._index(c.x, c.y)] = paint
						_record(c, 0, paint)
					continue
			target = clampi(target, 4, 65000)
			if target != h: changes[c] = target
	for c: Vector2i in changes:
		_remember(c)
		var h := map.cell_height(c.x, c.y)
		map.height.encode_u16(map._index(c.x, c.y) * 2, changes[c])
		_record(c, changes[c] - h, -1)


func _remember(c: Vector2i) -> void:
	if not _stroke.has(c): _stroke[c] = [map.cell_height(c.x, c.y), map.cell_ground(c.x, c.y)]
	_touched[Vector2i(floori(c.x / 4.0), floori(c.y / 4.0))] = true
	_box = Rect2i(c, Vector2i.ONE) if _box.size == Vector2i.ZERO else _box.expand(c).expand(c + Vector2i.ONE)


func _record(c: Vector2i, dh: int, paint: int) -> void:
	var e: Array = edits.get(c, [0, -1])
	e[0] = int(e[0]) + dh
	if paint >= 0: e[1] = paint
	edits[c] = e


## The stroke is done: refresh the map's derived bits and let the terrain regenerate.
func end(terrain: VoxelTerrain) -> void:
	if not _stroke.is_empty(): _strokes.append(_stroke)
	_stroke = {}
	_refresh(terrain)


func undo(terrain: VoxelTerrain) -> void:
	if _strokes.is_empty(): return
	var last: Dictionary = _strokes.pop_back()
	for c: Vector2i in last:
		var before: Array = last[c]
		var h := map.cell_height(c.x, c.y)
		map.height.encode_u16(map._index(c.x, c.y) * 2, before[0])
		map.ground[map._index(c.x, c.y)] = before[1]
		_record(c, int(before[0]) - h, -1)
		var e: Array = edits[c]
		if int(e[0]) == 0: edits.erase(c)
		_touched[Vector2i(floori(c.x / 4.0), floori(c.y / 4.0))] = true
		_box = Rect2i(c, Vector2i.ONE) if _box.size == Vector2i.ZERO else _box.expand(c).expand(c + Vector2i.ONE)
	_refresh(terrain)


func _refresh(terrain: VoxelTerrain) -> void:
	# Tile ranges only ever widen (posts, walls and fortresses keep their room).
	for t: Vector2i in _touched:
		for oz in range(-1, 2):
			for ox in range(-1, 2):
				_widen_tile(t + Vector2i(ox, oz))
		_mark_cliffs(t)
	_touched.clear()
	if _box.size == Vector2i.ZERO: return
	dirty = true
	if terrain != null: _paste(terrain, _box.grow(2))
	_box = Rect2i()


## Regenerates the voxels of the edited columns with the script generator (the
## same voxels the C++ one makes, tools/check_surface_generator.tscn) and pastes
## them into the loaded terrain: instant, where rebuilding the C++ generator
## takes seconds (that waits for Save, sync_generator).
func _paste(terrain: VoxelTerrain, box: Rect2i) -> void:
	var lo := 65535
	var hi := 0
	for z in range(box.position.y, box.end.y + 3, 4):
		for x in range(box.position.x, box.end.x + 3, 4):
			var r := map.tile_range(mini(x, box.end.x - 1) * SurfaceMap.FINE, mini(z, box.end.y - 1) * SurfaceMap.FINE)
			lo = mini(lo, r.x)
			hi = maxi(hi, r.y)
	lo = maxi(lo - 4, 0)
	hi += 8
	var origin := Vector3i(box.position.x * SurfaceMap.FINE, lo, box.position.y * SurfaceMap.FINE)
	var size := Vector3i(box.size.x * SurfaceMap.FINE, hi - lo, box.size.y * SurfaceMap.FINE)
	var tool := terrain.get_voxel_tool()
	tool.channel = VoxelBuffer.CHANNEL_TYPE
	# Generated in slabs so a tall cliff does not make one huge buffer.
	for y0 in range(0, size.y, 64):
		var buf := VoxelBuffer.new()
		buf.set_channel_depth(VoxelBuffer.CHANNEL_TYPE, VoxelBuffer.DEPTH_8_BIT)
		buf.create(size.x, mini(64, size.y - y0), size.z)
		generator.generate_block(buf, origin + Vector3i(0, y0, 0), 0)
		tool.paste(origin + Vector3i(0, y0, 0), buf, 1 << VoxelBuffer.CHANNEL_TYPE)


## Gives the terrain a C++ generator built from the edited layers (a few
## seconds, and the terrain streams in again), so far blocks show the edits too.
func sync_generator(terrain: VoxelTerrain) -> void:
	if not dirty: return
	dirty = false
	# The C++ generator keeps its own copy of the layers and is configured once:
	# make a fresh one from the edited layers and put it in the generator's cache.
	var native: VoxelGenerator = generator
	if ClassDB.class_exists(&"SurfaceVoxelGenerator"):
		native = ClassDB.instantiate(&"SurfaceVoxelGenerator")
		if native.call(&"configure", generator.native_config()):
			IslandGenerator._natives_lock.lock()
			IslandGenerator._natives[generator.realm_seed] = native
			IslandGenerator._natives_lock.unlock()
		else:
			native = generator
	if terrain != null:
		terrain.generator = null
		terrain.generator = native


func _widen_tile(t: Vector2i) -> void:
	var tx := t.x + SurfaceMap.N / SurfaceMap.TILE / 2
	var tz := t.y + SurfaceMap.N / SurfaceMap.TILE / 2
	if tx < 0 or tz < 0 or tx >= SurfaceMap.N / SurfaceMap.TILE or tz >= SurfaceMap.N / SurfaceMap.TILE: return
	var lo := 65535
	var hi := 0
	for z in range(t.y * 4 - 2, t.y * 4 + 6):
		for x in range(t.x * 4 - 2, t.x * 4 + 6):
			var h := map.cell_height(x, z)
			lo = mini(lo, h)
			hi = maxi(hi, maxi(h + 2, map.cell_water(x, z) + 2))
	var i := (tz * (SurfaceMap.N / SurfaceMap.TILE) + tx) * 4
	map.tiles.encode_u16(i, mini(map.tiles.decode_u16(i), maxi(lo - 8, 0)))
	map.tiles.encode_u16(i + 2, maxi(map.tiles.decode_u16(i + 2), hi))


## Stone shows on what became a wall, grass where a wall was worn away.
func _mark_cliffs(t: Vector2i) -> void:
	for z in range(t.y * 4 - 1, t.y * 4 + 5):
		for x in range(t.x * 4 - 1, t.x * 4 + 5):
			if not map.inside(x, z): continue
			var h := map.cell_height(x, z)
			var drop := 0
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				drop = maxi(drop, h - map.cell_height(x + o.x, z + o.y))
			var i := map._index(x, z)
			var bits := map.shape[i]
			map.shape[i] = (bits | SurfaceMap.CLIFF) if drop >= 5 and not (map.cell_flags(x, z) & (SurfaceMap.ROAD | SurfaceMap.TRAIL)) else (bits & ~SurfaceMap.CLIFF)


## Writes the edits (for the baker) and patches the live map layers (for the game).
func save() -> int:
	var out := PackedByteArray()
	out.resize(edits.size() * 8)
	var k := 0
	for c: Vector2i in edits:
		var e: Array = edits[c]
		out.encode_s16(k * 8, c.x)
		out.encode_s16(k * 8 + 2, c.y)
		out.encode_s16(k * 8 + 4, clampi(int(e[0]), -32000, 32000))
		out.encode_s16(k * 8 + 6, int(e[1]))
		k += 1
	_write(EDITS, out)
	for layer in ["height", "ground", "shape", "tiles"]:
		_write(SurfaceMap.DIR + layer + ".bin.gz", map.get(layer))
	return edits.size()


func _write(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes.compress(FileAccess.COMPRESSION_GZIP))


## The column the camera ray first meets (the baked ground, features included).
func pick(origin: Vector3, direction: Vector3) -> Vector3:
	var p := origin
	var step := 0.5
	for i in 6000:
		p += direction * step
		var ground := generator.ground_y(p.x, p.z)
		if p.y <= ground: return Vector3(p.x, ground, p.z)
		step = clampf((p.y - ground) * 0.25, 0.25, 4.0)
	return Vector3.INF
