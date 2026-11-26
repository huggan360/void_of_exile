class_name CastleFineGenerator
extends VoxelGeneratorScript
## Morgrave's castle and the Ashwood in the Surface's 0.25 m voxels and blocks
## (SurfaceBlocks; the terrain node is scaled by 1 / FINE, so this works in voxels).
##
## Walking never reads these voxels: CastleWorld keeps its authored walk
## surfaces and solids (hollow_castle.tscn, CastleWoods). This only draws them:
##   the woods     ash ground picked by noise, cobbled roads with kerbs, a rock
##                 cliff round the edge that climbs away from the woods
##   the chasm     rock walls down to a floor of basalt and lava far below
##   the castle    every brush in masonry (bricks of three shades, offset per
##                 course), trims and cornices in lighter stone, flagstone floors
##                 with grout, a crimson carpet up the middle, lit lancet windows
##   the trees     charred trunks with roots and snapped branches, some burning
##                 with ember cracks and leaves; logs, stumps and ember patches
## Worker threads only read the arrays built in _init.

const FINE := 4
const BOTTOM := -40.0  # metres: the chasm floor and the rock under everything
const CELL := 8  # metres per bucket of brushes and trees

var woods := true
var _brushes: Array[Dictionary] = []  # {box (voxels, AABB), kind, top (voxels)}
var _brush_grid := {}  # Vector2i -> PackedInt32Array of brush indices
var _trees: Array[Dictionary] = []  # {box (voxels, AABB), data PackedInt32Array x, y, z, block...}
var _tree_grid := {}
var _noise := FastNoiseLite.new()
var _detail := FastNoiseLite.new()


## brushes: {bounds (metres), block, name, walk, checker}; trees: {pos, kind, yaw, seed}.
func _init(brushes: Array, trees: Array, with_woods: bool) -> void:
	woods = with_woods
	_noise.seed = 4107
	_noise.frequency = 0.03
	_noise.fractal_octaves = 3
	_detail.seed = 4111
	_detail.frequency = 0.17
	for brush: Dictionary in brushes:
		var b: AABB = brush.bounds
		var kind := _kind(brush)
		if kind == "": continue
		var low := b.position.y
		# Foundations and ridges stand on rock that reaches the chasm floor.
		if kind in ["rock", "floor", "road"] and (str(brush.get("name", "")).contains("Foundation") or kind == "rock"):
			low = BOTTOM
		var box := AABB(Vector3(b.position.x, low, b.position.z) * FINE, Vector3(b.size.x, b.end.y - low, b.size.z) * FINE)
		_add_to_grid(_brush_grid, box, _brushes.size())
		_brushes.append({box = box, kind = kind, top = int(round(b.end.y * FINE)), name = str(brush.get("name", ""))})
	for tree: Dictionary in trees:
		var built := _tree(tree)
		if built.is_empty(): continue
		_add_to_grid(_tree_grid, built.box, _trees.size())
		_trees.append(built)


func _get_used_channels_mask() -> int:
	return 1 << VoxelBuffer.CHANNEL_TYPE


static func _kind(brush: Dictionary) -> String:
	var name := str(brush.get("name", ""))
	var block := int(brush.get("block", 0))
	if name.begins_with("AshShelf") or name.begins_with("AshCrust") or name.begins_with("RearRidge") or block == Blocks.DEEP_SLATE:
		return "rock"
	if block == Blocks.CASTLE_LIGHT: return "light"
	if block == Blocks.PAVING: return "road"
	if name.contains("Inlay") or name.contains("IvoryVein") or name.contains("BoneStratum") or name.contains("Halo"):
		return "ivory"
	if bool(brush.get("walk", false)) or bool(brush.get("checker", false)): return "floor"
	for part in ["Cornice", "Merlon", "Capital", "Foot", "Keystone", "Trim", "Rail", "Spire", "Pinnacle", "Crown", "Rib", "Lancet", "Battlement"]:
		if name.contains(part): return "trim"
	return "wall"


