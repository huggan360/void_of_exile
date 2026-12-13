class_name CastleTerrain
extends VoxelGeneratorScript
## The Hollow Castle in the Surface's 0.25 m voxels and blocks (SurfaceBlocks;
## the terrain node is scaled by 1 / FINE, so this works in voxels). It only
## reads CastleMap's arrays (built once, never changed), so worker threads
## share them freely. Per column:
##   woods   lanes of earth, leaves and autumn grass between banks 3 m high:
##           a dry-stone face of mossy courses, leaf litter on top
##   road    cobbles from the Crossing to the bridgehead
##   chasm   basalt and a river of lava far below, rock cliffs down to it
##   bridge  flagstone deck with kerbs, parapets with posts, arches between piers
##   castle  bricked walls (three shades, offset courses, plinth, cornice,
##           battlements), lit lancet windows in the throne hall, flagstone
##           floors with grout, a crimson runner from the gate to the throne

const FINE := 4
const DEEP := -8  # voxels of ground under the floors
const PIERS := [-30.0, -14.0, 2.0, 18.0]  # bridge piers (z, m)

var map: CastleMap
var _floor := 0
var _bank := 0


func _init(p_map: CastleMap) -> void:
	map = p_map
	_floor = int(CastleMap.CHASM_FLOOR * FINE)
	_bank = int(CastleMap.BANK_HEIGHT * FINE)


func _get_used_channels_mask() -> int:
	return 1 << VoxelBuffer.CHANNEL_TYPE


## The terrain's generator: the engine's C++ CastleVoxelGenerator (the same
## voxels, tools/check_castle_generator.tscn) when the engine has it, else this
## script. In GDScript a block costs thousands of script calls per column and
## the castle streamed in far behind a running player.
func terrain_generator() -> VoxelGenerator:
	if not ClassDB.class_exists(&"CastleVoxelGenerator"): return self
	var native: VoxelGenerator = ClassDB.instantiate(&"CastleVoxelGenerator")
	if native.call(&"configure", native_config()): return native
	push_error("CastleVoxelGenerator: bad configuration; using the GDScript generator.")
	return self


func native_config() -> Dictionary:
	var size := CastleMap.MAX - CastleMap.MIN
	return {
		kind = map.kind, open = map.open, paved = map.paved, height = map.height, cliff = map.cliff,
		min_x = CastleMap.MIN.x, min_z = CastleMap.MIN.y, size_x = size.x, size_z = size.y,
		chasm_floor = CastleMap.CHASM_FLOOR, bank_height = CastleMap.BANK_HEIGHT,
		bridge_x = CastleMap.BRIDGE_X, bridge_z_end = CastleMap.BRIDGE_Z.y, front_z_end = CastleMap.FRONT_Z.y,
		dais_z_end = CastleMap.DAIS_Z.y, hall_z0 = CastleMap.HALL.position.y, hall_z1 = CastleMap.HALL.end.y,
		piers = PackedFloat64Array(PIERS),
		blocks = {
			soil = SurfaceBlocks.SOIL, leaf_litter = SurfaceBlocks.LEAF_LITTER_FINE, keep_trim = SurfaceBlocks.KEEP_TRIM,
			keep_stone_a = SurfaceBlocks.KEEP_STONE_A, keep_stone_b = SurfaceBlocks.KEEP_STONE_B,
			keep_stone_c = SurfaceBlocks.KEEP_STONE_C, ash_rock = SurfaceBlocks.ASH_ROCK,
			strata_dark = SurfaceBlocks.STRATA_DARK, strata_grey = SurfaceBlocks.STRATA_GREY,
			moss_rock = SurfaceBlocks.MOSS_ROCK, moss = SurfaceBlocks.MOSS, keep_flag_a = SurfaceBlocks.KEEP_FLAG_A,
			keep_flag_b = SurfaceBlocks.KEEP_FLAG_B, keep_grout = SurfaceBlocks.KEEP_GROUT,
			gravel = SurfaceBlocks.GRAVEL_FINE, cobble = SurfaceBlocks.COBBLE, autumn_grass = SurfaceBlocks.AUTUMN_GRASS_FINE,
			dirt_path = SurfaceBlocks.DIRT_PATH, basalt = SurfaceBlocks.BASALT, lava = Blocks.LAVA,
			cinder_soil = SurfaceBlocks.CINDER_SOIL, carpet_saffron = SurfaceBlocks.CARPET_SAFFRON,
			carpet_crimson = SurfaceBlocks.CARPET_CRIMSON, keep_window = SurfaceBlocks.KEEP_WINDOW,
		},
	}