func _add_to_grid(grid: Dictionary, box: AABB, index: int) -> void:
	var a := Vector2i(floori(box.position.x / FINE / CELL), floori(box.position.z / FINE / CELL))
	var b := Vector2i(floori(box.end.x / FINE / CELL), floori(box.end.z / FINE / CELL))
	for cz in range(a.y, b.y + 1):
		for cx in range(a.x, b.x + 1):
			var key := Vector2i(cx, cz)
			if not grid.has(key): grid[key] = PackedInt32Array()
			var list: PackedInt32Array = grid[key]
			list.append(index)
			grid[key] = list


func _near(grid: Dictionary, chunk: AABB) -> PackedInt32Array:
	var out := PackedInt32Array()
	var seen := {}
	var a := Vector2i(floori(chunk.position.x / FINE / CELL), floori(chunk.position.z / FINE / CELL))
	var b := Vector2i(floori((chunk.end.x - 1) / FINE / CELL), floori((chunk.end.z - 1) / FINE / CELL))
	for cz in range(a.y, b.y + 1):
		for cx in range(a.x, b.x + 1):
			for i in grid.get(Vector2i(cx, cz), PackedInt32Array()):
				if not seen.has(i):
					seen[i] = true
					out.append(i)
	return out


static func _hash3(x: int, y: int, z: int) -> float:
	return fposmod(sin(x * 12.9898 + y * 78.233 + z * 37.719) * 43758.5453, 1.0)


func _generate_block(buffer: VoxelBuffer, origin: Vector3i, lod: int) -> void:
	if lod != 0: return
	var size := buffer.get_size()
	var chunk := AABB(Vector3(origin), Vector3(size))
	_ground(buffer, origin, size)
	for i in _near(_brush_grid, chunk):
		var brush: Dictionary = _brushes[i]
		if chunk.intersects(brush.box): _brush(buffer, origin, size, brush)
	for i in _near(_tree_grid, chunk):
		var tree: Dictionary = _trees[i]
		if not chunk.intersects(tree.box): continue
		var data: PackedInt32Array = tree.data
		for k in range(0, data.size(), 4):
			var v := Vector3i(data[k], data[k + 1], data[k + 2]) - origin
			if v.x >= 0 and v.y >= 0 and v.z >= 0 and v.x < size.x and v.y < size.y and v.z < size.z:
				buffer.set_voxel(data[k + 3], v.x, v.y, v.z, VoxelBuffer.CHANNEL_TYPE)


# --- The Ashwood, its cliff and the chasm -------------------------------------------

func _ground(buffer: VoxelBuffer, origin: Vector3i, size: Vector3i) -> void:
	var y0 := origin.y
	var y1 := origin.y + size.y
	var bottom := int(BOTTOM * FINE)
	if y0 >= 30 * FINE or y1 <= bottom - 8: return
	var edge := CastleWoods.EDGE
	for z in size.z:
		for x in size.x:
			var vx := origin.x + x
			var vz := origin.z + z
			var mx := (vx + 0.5) / FINE
			var mz := (vz + 0.5) / FINE
			if absf(mx) >= edge or absf(mz) >= edge: continue
			var shape := _noise.get_noise_2d(vx, vz)
			var fine := _detail.get_noise_2d(vx, vz)
			# The chasm floor (and the cinematic stage's whole floor) far below.
			_fill(buffer, x, z, y0, y1, bottom - 8, bottom, Blocks.OBSIDIAN)
			var lava := shape + fine * 0.3 > 0.28
			_fill(buffer, x, z, y0, y1, bottom, bottom + 1, Blocks.LAVA if lava else SurfaceBlocks.BASALT)
			if not woods: continue
			var into := maxf(absf(mx), absf(mz)) - (edge - CastleWoods.CLIFF)
			if into >= 0.0:
				# The cliff: climbs away from the woods in uneven ledges.
				var t := clampf((into + shape * 2.5) / CastleWoods.CLIFF, 0.0, 1.0)
				var top := int((1.0 + t * t * 16.0 + fine * 1.5) * FINE)
				_fill(buffer, x, z, y0, y1, bottom, maxi(top, 2), SurfaceBlocks.ASH_ROCK if fine > -0.3 else SurfaceBlocks.STRATA_DARK)
				continue
			if not CastleWoods.in_woods(mx, mz):
				continue
			# Woods ground: rock, a little soil, then the surface.
			_fill(buffer, x, z, y0, y1, bottom, -4, SurfaceBlocks.ASH_ROCK)
			_fill(buffer, x, z, y0, y1, -4, -1, SurfaceBlocks.ASHEN_SOIL)
			_fill(buffer, x, z, y0, y1, -1, 0, _surface(mx, mz, vx, vz, shape, fine))