static func _h(a: int, b: int, c := 0) -> int:
	return absi((a * 73856093) ^ (b * 19349663) ^ (c * 83492791)) % 1009


func _generate_block(buffer: VoxelBuffer, origin: Vector3i, lod: int) -> void:
	if lod != 0: return
	var size := buffer.get_size()
	var y0 := origin.y
	var y1 := origin.y + size.y
	if y0 >= 20 * FINE or y1 <= _floor - 8: return
	var kind := map.kind
	var height := map.height
	var cliff := map.cliff
	var paved := map.paved
	for z in size.z:
		var vz := origin.z + z
		var mz := vz >> 2
		for x in size.x:
			var vx := origin.x + x
			var mx := vx >> 2
			var i := map.index(mx, mz)
			if i < 0:
				_column(buffer, x, z, y0, y1, DEEP, _bank, SurfaceBlocks.SOIL, SurfaceBlocks.LEAF_LITTER_FINE)
				continue
			var bottom := _floor - 4 if cliff[i] == 1 else DEEP
			match kind[i]:
				CastleMap.WOODS: _woods(buffer, x, z, y0, y1, vx, vz, bottom, paved[i] == 1, cliff[i] == 1)
				CastleMap.CHASM: _chasm(buffer, x, z, y0, y1, vx, vz)
				CastleMap.BRIDGE: _bridge(buffer, x, z, y0, y1, vx, vz, 0)
				CastleMap.PARAPET:
					var post := posmod(mz, 6) == 0
					var top := int(height[i] * FINE) + (4 if post else 0)
					if absf(mx + 0.5) <= CastleMap.BRIDGE_X + 0.5 and mz < CastleMap.BRIDGE_Z.y:
						_bridge(buffer, x, z, y0, y1, vx, vz, top)
					else:
						_fill(buffer, x, z, y0, y1, bottom, top - 1, SurfaceBlocks.KEEP_STONE_A)
						_fill(buffer, x, z, y0, y1, top - 1, top, SurfaceBlocks.KEEP_TRIM)
				CastleMap.FLOOR: _castle_floor(buffer, x, z, y0, y1, vx, vz, bottom)
				CastleMap.WALL: _wall(buffer, x, z, y0, y1, vx, vz, mx, mz, int(height[i] * FINE), bottom)
				CastleMap.CRAG:
					var top := int(height[i] * FINE) + _h(vx >> 1, vz >> 1) % 5 + (_h(mx, mz) % 4)
					_fill(buffer, x, z, y0, y1, bottom, top - 1, SurfaceBlocks.ASH_ROCK if (vx + vz) % 7 else SurfaceBlocks.STRATA_DARK)
					_fill(buffer, x, z, y0, y1, top - 1, top, SurfaceBlocks.MOSS_ROCK if _h(vx >> 2, vz >> 2, 3) % 3 == 0 else SurfaceBlocks.ASH_ROCK)
				CastleMap.DAIS:
					var edge := (vx & 3) == 0 and map.kind_at(mx - 0.5, mz + 0.5) != CastleMap.DAIS \
						or (vx & 3) == 3 and map.kind_at(mx + 1.5, mz + 0.5) != CastleMap.DAIS \
						or (vz & 3) == 3 and map.kind_at(mx + 0.5, mz + 1.5) != CastleMap.DAIS
					var top := int(height[i] * FINE)
					_fill(buffer, x, z, y0, y1, bottom, top - 1, SurfaceBlocks.KEEP_STONE_C)
					var cap := SurfaceBlocks.KEEP_TRIM if edge else _carpet(vx, vz, SurfaceBlocks.KEEP_FLAG_A)
					_fill(buffer, x, z, y0, y1, top - 1, top, cap)