func _surface(mx: float, mz: float, vx: int, vz: int, shape: float, fine: float) -> int:
	var road := CastleWoods.road_distance(mx, mz)
	if road <= CastleWoods.ROAD_HALF:
		if road > CastleWoods.ROAD_HALF - 0.5: return SurfaceBlocks.KEEP_TRIM if posmod(vx + vz, 3) != 0 else SurfaceBlocks.KEEP_GROUT
		return SurfaceBlocks.ROAD_ASH if fine + shape * 0.4 < 0.25 else SurfaceBlocks.COBBLE
	if road < CastleWoods.ROAD_HALF + 1.2 and fine > -0.2: return SurfaceBlocks.GRAVEL_FINE
	var pick := shape + fine * 0.45
	if pick > 0.42: return SurfaceBlocks.CINDER_SOIL
	if pick > 0.15: return SurfaceBlocks.BLACK_SAND
	if pick < -0.35: return SurfaceBlocks.CRACKED_EARTH
	return SurfaceBlocks.ASHEN_SOIL


# --- The castle ----------------------------------------------------------------------

func _brush(buffer: VoxelBuffer, origin: Vector3i, size: Vector3i, brush: Dictionary) -> void:
	var box: AABB = brush.box
	var a := Vector3i(box.position.max(Vector3(origin))) - origin
	var b := Vector3i(box.end.min(Vector3(origin + size))) - origin
	if b.x <= a.x or b.y <= a.y or b.z <= a.z: return
	var kind: String = brush.kind
	var fill := SurfaceBlocks.KEEP_STONE_B
	match kind:
		"rock": fill = SurfaceBlocks.ASH_ROCK
		"light": fill = SurfaceBlocks.KEEP_WINDOW
		"ivory": fill = SurfaceBlocks.MARBLE_FINE
		"trim": fill = SurfaceBlocks.KEEP_TRIM
		"road": fill = SurfaceBlocks.ROAD_ASH
	buffer.fill_area(fill, a, b, VoxelBuffer.CHANNEL_TYPE)
	if kind in ["light", "ivory", "trim"]: return
	if kind == "rock":
		_rock_faces(buffer, origin, a, b, brush.box)
		return
	var top: int = brush.top
	if kind in ["floor", "road"]:
		# Flagstones (or cobbles) on the top layer.
		var ty := top - 1 - origin.y
		if ty < a.y or ty >= b.y: return
		for z in range(a.z, b.z):
			for x in range(a.x, b.x):
				buffer.set_voxel(_floor_block(kind, origin.x + x, origin.z + z), x, ty, z, VoxelBuffer.CHANNEL_TYPE)
		return
	# Walls: bricks of three shades, half a brick offset every other course,
	# painted on the faces of the box.
	var lo := Vector3i(box.position)
	var hi := Vector3i(box.end) - Vector3i.ONE
	var name: String = brush.name
	var tall: bool = (box.size.y / FINE) >= 6.0 and (name.contains("Wall") or brush.name.contains("Curtain")
		or name.contains("Tower") or name.contains("Clerestory") or name.contains("Apse") or name.contains("Facade"))
	# Only the outer layer is visible: visit its faces, never the inside.
	for v: Vector3i in _shell(origin, a, b, lo, hi):
		var block := _brick(v.x, v.y, v.z)
		if tall and _window(v.x, v.y, v.z, lo, hi): block = SurfaceBlocks.KEEP_WINDOW
		buffer.set_voxel(block, v.x - origin.x, v.y - origin.y, v.z - origin.z, VoxelBuffer.CHANNEL_TYPE)