## A lane (open field > 0) or a bank.
func _woods(buffer: VoxelBuffer, x: int, z: int, y0: int, y1: int, vx: int, vz: int, bottom: int, road: bool, is_cliff: bool) -> void:
	var o := map.open_at((vx + 0.5) / FINE, (vz + 0.5) / FINE)
	if o > 0.0:
		var top_block: int
		var patch := _h(vx >> 1, vz >> 1)
		if road:
			top_block = SurfaceBlocks.KEEP_TRIM if o < 0.45 else SurfaceBlocks.GRAVEL_FINE if patch % 9 == 0 else SurfaceBlocks.COBBLE
		elif o < 0.9 + float(patch % 5) * 0.12:
			top_block = SurfaceBlocks.AUTUMN_GRASS_FINE if patch % 3 else SurfaceBlocks.LEAF_LITTER_FINE
		else:
			top_block = SurfaceBlocks.LEAF_LITTER_FINE if patch % 4 == 0 else SurfaceBlocks.DIRT_PATH
		_fill(buffer, x, z, y0, y1, bottom, -1, SurfaceBlocks.SOIL)
		_fill(buffer, x, z, y0, y1, -1, 0, top_block)
		return
	var top := _bank + _h(vx >> 2, vz >> 2, 7) % 3 - 1
	var low := _floor - 4 if is_cliff else bottom
	if o > -1.0 and not is_cliff:
		# The lane's dry-stone face: courses of mossy rock, a mossy cap.
		for course in range(low, top - 1, 2):
			var stone := SurfaceBlocks.MOSS_ROCK if _h((vx + vz + (course >> 1) * 2) >> 2, course) % 3 == 0 else SurfaceBlocks.STRATA_GREY
			_fill(buffer, x, z, y0, y1, course, mini(course + 2, top - 1), stone)
		_fill(buffer, x, z, y0, y1, top - 1, top, SurfaceBlocks.MOSS if _h(vx, vz) % 3 else SurfaceBlocks.LEAF_LITTER_FINE)
		return
	if is_cliff:
		_fill(buffer, x, z, y0, y1, low, top - 2, SurfaceBlocks.ASH_ROCK if (vx + vz) % 5 else SurfaceBlocks.STRATA_DARK)
		_fill(buffer, x, z, y0, y1, top - 2, top - 1, SurfaceBlocks.SOIL)
	else:
		_fill(buffer, x, z, y0, y1, low, top - 1, SurfaceBlocks.SOIL)
	var patch := _h(vx / 3, vz / 3, 11)
	_fill(buffer, x, z, y0, y1, top - 1, top, SurfaceBlocks.LEAF_LITTER_FINE if patch % 3 else SurfaceBlocks.AUTUMN_GRASS_FINE)


func _chasm(buffer: VoxelBuffer, x: int, z: int, y0: int, y1: int, vx: int, vz: int) -> void:
	var mx := (vx + 0.5) / FINE
	var mz := (vz + 0.5) / FINE
	var river := absf(mx - 7.0 * sin(mz * 0.045) - 3.0 * sin(mz * 0.13))
	var top := _floor + (0 if river < 4.0 else 1 + _h(vx >> 2, vz >> 2) % 3)
	_fill(buffer, x, z, y0, y1, _floor - 8, top - 1, SurfaceBlocks.BASALT)
	var cap: int = Blocks.LAVA if river < 3.2 else SurfaceBlocks.CINDER_SOIL if river < 5.0 else SurfaceBlocks.BASALT if (vx + vz) % 3 else SurfaceBlocks.ASH_ROCK
	_fill(buffer, x, z, y0, y1, top - 1, top, cap)


## The deck (top 0), its kerbs, and stone arches between the piers.
func _bridge(buffer: VoxelBuffer, x: int, z: int, y0: int, y1: int, vx: int, vz: int, rail_top: int) -> void:
	var mz := (vz + 0.5) / FINE
	var nearest := INF
	for pier: float in PIERS: nearest = minf(nearest, absf(mz - pier))
	var under: int
	if nearest < 1.25: under = _floor - 4
	else: under = int((-1.5 - 5.5 * pow(clampf((8.0 - nearest) / 6.75, 0.0, 1.0), 2.0)) * FINE)
	_fill(buffer, x, z, y0, y1, under, -1, SurfaceBlocks.KEEP_STONE_B if (vz >> 1) % 2 else SurfaceBlocks.KEEP_STONE_C)
	if rail_top > 0:
		_fill(buffer, x, z, y0, y1, -1, rail_top - 1, SurfaceBlocks.KEEP_STONE_A)
		_fill(buffer, x, z, y0, y1, rail_top - 1, rail_top, SurfaceBlocks.KEEP_TRIM)
		return
	var ax := absf((vx + 0.5) / FINE)
	var deck := SurfaceBlocks.KEEP_TRIM if ax > CastleMap.BRIDGE_X - 1.5 else _flag(vx, vz)
	_fill(buffer, x, z, y0, y1, -1, 0, deck)


func _castle_floor(buffer: VoxelBuffer, x: int, z: int, y0: int, y1: int, vx: int, vz: int, bottom: int) -> void:
	_fill(buffer, x, z, y0, y1, bottom, -1, SurfaceBlocks.KEEP_STONE_B)
	var mz := (vz + 0.5) / FINE
	var top := _flag(vx, vz)
	if mz < CastleMap.FRONT_Z.y and mz > CastleMap.DAIS_Z.y: top = _carpet(vx, vz, top)
	_fill(buffer, x, z, y0, y1, -1, 0, top)


## Two-metre flagstones in two shades with grout between them.
func _flag(vx: int, vz: int) -> int:
	var row := vz >> 3
	var sx := vx + (4 if row % 2 else 0)
	if (sx & 7) == 0 or (vz & 7) == 0: return SurfaceBlocks.KEEP_GROUT
	return SurfaceBlocks.KEEP_FLAG_A if _h(sx >> 3, row) % 3 else SurfaceBlocks.KEEP_FLAG_B


## The crimson runner (4 m wide, a gold border and a gold diamond every 3 m).
func _carpet(vx: int, vz: int, fallback: int) -> int:
	var across := absf((vx + 0.5) / FINE)
	if across >= 2.0: return fallback
	if across > 1.72: return SurfaceBlocks.CARPET_SAFFRON
	var along := (vz + 0.5) / FINE
	var diamond := absf(fposmod(along, 3.0) - 1.5) + across
	if (diamond < 0.7 and diamond > 0.45) or diamond < 0.15: return SurfaceBlocks.CARPET_SAFFRON
	return SurfaceBlocks.CARPET_CRIMSON


func _wall(buffer: VoxelBuffer, x: int, z: int, y0: int, y1: int, vx: int, vz: int, mx: int, mz: int, top: int, bottom: int) -> void:
	if (mx + mz) & 1 == 0 and top >= 10 * FINE: top += 3  # battlements
	# Faces: the voxel on a metre edge whose neighbour isn't wall.
	var lx := vx & 3
	var lz := vz & 3
	var inside := -1  # the neighbour's kind, if this voxel is a face
	if lx == 0: inside = _other(mx - 1, mz, inside)
	if lx == 3: inside = _other(mx + 1, mz, inside)
	if lz == 0: inside = _other(mx, mz - 1, inside)
	if lz == 3: inside = _other(mx, mz + 1, inside)
	if inside < 0:
		_fill(buffer, x, z, y0, y1, bottom, top, SurfaceBlocks.KEEP_STONE_B)
		return
	_fill(buffer, x, z, y0, y1, bottom, 2, SurfaceBlocks.KEEP_TRIM)  # the plinth
	var along := vx if lz == 0 or lz == 3 else vz
	for course in range(maxi(2, y0), mini(top - 2, y1), 2):  # y0 is even (block origins)
		var joint := (along + (2 if (course >> 1) & 1 else 0)) & 3 == 0
		var brick: int = SurfaceBlocks.KEEP_GROUT if joint else [SurfaceBlocks.KEEP_STONE_A, SurfaceBlocks.KEEP_STONE_B, SurfaceBlocks.KEEP_STONE_C][_h((along + 2 * ((course >> 1) & 1)) >> 2, course >> 1) % 3]
		_fill(buffer, x, z, y0, y1, course, mini(course + 2, top - 2), brick)
	_fill(buffer, x, z, y0, y1, top - 2, top, SurfaceBlocks.KEEP_TRIM)  # the cornice
	# Lancet windows of firelight along the throne hall's inside walls.
	var fz := (vz + 0.5) / FINE
	if inside == CastleMap.FLOOR and fz < CastleMap.HALL.end.y and fz > CastleMap.HALL.position.y and (lx == 0 or lx == 3):
		var slot := fposmod(fz + 4.5, 9.0)
		if slot > 3.6 and slot < 5.4:
			var peak := 9 * FINE - int(absf(slot - 4.5) * 4.0)
			_fill(buffer, x, z, y0, y1, 3 * FINE, peak, SurfaceBlocks.KEEP_WINDOW)


func _other(mx: int, mz: int, current: int) -> int:
	if current >= 0: return current
	var i := map.index(mx, mz)
	if i < 0: return -1
	var k: int = map.kind[i]
	return -1 if k == CastleMap.WALL else k


func _column(buffer: VoxelBuffer, x: int, z: int, y0: int, y1: int, from: int, to: int, body: int, cap: int) -> void:
	_fill(buffer, x, z, y0, y1, from, to - 1, body)
	_fill(buffer, x, z, y0, y1, to - 1, to, cap)


func _fill(buffer: VoxelBuffer, x: int, z: int, y0: int, y1: int, from: int, to: int, block: int) -> void:
	var a := maxi(from, y0)
	var b := mini(to, y1)
	if b <= a: return
	buffer.fill_area(block, Vector3i(x, a - y0, z), Vector3i(x + 1, b - y0, z + 1), VoxelBuffer.CHANNEL_TYPE)