func _brick(vx: int, vy: int, vz: int) -> int:
	var row := floori(vy / 2.0)
	var shift := (row % 2) * 2
	var h := _hash3(floori((vx + shift) / 4.0), row, floori((vz + shift) / 4.0))
	if h < 0.45: return SurfaceBlocks.KEEP_STONE_A
	if h < 0.8: return SurfaceBlocks.KEEP_STONE_B
	return SurfaceBlocks.KEEP_STONE_C


## Tall lancet windows every four metres along a long wall, lit from inside.
func _window(vx: int, vy: int, vz: int, lo: Vector3i, hi: Vector3i) -> bool:
	var height := vy - lo.y
	if height < 10 or height > hi.y - lo.y - 6: return false
	var along_x := (hi.x - lo.x) >= (hi.z - lo.z)
	var u := vx if along_x else vz
	var on_face := (vz == lo.z or vz == hi.z) if along_x else (vx == lo.x or vx == hi.x)
	if not on_face: return false
	var k := posmod(u, 16)
	if k < 7 or k > 8: return false
	# Pointed top: the window narrows to one voxel for its last two.
	var span := mini(hi.y - lo.y - 6, 24)
	if height >= span - 1: return k == 7
	return height < span


func _floor_block(kind: String, vx: int, vz: int) -> int:
	if kind == "road":
		return SurfaceBlocks.COBBLE if _hash3(floori(vx / 2.0), 0, floori(vz / 2.0)) < 0.6 else SurfaceBlocks.ROAD_ASH
	var mx := (vx + 0.5) / FINE
	var mz := (vz + 0.5) / FINE
	# The crimson carpet up the middle, from the courtyard gate to the throne.
	# A gold border, an inner gold line and a gold diamond every 3 m.
	if absf(mx) < 1.75 and mz > -73.0 and mz < 12.0:
		var across := absf(mx)
		var gold := SurfaceBlocks.CARPET_SAFFRON
		if across > 1.45 or (across > 0.95 and across < 1.2): return gold
		var diamond := absf(fposmod(mz, 3.0) - 1.5) + across
		if (diamond < 0.7 and diamond > 0.4) or diamond < 0.15: return gold
		return SurfaceBlocks.CARPET_CRIMSON
	# Flagstones of 1.5 m with grout, alternating shades.
	if posmod(vx, 6) == 0 or posmod(vz, 6) == 0: return SurfaceBlocks.KEEP_GROUT
	var h := _hash3(floori(vx / 6.0), 1, floori(vz / 6.0))
	return SurfaceBlocks.KEEP_FLAG_A if h < 0.55 else SurfaceBlocks.KEEP_FLAG_B


func _rock_faces(buffer: VoxelBuffer, origin: Vector3i, a: Vector3i, b: Vector3i, box: AABB) -> void:
	for v: Vector3i in _shell(origin, a, b, Vector3i(box.position), Vector3i(box.end) - Vector3i.ONE):
		if _hash3(v.x, v.y, v.z) < 0.3:
			buffer.set_voxel(SurfaceBlocks.STRATA_DARK, v.x - origin.x, v.y - origin.y, v.z - origin.z, VoxelBuffer.CHANNEL_TYPE)


## World voxels on the four sides and the top of the box lo..hi (inclusive)
## that fall inside this chunk (a..b, chunk-local, b exclusive).
static func _shell(origin: Vector3i, a: Vector3i, b: Vector3i, lo: Vector3i, hi: Vector3i) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var w0 := origin + a
	var w1 := origin + b - Vector3i.ONE
	for x: int in [lo.x, hi.x]:
		if x < w0.x or x > w1.x: continue
		for y in range(w0.y, w1.y + 1):
			for z in range(w0.z, w1.z + 1): out.append(Vector3i(x, y, z))
	for z: int in [lo.z, hi.z]:
		if z < w0.z or z > w1.z: continue
		for y in range(w0.y, w1.y + 1):
			for x in range(w0.x, w1.x + 1): out.append(Vector3i(x, y, z))
	if hi.y >= w0.y and hi.y <= w1.y:
		for z in range(w0.z, w1.z + 1):
			for x in range(w0.x, w1.x + 1): out.append(Vector3i(x, hi.y, z))
	return out


func _fill(buffer: VoxelBuffer, x: int, z: int, y0: int, y1: int, from: int, to: int, block: int) -> void:
	var a := maxi(from, y0)
	var b := mini(to, y1)
	if b <= a: return
	buffer.fill_area(block, Vector3i(x, a - y0, z), Vector3i(x + 1, b - y0, z + 1), VoxelBuffer.CHANNEL_TYPE)


# --- Trees ---------------------------------------------------------------------------

## One forest prop as voxels: {box, data [x, y, z, block, ...]} in world voxels.
func _tree(tree: Dictionary) -> Dictionary:
	var voxels := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = int(tree.get("seed", 1))
	var kind := str(tree.kind)
	var burning := kind == "burning_tree"
	match kind:
		"charred_tree", "burning_tree": _trunk(voxels, rng, burning)
		"fallen_log": _log(voxels, rng, float(tree.get("yaw", 0.0)))
		"stump": _stump(voxels, rng)
		"embers": _embers(voxels, rng)
		_: return {}
	if voxels.is_empty(): return {}
	var pos: Vector3 = tree.pos
	var base := Vector3i(roundi(pos.x * FINE), roundi(pos.y * FINE), roundi(pos.z * FINE))
	var data := PackedInt32Array()
	var lo := Vector3i(1 << 20, 1 << 20, 1 << 20)
	var hi := -lo
	for v: Vector3i in voxels:
		var w := v + base
		data.append_array([w.x, w.y, w.z, voxels[v]])
		lo = Vector3i(mini(lo.x, w.x), mini(lo.y, w.y), mini(lo.z, w.z))
		hi = Vector3i(maxi(hi.x, w.x), maxi(hi.y, w.y), maxi(hi.z, w.z))
	return {box = AABB(Vector3(lo), Vector3(hi - lo + Vector3i.ONE)), data = data}


func _trunk(voxels: Dictionary, rng: RandomNumberGenerator, burning: bool) -> void:
	var height := rng.randi_range(26, 40)
	var lean := Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized() * rng.randf_range(0.5, 2.5)
	var bark := func(at: Vector3i) -> int:
		if burning and _hash3(at.x, at.y, at.z) < 0.14: return SurfaceBlocks.EMBER_BARK
		return SurfaceBlocks.CHAR_BARK
	for y in height:
		var t := float(y) / height
		var r := lerpf(1.7, 0.5, t)
		var c := lean * t * t
		var ri := ceili(r)
		for dz in range(-ri, ri + 1):
			for dx in range(-ri, ri + 1):
				if Vector2(dx - c.x, dz - c.y).length() <= r + 0.15:
					var at := Vector3i(dx, y, dz)
					voxels[at] = bark.call(at)
	# Roots spread on the ground.
	for k in rng.randi_range(3, 5):
		var a := rng.randf() * TAU + k
		var length := rng.randi_range(3, 6)
		for s in length:
			var at := Vector3i(roundi(cos(a) * (s + 1.5)), maxi(0, 1 - s / 3), roundi(sin(a) * (s + 1.5)))
			voxels[at] = SurfaceBlocks.CHAR_BARK
	# Snapped, crooked branches; some carry a few burning leaves.
	var leafy := burning and rng.randf() < 0.6 or rng.randf() < 0.18
	for k in rng.randi_range(3, 6):
		var y := int(height * rng.randf_range(0.45, 0.92))
		var a := rng.randf() * TAU
		var rise := rng.randf_range(0.4, 1.1)
		var dir := Vector3(cos(a), rise, sin(a)).normalized()
		var length := rng.randi_range(5, 11)
		var c := lean * pow(float(y) / height, 2.0)
		var at := Vector3(c.x, y, c.y)
		for s in length:
			at += dir
			if s == length / 2: dir = (dir + Vector3(rng.randf_range(-0.5, 0.5), 0.2, rng.randf_range(-0.5, 0.5))).normalized()
			var v := Vector3i(roundi(at.x), roundi(at.y), roundi(at.z))
			voxels[v] = bark.call(v)
		if leafy:
			var r := rng.randi_range(2, 3)
			for dz in range(-r, r + 1):
				for dy in range(-1, r):
					for dx in range(-r, r + 1):
						if dx * dx + dy * dy * 2 + dz * dz > r * r + 1: continue
						var v := Vector3i(roundi(at.x) + dx, roundi(at.y) + dy, roundi(at.z) + dz)
						if not voxels.has(v) and _hash3(v.x, v.y, v.z) < 0.55: voxels[v] = SurfaceBlocks.EMBER_LEAVES
	# A broken crown.
	var top := lean
	voxels[Vector3i(roundi(top.x), height, roundi(top.y))] = SurfaceBlocks.EMBER_BARK if burning else SurfaceBlocks.CHAR_BARK


func _log(voxels: Dictionary, rng: RandomNumberGenerator, yaw: float) -> void:
	var dir := Vector3(sin(yaw), 0, cos(yaw))
	var side := Vector3(dir.z, 0, -dir.x)
	var length := rng.randi_range(30, 38)
	for s in length:
		var r := 1.6 if s < length - 6 else 1.1
		for u in range(-2, 3):
			for y in range(0, 4):
				var off := Vector2(u, y - 1.5)
				if off.length() > r + 0.2: continue
				var p := dir * s + side * u
				var v := Vector3i(roundi(p.x), y, roundi(p.z))
				voxels[v] = SurfaceBlocks.EMBER_BARK if (s == 0 or s == length - 1) and _hash3(v.x, v.y, v.z) < 0.5 else SurfaceBlocks.CHAR_BARK
	for k in 2:
		var s := rng.randi_range(8, length - 8)
		var sign := -1 if k == 0 else 1
		for j in 4:
			var p := dir * (s + j) + side * sign * (2 + j)
			voxels[Vector3i(roundi(p.x), 2 + j / 2, roundi(p.z))] = SurfaceBlocks.CHAR_BARK


func _stump(voxels: Dictionary, rng: RandomNumberGenerator) -> void:
	var height := rng.randi_range(3, 6)
	for y in height:
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				if dx * dx + dz * dz > 5: continue
				if y == height - 1 and _hash3(dx, y, dz) < 0.4: continue
				voxels[Vector3i(dx, y, dz)] = SurfaceBlocks.EMBER_BARK if y == height - 1 and dx * dx + dz * dz <= 1 else SurfaceBlocks.CHAR_BARK
	for k in 4:
		var a := k * TAU / 4.0 + rng.randf()
		for s in 3:
			voxels[Vector3i(roundi(cos(a) * (s + 2.5)), 0, roundi(sin(a) * (s + 2.5)))] = SurfaceBlocks.CHAR_BARK


func _embers(voxels: Dictionary, rng: RandomNumberGenerator) -> void:
	var r := rng.randi_range(4, 7)
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dz * dz > r * r: continue
			var h := _hash3(dx, 7, dz)
			if h < 0.18: voxels[Vector3i(dx, 0, dz)] = Blocks.EMBER
			elif h < 0.32: voxels[Vector3i(dx, 0, dz)] = SurfaceBlocks.CHAR_BARK
