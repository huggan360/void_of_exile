@tool
class_name IslandGenerator
extends VoxelGeneratorScript
## The Surface: a 4096 x 4096 m world baked by tools/surface/bake_surface.py
## (SurfaceMap) and streamed as 0.25 m voxels. The terrain node is scaled by
## 1 / FINE, so this generator works in voxels while the rest of the game
## keeps meters: column(), feature_at(), surface()... still answer per meter.
##
## Baked: the land, rivers, lakes, volcanoes, towns and farms, roads, trails,
## stairs, bridges and fences. Planned here from the seed: the biome features
## (ruins, shrines, towers...), breakable obstacles, trees and enemy packs.
## Fortresses and features are built from 1 m blocks (4 x 4 x 4 voxels each).
## Plans are immutable once built; worker threads only read.

const SEA_LEVEL := 8  # meters; at or below this is under the sea
const FINE := SurfaceMap.FINE
## Half the map's width (the playable area; the map is square, not round).
const RADIUS := float(SurfaceMap.HALF) - 80.0
const MAX_HEIGHT := SEA_LEVEL + 206  # the Mother Mount's summit stands at ~198 m
const OBSTACLE_CELL := 7
const TREE_CELL := 3
const PACK_CELL := 36  # enemy pack sites: at most one per cell
const PACK_KEEP_CLEAR := 26.0  # no packs this close to where players arrive
const TOWN_PACK_MARGIN := 14.0
const LAMP_SPACING := 30.0  # meters between lampposts along a road
const LAMP_SETBACK := [3.6, 4.4, 5.2]  # tried distances from the road's center line
const LAMP_CLEARANCE := 2.5  # obstacles keep this far from lampposts
const FEATURE_CELL_SHIFT := 4  # features are indexed in 16 x 16 m cells
const FEATURE_GAP := 8.0  # minimum meters between two features
## Flags where nothing grows or stands in the way.
const KEEP_OPEN := SurfaceMap.ROAD | SurfaceMap.TRAIL | SurfaceMap.FIELD | SurfaceMap.CLEAR | SurfaceMap.RIVER | SurfaceMap.LAKE | SurfaceMap.BRIDGE
## Breakable obstacles and features keep off these too.
const BUSY := KEEP_OPEN | SurfaceMap.TOWN
## Natural grounds whose borders fade over about a meter in single voxels
## (_fill_column): built ground (roads, plazas, tiles, farms, stairs) keeps
## sharp edges, and nothing blends under BLEND_FLAGS, across cliffs or steps.
const BLEND_GROUNDS := [SurfaceMap.Mat.DEFAULT, SurfaceMap.Mat.GRASS, SurfaceMap.Mat.MEADOW, SurfaceMap.Mat.FOREST,
	SurfaceMap.Mat.DIRT, SurfaceMap.Mat.SAND, SurfaceMap.Mat.ROCK, SurfaceMap.Mat.SNOW, SurfaceMap.Mat.TUNDRA,
	SurfaceMap.Mat.ASH, SurfaceMap.Mat.BASALT, SurfaceMap.Mat.DESERT_SAND, SurfaceMap.Mat.DEEP_SAND,
	SurfaceMap.Mat.SANDSTONE, SurfaceMap.Mat.BLUE_MOSS, SurfaceMap.Mat.DEEP_STONE, SurfaceMap.Mat.JUNGLE_GRASS,
	SurfaceMap.Mat.CRACKED, SurfaceMap.Mat.BLACK_SAND, SurfaceMap.Mat.ICE, SurfaceMap.Mat.OBSIDIAN, SurfaceMap.Mat.GRAVEL,
	SurfaceMap.Mat.MOSS_ROCK, SurfaceMap.Mat.MOOR_GRASS, SurfaceMap.Mat.HEATHER, SurfaceMap.Mat.AUTUMN_GRASS,
	SurfaceMap.Mat.LEAF_LITTER, SurfaceMap.Mat.SLATE, SurfaceMap.Mat.CRYSTAL_GROUND, SurfaceMap.Mat.STEPPE_GRASS,
	SurfaceMap.Mat.RED_EARTH, SurfaceMap.Mat.PALE_SAND, SurfaceMap.Mat.MARBLE]
const BLEND_FLAGS := SurfaceMap.ROAD | SurfaceMap.TRAIL | SurfaceMap.TOWN | SurfaceMap.FIELD | SurfaceMap.RIVER \
	| SurfaceMap.LAKE | SurfaceMap.BRIDGE
static var _blend_mask := 0
## Off: no soft edges (review tools compare with and without; set before the world is built).
static var blend_enabled := true

## Ground material -> [top block, under block, under depth (voxels)]; the
## deep rock comes from the biome (_deep).
const LAYERS := {
	SurfaceMap.Mat.GRASS: [SurfaceBlocks.GRASS, SurfaceBlocks.SOIL, 3],
	SurfaceMap.Mat.MEADOW: [SurfaceBlocks.MEADOW, SurfaceBlocks.SOIL, 3],
	SurfaceMap.Mat.FOREST: [SurfaceBlocks.FOREST_FLOOR, SurfaceBlocks.ROOTS, 3],
	SurfaceMap.Mat.DIRT: [SurfaceBlocks.SOIL, SurfaceBlocks.SOIL, 2],
	SurfaceMap.Mat.TRAIL: [SurfaceBlocks.DIRT_PATH, SurfaceBlocks.SOIL, 2],
	SurfaceMap.Mat.ROAD_COBBLE: [SurfaceBlocks.COBBLE, SurfaceBlocks.GRAVEL_FINE, 2],
	SurfaceMap.Mat.ROAD_DIRT: [SurfaceBlocks.DIRT_ROAD, SurfaceBlocks.SOIL, 2],
	SurfaceMap.Mat.PLAZA: [SurfaceBlocks.PLAZA_STONE, SurfaceBlocks.GRAVEL_FINE, 2],
	SurfaceMap.Mat.FARM: [SurfaceBlocks.FARM_SOIL, SurfaceBlocks.SOIL, 3],
	SurfaceMap.Mat.SAND: [SurfaceBlocks.SAND_FINE, SurfaceBlocks.SAND_FINE, 4],
	SurfaceMap.Mat.RIVERBED: [SurfaceBlocks.RIVERBED, SurfaceBlocks.GRAVEL_FINE, 2],
	SurfaceMap.Mat.ROCK: [SurfaceBlocks.STRATA_GREY, SurfaceBlocks.STRATA_GREY, 0],
	SurfaceMap.Mat.SNOW: [SurfaceBlocks.SNOW_FINE, SurfaceBlocks.SNOW_FINE, 2],
	SurfaceMap.Mat.TUNDRA: [SurfaceBlocks.TUNDRA_FINE, SurfaceBlocks.SOIL, 2],
	SurfaceMap.Mat.ASH: [SurfaceBlocks.ASH_FINE, SurfaceBlocks.BASALT, 2],
	SurfaceMap.Mat.BASALT: [SurfaceBlocks.BASALT, SurfaceBlocks.BASALT, 0],
	SurfaceMap.Mat.LAVA: [Blocks.LAVA, SurfaceBlocks.BASALT, 1],
	SurfaceMap.Mat.DESERT_SAND: [SurfaceBlocks.DESERT_FINE, SurfaceBlocks.DESERT_FINE, 4],
	SurfaceMap.Mat.DEEP_SAND: [SurfaceBlocks.DEEP_SAND_FINE, SurfaceBlocks.DEEP_SAND_FINE, 5],
	SurfaceMap.Mat.SANDSTONE: [SurfaceBlocks.STRATA_SAND, SurfaceBlocks.STRATA_SAND, 0],
	SurfaceMap.Mat.BLUE_MOSS: [SurfaceBlocks.BLUE_MOSS_FINE, Blocks.BLUE_ROCK, 2],
	SurfaceMap.Mat.DEEP_STONE: [SurfaceBlocks.DEEP_STONE_FINE, Blocks.DEEP_SLATE, 1],
	SurfaceMap.Mat.JUNGLE_GRASS: [SurfaceBlocks.JUNGLE_FINE, SurfaceBlocks.SOIL, 3],
	SurfaceMap.Mat.STAIRS: [SurfaceBlocks.PLANKS, SurfaceBlocks.PLANKS, 1],
	SurfaceMap.Mat.SEAFLOOR: [SurfaceBlocks.SEAFLOOR_FINE, SurfaceBlocks.SEAFLOOR_FINE, 3],
	SurfaceMap.Mat.CRACKED: [SurfaceBlocks.CRACKED_EARTH, SurfaceBlocks.DESERT_FINE, 2],
	SurfaceMap.Mat.BLACK_SAND: [SurfaceBlocks.BLACK_SAND, SurfaceBlocks.BASALT, 2],
	SurfaceMap.Mat.ICE: [SurfaceBlocks.ICE_FINE, SurfaceBlocks.ICE_FINE, 2],
	SurfaceMap.Mat.YARD: [SurfaceBlocks.YARD, SurfaceBlocks.SOIL, 2],
	SurfaceMap.Mat.ROAD_SAND: [SurfaceBlocks.ROAD_SAND, SurfaceBlocks.DESERT_FINE, 2],
	SurfaceMap.Mat.ROAD_ASH: [SurfaceBlocks.ROAD_ASH, SurfaceBlocks.BASALT, 2],
	SurfaceMap.Mat.ROAD_SNOW: [SurfaceBlocks.ROAD_SNOW, SurfaceBlocks.GRAVEL_FINE, 2],
	SurfaceMap.Mat.OBSIDIAN: [Blocks.OBSIDIAN, SurfaceBlocks.BASALT, 1],
	SurfaceMap.Mat.GRAVEL: [SurfaceBlocks.GRAVEL_FINE, SurfaceBlocks.SOIL, 2],
	SurfaceMap.Mat.MOSS_ROCK: [SurfaceBlocks.MOSS_ROCK, SurfaceBlocks.STRATA_GREY, 0],
	SurfaceMap.Mat.MOOR_GRASS: [SurfaceBlocks.MOOR_GRASS_FINE, SurfaceBlocks.SOIL, 3],
	SurfaceMap.Mat.HEATHER: [SurfaceBlocks.HEATHER_FINE, SurfaceBlocks.SOIL, 3],
	SurfaceMap.Mat.AUTUMN_GRASS: [SurfaceBlocks.AUTUMN_GRASS_FINE, SurfaceBlocks.SOIL, 3],
	SurfaceMap.Mat.LEAF_LITTER: [SurfaceBlocks.LEAF_LITTER_FINE, SurfaceBlocks.ROOTS, 3],
	SurfaceMap.Mat.SLATE: [SurfaceBlocks.SLATE_FINE, SurfaceBlocks.STRATA_SLATE, 1],
	SurfaceMap.Mat.CRYSTAL_GROUND: [SurfaceBlocks.CRYSTAL_FINE, SurfaceBlocks.STRATA_SLATE, 1],
	SurfaceMap.Mat.STEPPE_GRASS: [SurfaceBlocks.STEPPE_FINE, SurfaceBlocks.SOIL, 3],
	SurfaceMap.Mat.RED_EARTH: [SurfaceBlocks.RED_EARTH_FINE, SurfaceBlocks.RED_EARTH_FINE, 3],
	SurfaceMap.Mat.PALE_SAND: [SurfaceBlocks.PALE_SAND_FINE, SurfaceBlocks.PALE_SAND_FINE, 4],
	SurfaceMap.Mat.MARBLE: [SurfaceBlocks.MARBLE_FINE, SurfaceBlocks.STRATA_MARBLE, 1],
	SurfaceMap.Mat.SIDEWALK: [SurfaceBlocks.SIDEWALK, SurfaceBlocks.GRAVEL_FINE, 2],
	SurfaceMap.Mat.STONE_TILES: [SurfaceBlocks.STONE_TILES, SurfaceBlocks.GRAVEL_FINE, 2],
	SurfaceMap.Mat.MARBLE_FLOOR: [SurfaceBlocks.MARBLE_FLOOR, SurfaceBlocks.STONE_TILES, 2],
	SurfaceMap.Mat.FAN_COBBLE: [SurfaceBlocks.FAN_COBBLE, SurfaceBlocks.GRAVEL_FINE, 2],
	SurfaceMap.Mat.GRAVEL_ROAD: [SurfaceBlocks.GRAVEL_ROAD, SurfaceBlocks.SOIL, 2],
	SurfaceMap.Mat.STONE_WALL: [SurfaceBlocks.STONE_WALL, SurfaceBlocks.STONE_WALL, 0],
}

var realm_seed := 0
var map: SurfaceMap
var _biomes: Array[BiomeDef] = []
## Every planned feature (towns, fortresses, landmarks, biome structures).
var features: Array[RealmFeature] = []
## Each road as a list of points (for lampposts).
var roads: Array[PackedVector2Array] = []
var _feature_grid := {}  # Vector2i cell -> Array[RealmFeature]
var _shape_grid := {}  # the same, only features that reshape the ground (towns are baked)
var villages: Array[VillageFeature] = []
var strongholds: Array[StrongholdFeature] = []
var _lamps: Array[Dictionary] = []
var _lamp_grid := {}  # Vector2i (8 x 8 m cell) -> Array[Vector3], to keep obstacles away
var _deep := {}  # biome id -> deep rock block


static func _blends(mat: int, flags: int, shape: int) -> bool:
	if _blend_mask == 0:
		for m: int in BLEND_GROUNDS: _blend_mask |= 1 << m
	return mat >= 0 and mat < 64 and (_blend_mask >> mat) & 1 != 0 and flags & BLEND_FLAGS == 0 \
		and shape & SurfaceMap.CLIFF == 0
var mountain_cavern: MountainCavern
## The great peak above Snowbell (the winter campaign climbs it).
var _mountain_center := Vector2.ZERO
var _mountain_radius := 90.0
var _stair_clearance := {}  # 16 m cell -> nearby stair segments with walking heights


## layout: unused (the Surface is baked); kept for the world loader's call.
func _init(p_seed: int, _layout := {}) -> void:
	realm_seed = p_seed
	map = SurfaceMap.get_map()
	for id in Biomes.COUNT:
		_biomes.append(Biomes.get_biome(id))
	_deep = {Biomes.WOODS: SurfaceBlocks.STRATA_GREY, Biomes.BEACH: SurfaceBlocks.STRATA_GREY,
		Biomes.OCEAN: SurfaceBlocks.STRATA_GREY, Biomes.JUNGLE: SurfaceBlocks.STRATA_WARM,
		Biomes.FOSEN: SurfaceBlocks.STRATA_FROST, Biomes.DOOM: SurfaceBlocks.STRATA_DARK,
		Biomes.DESERT: SurfaceBlocks.STRATA_SAND, Biomes.DEEP_DESERT: SurfaceBlocks.STRATA_SAND,
		Biomes.BLUELAY: Blocks.BLUE_ROCK, Biomes.DEEP_DARK: Blocks.DEEP_SLATE,
		Biomes.MOONMOOR: SurfaceBlocks.STRATA_GREY, Biomes.EMBERLEAF: SurfaceBlocks.STRATA_WARM,
		Biomes.SHATTERPEAKS: SurfaceBlocks.STRATA_SLATE, Biomes.GOLDSTEPPE: SurfaceBlocks.STRATA_SAND,
		Biomes.PALE_RUINS: SurfaceBlocks.STRATA_MARBLE}
	_plan_from_map()
	_index_stair_clearance()
	_plan_features()
	mountain_cavern = MountainCavern.plan(map)
	if mountain_cavern != null: _add_feature(mountain_cavern)
	for f in features:
		if f.type == "lord_den": _dens.append(f)
	_plan_lamps()
	_find_mountain()


func _get_used_channels_mask() -> int:
	return 1 << VoxelBuffer.CHANNEL_TYPE


# --- Per-meter answers (the rest of the game) -----------------------------------------

## Vector2i(height of the top block in meters, biome id) for a column,
## including features. The ground (where feet stand) is one meter above.
func column(x: int, z: int) -> Vector2i:
	var base := _base_column(x, z)
	var fs: Variant = _shape_grid.get(Vector2i(x >> FEATURE_CELL_SHIFT, z >> FEATURE_CELL_SHIFT))
	if fs == null:
		return base
	var col := [base.x, -1, -1]
	for f: RealmFeature in fs:
		f.shape(x, z, col)
	return Vector2i(col[0], base.y)


func _base_column(x: int, z: int) -> Vector2i:
	return Vector2i(roundi(map.cell_height(x, z) / float(FINE)) - 1, map.cell_biome(x, z))


## Ground height (meters) at a point: the voxel column there, or a feature's
## flat ground.
func ground_y(x: float, z: float) -> float:
	var mx := floori(x)
	var mz := floori(z)
	if _shape_grid.has(Vector2i(mx >> FEATURE_CELL_SHIFT, mz >> FEATURE_CELL_SHIFT)):
		var d: Variant = _feature_detail(mx, mz)
		if d != null and int(d[1]) >= 0: return float(d[0]) + 1.0
	return map.ground_y(x, z)


## The block on top of a column (after features), e.g. to keep players off lava.
func surface_block(x: int, z: int) -> int:
	return _detail(x, z)[2]


## Height and block of whatever is highest in a column (walls and pillars
## included), as Vector2i(height, block id). For the minimap.
func top_of(x: int, z: int) -> Vector2i:
	var d := _detail(x, z)
	var h: int = d[0]
	var block: int = d[2]
	for i in range(4, d.size(), 3):
		if d[i + 2] != 0 and d[i + 1] - 1 >= h:
			h = d[i + 1] - 1
			block = d[i + 2]
	return Vector2i(h, block)


## The feature covering this column, or null. Structures win over regions.
## The biome lords' rings (read-only after planning, so workers may ask).
var _dens: Array[RealmFeature] = []


## Within `margin` metres of a biome lord's ring: trees, rocks, bushes and
## grass keep off it, so the ring stays clear.
func near_den(x: float, z: float, margin: float) -> bool:
	for f in _dens:
		var dx := x - f.center.x - 0.5
		var dz := z - f.center.y - 0.5
		var reach := f.radius + margin
		if dx * dx + dz * dz < reach * reach: return true
	return false


func _near_den(pos: Vector3, margin: float) -> bool:
	return near_den(pos.x, pos.z, margin)


func feature_at(x: int, z: int) -> RealmFeature:
	var fs: Variant = _feature_grid.get(Vector2i(x >> FEATURE_CELL_SHIFT, z >> FEATURE_CELL_SHIFT))
	if fs != null:
		for f: RealmFeature in fs:
			if f.covers(x, z):
				return f
	return null


## Full meter column: [height, biome id, top block, under block, then
## segments y0, y1, block...] (meters).
func _detail(x: int, z: int) -> Array:
	var d: Variant = _feature_detail(x, z)
	if d != null: return d
	var base := _base_column(x, z)
	var layer: Array = _layer(map.cell_ground(x, z), base.y)
	return [base.x, base.y, layer[0], layer[1]]


## A feature's meter column, or null where no feature reshapes it.
func _feature_detail(x: int, z: int) -> Variant:
	var fs: Variant = _shape_grid.get(Vector2i(x >> FEATURE_CELL_SHIFT, z >> FEATURE_CELL_SHIFT))
	if fs == null: return null
	var base := _base_column(x, z)
	var col := [base.x, -1, -1]
	var shaped := false
	for f: RealmFeature in fs:
		if f.shape(x, z, col): shaped = true
	if not shaped: return null
	var layer: Array = _layer(map.cell_ground(x, z), base.y)
	# A feature that only cuts spans out of the column (the Rootwell under the
	# Mother Mount) keeps the fine 0.25 m ground above them: slot 1 (otherwise the
	# biome id, read by nobody) is negative for such carve-only columns.
	var carve_only: bool = int(col[0]) == base.x and int(col[1]) < 0 and int(col[2]) < 0
	var out := [col[0], -1 - base.y if carve_only else base.y, col[1] if col[1] >= 0 else layer[0], col[2] if col[2] >= 0 else layer[1]]
	out.append_array(col.slice(3))
	return out


func _layer(mat: int, biome_id: int) -> Array:
	if mat == SurfaceMap.Mat.DEFAULT:
		var b := _biomes[biome_id]
		return [b.top_block, b.under_block, 2]
	return LAYERS.get(mat, [SurfaceBlocks.GRASS, SurfaceBlocks.SOIL, 3])


## Whether this meter column is road or town street (walking there is faster).
func is_road(x: int, z: int) -> bool:
	return map.cell_flags(x, z) & (SurfaceMap.ROAD | SurfaceMap.TRAIL) != 0


## Bridges always; water only while it is shallow enough to wade (rivers,
## lakes and the sea alike), so you can walk in and back out anywhere.
const WADE_DEPTH := 1.6


func walkable(x: float, z: float) -> bool:
	var mx := floori(x)
	var mz := floori(z)
	if map.cell_flags(mx, mz) & SurfaceMap.BRIDGE: return true
	var ground := ground_y(x, z)
	var w := map.cell_water(mx, mz)
	var surface := w / float(FINE) if w > 0 else SEA_LEVEL + 0.6
	return surface - ground < WADE_DEPTH


## Water surface (meters) here: a river, lake or the sea; -INF if dry.
func water_y(x: float, z: float) -> float:
	var w := map.cell_water(floori(x), floori(z))
	if w > 0: return w / float(FINE)
	return SEA_LEVEL + 0.6 if ground_y(x, z) < SEA_LEVEL + 0.6 else -INF


# --- Voxels -----------------------------------------------------------------------------

## One configured C++ generator per seed, shared by every realm (it only reads).
static var _natives := {}
static var _natives_lock := Mutex.new()


## The terrain's generator: the engine's C++ SurfaceVoxelGenerator when this
## build has it (engine/modules/voxel_surface), else this script. Both make
## exactly the same voxels (tools/check_surface_generator.tscn).
func terrain_generator() -> VoxelGenerator:
	if not ClassDB.class_exists(&"SurfaceVoxelGenerator"): return self
	_natives_lock.lock()
	var native: VoxelGenerator = _natives.get(realm_seed)
	if native == null:
		native = ClassDB.instantiate(&"SurfaceVoxelGenerator")
		if native.call(&"configure", native_config()): _natives[realm_seed] = native
		else:
			push_error("SurfaceVoxelGenerator: bad configuration; using the GDScript generator.")
			native = self
	_natives_lock.unlock()
	return native


## Everything the C++ generator reads: the map layers, the block tables, the
## names its column rules use, the overlays and every feature-shaped column
## (features are GDScript, so their columns are worked out here, once).
func native_config() -> Dictionary:
	var biome_top := PackedInt32Array()
	var biome_under := PackedInt32Array()
	for b: BiomeDef in _biomes:
		biome_top.append(b.top_block)
		biome_under.append(b.under_block)
	var overlay_keys := PackedInt32Array()
	var overlay_values: Array = []
	for key: Vector2i in map.overlays:
		overlay_keys.append_array([key.x, key.y])
		overlay_values.append(map.overlays[key])
	# Per 16 x 16 m cell, 256 offsets (z * 16 + x; -1 = not shaped) into
	# values: [height, top block, under block, segment count, y0, y1, block, ...].
	var cells := PackedInt32Array()
	var index := PackedInt32Array()
	var values := PackedInt32Array()
	for key: Vector2i in _shape_grid:
		cells.append_array([key.x, key.y])
		for z in 16:
			for x in 16:
				var d: Variant = _feature_detail((key.x << FEATURE_CELL_SHIFT) + x, (key.y << FEATURE_CELL_SHIFT) + z)
				if d == null:
					index.append(-1)
					continue
				index.append(values.size())
				# A negative segment count marks a carve-only column (see _feature_detail).
				var count: int = (d.size() - 4) / 3
				values.append_array([int(d[0]), int(d[2]), int(d[3]), -1 - count if int(d[1]) < 0 else count])
				for i in range(4, d.size() - 2, 3):
					values.append_array([int(d[i]), int(d[i + 1]), int(d[i + 2])])
	return {
		size = SurfaceMap.N,
		height = map.height, water = map.water, ground = map.ground, biome = map.biome, flora = map.flora,
		flags = map.flags, shape = map.shape, tiles = map.tiles,
		layers = LAYERS, layer_default = [SurfaceBlocks.GRASS, SurfaceBlocks.SOIL, 3],
		biome_top = biome_top, biome_under = biome_under, deep = _deep,
		blend_grounds = PackedInt32Array(BLEND_GROUNDS if blend_enabled else []),
		overlay_keys = overlay_keys, overlay_values = overlay_values,
		feature_cells = cells, feature_index = index, feature_values = values,
		names = {
			max_height_voxels = MAX_HEIGHT * FINE, outside_ground = SurfaceMap.Mat.SEAFLOOR, outside_biome = Biomes.OCEAN,
			mat_default = SurfaceMap.Mat.DEFAULT, mat_blue_moss = SurfaceMap.Mat.BLUE_MOSS, mat_ash = SurfaceMap.Mat.ASH,
			mat_lava = SurfaceMap.Mat.LAVA, mat_farm = SurfaceMap.Mat.FARM,
			flag_road = SurfaceMap.ROAD, flag_trail = SurfaceMap.TRAIL, flag_town = SurfaceMap.TOWN,
			flag_river = SurfaceMap.RIVER, flag_bridge = SurfaceMap.BRIDGE, busy = BUSY,
			shape_cliff = SurfaceMap.CLIFF, shape_vines = SurfaceMap.VINES, shape_rocky = SurfaceMap.ROCKY,
			blend_flags = BLEND_FLAGS,
			grass = SurfaceBlocks.GRASS, grass_lush = SurfaceBlocks.GRASS_LUSH, meadow = SurfaceBlocks.MEADOW,
			yard = SurfaceBlocks.YARD, dirt_road = SurfaceBlocks.DIRT_ROAD, gravel_fine = SurfaceBlocks.GRAVEL_FINE,
			riverbed = SurfaceBlocks.RIVERBED, blue_glow = Blocks.BLUE_GLOW, ember = Blocks.EMBER,
			dirt_path = SurfaceBlocks.DIRT_PATH, soil = SurfaceBlocks.SOIL, river_stone = SurfaceBlocks.RIVER_STONE,
			vine = SurfaceBlocks.VINE, vine_flower = SurfaceBlocks.VINE_FLOWER, strata_grey = SurfaceBlocks.STRATA_GREY,
		},
	}


func _generate_block(out_buffer: VoxelBuffer, origin: Vector3i, lod: int) -> void:
	if lod != 0:
		return
	var size := out_buffer.get_size()
	var mx0 := origin.x >> 2
	var mz0 := origin.z >> 2
	var mx1 := (origin.x + size.x - 1) >> 2
	var mz1 := (origin.z + size.z - 1) >> 2
	var featured := false
	for cz in range(mz0 >> FEATURE_CELL_SHIFT, (mz1 >> FEATURE_CELL_SHIFT) + 1):
		for cx in range(mx0 >> FEATURE_CELL_SHIFT, (mx1 >> FEATURE_CELL_SHIFT) + 1):
			if _shape_grid.has(Vector2i(cx, cz)): featured = true
	var span := map.tile_range(origin.x, origin.z)
	if size.x != 16 or size.z != 16:
		span = Vector2i(0, MAX_HEIGHT * FINE)
	if origin.y >= span.y + (100 if featured else 0):
		return  # all air
	var deep: int = _deep.get(map.cell_biome(mx0 + 2, mz0 + 2), SurfaceBlocks.STRATA_GREY)
	if not featured and origin.y + size.y <= span.x:
		out_buffer.fill(deep, VoxelBuffer.CHANNEL_TYPE)
		return
	var cache := {}
	for lz in size.z:
		for lx in size.x:
			var fx := origin.x + lx
			var fz := origin.z + lz
			var mx := fx >> 2
			var mz := fz >> 2
			if featured:
				var key := Vector2i(mx, mz)
				if not cache.has(key): cache[key] = _feature_detail(mx, mz)
				var d: Variant = cache[key]
				if d != null:
					if int(d[1]) < 0:  # carve-only: the fine column, then the feature's spans
						_fill_column(out_buffer, origin, lx, lz, fx, fz, mx, mz, deep)
						for i in range(4, d.size(), 3):
							_fill(out_buffer, origin, lx, lz, int(d[i]) * FINE, int(d[i + 1]) * FINE, d[i + 2])
					else:
						_fill_feature(out_buffer, origin, lx, lz, d, deep)
					_fill_overlays(out_buffer, origin, lx, lz, fx, fz)
					continue
			_fill_column(out_buffer, origin, lx, lz, fx, fz, mx, mz, deep)


## A legacy feature column: 1 m blocks drawn 4 voxels to a side.
func _fill_feature(buf: VoxelBuffer, origin: Vector3i, lx: int, lz: int, d: Array, deep: int) -> void:
	var h: int = d[0]
	_fill(buf, origin, lx, lz, -100000, (h - 2) * FINE, deep)
	_fill(buf, origin, lx, lz, (h - 2) * FINE, h * FINE, d[3])
	_fill(buf, origin, lx, lz, h * FINE, (h + 1) * FINE, d[2])
	for i in range(4, d.size(), 3):
		_fill(buf, origin, lx, lz, int(d[i]) * FINE, int(d[i + 1]) * FINE, d[i + 2])


func _fill_column(buf: VoxelBuffer, origin: Vector3i, lx: int, lz: int, fx: int, fz: int, mx: int, mz: int, deep: int) -> void:
	var top := map.fine_height(fx, fz)
	var mat := map.cell_ground(mx, mz)
	var biome_id := map.cell_biome(mx, mz)
	var bits := map.cell_shape(mx, mz)
	var flags := map.cell_flags(mx, mz)
	# Soft edges between natural grounds: the column takes the ground of the
	# meter cell its jittered position (-2..2 voxels each way) falls in, so a
	# border fades over about a meter in single voxels (SurfaceVoxelGenerator too).
	if blend_enabled and _blends(mat, flags, bits):
		var nx := (fx + floori(SurfaceMap.hash01(fx, fz, 21) * 5.0) - 2) >> 2
		var nz := (fz + floori(SurfaceMap.hash01(fx, fz, 22) * 5.0) - 2) >> 2
		if nx != mx or nz != mz:
			var other := map.cell_ground(nx, nz)
			if other != mat and _blends(other, map.cell_flags(nx, nz), map.cell_shape(nx, nz)) \
					and absi(map.cell_height(nx, nz) - map.cell_height(mx, mz)) <= FINE:
				mat = other
				biome_id = map.cell_biome(nx, nz)
	var layer: Array = _layer(mat, biome_id)
	var top_block: int = layer[0]
	var under: int = layer[1]
	var depth: int = layer[2]
	var r := SurfaceMap.hash01(fx, fz, 11)
	# Variety: lusher grass under the trees, meadows sprinkled with clover.
	if top_block == SurfaceBlocks.GRASS:
		var forest := map.cell_flora(mx, mz)
		if forest > 0.55: top_block = SurfaceBlocks.GRASS_LUSH
		elif r < 0.04: top_block = SurfaceBlocks.MEADOW
		elif flags & SurfaceMap.TOWN and r < 0.25: top_block = SurfaceBlocks.YARD
	elif top_block == SurfaceBlocks.DIRT_ROAD and r < 0.12:
		top_block = SurfaceBlocks.GRAVEL_FINE
	elif top_block == SurfaceBlocks.RIVERBED and r < 0.3:
		top_block = SurfaceBlocks.GRAVEL_FINE
	elif mat == SurfaceMap.Mat.BLUE_MOSS and r < 0.012:
		top_block = Blocks.BLUE_GLOW
	elif mat == SurfaceMap.Mat.ASH and r < 0.006:
		top_block = Blocks.EMBER
	elif mat == SurfaceMap.Mat.LAVA:
		top -= 1
	elif mat == SurfaceMap.Mat.FARM and (fz >> 1) & 1 == 1:
		top -= 1  # furrows
	# Stone walls show rock right under the grass lip (roads, trails and
	# stairs keep their own surface all the way over the edge).
	if bits & SurfaceMap.CLIFF and flags & (SurfaceMap.ROAD | SurfaceMap.TRAIL | SurfaceMap.BRIDGE) == 0:
		depth = 0
		if top_block in [SurfaceBlocks.DIRT_PATH, SurfaceBlocks.SOIL]: top_block = deep
	# Rough rock: a voxel up here and there.
	if bits & SurfaceMap.ROCKY and r > 0.72 and flags & BUSY == 0:
		top += 1
		if r > 0.9: top_block = deep if depth == 0 else top_block
	# Stones in the rivers, some breaking the surface.
	var w := map.cell_water(mx, mz)
	if w > 0 and flags & SurfaceMap.RIVER and flags & SurfaceMap.BRIDGE == 0:
		var clump := SurfaceMap.hash01(fx >> 1, fz >> 1, 12)
		if clump < 0.07:
			# Under the surface or clearly above it, never level with it
			# (the two would flicker against each other).
			top = maxi(top, w + [-2, -1, 1][int(clump * 40.0) % 3])
			top_block = SurfaceBlocks.RIVER_STONE
			depth = 0
		elif clump < 0.16:
			top += 1
			if top == w: top -= 2
			top_block = SurfaceBlocks.RIVER_STONE
	_fill(buf, origin, lx, lz, -100000, top - 1 - depth, deep)
	if depth > 0: _fill(buf, origin, lx, lz, top - 1 - depth, top - 1, under)
	_fill(buf, origin, lx, lz, top - 1, top, top_block)
	# Ivy on the walls: strands climbing from the foot of a wall.
	if bits & SurfaceMap.VINES:
		var wall := _wall_beside(fx, fz, mx, mz)
		if wall > top + 4 and SurfaceMap.hash01(fx, fz, 13) < 0.65:
			var reach := int((wall - top) * (0.35 + 0.65 * SurfaceMap.hash01(fx, fz, 14)))
			var vine := SurfaceBlocks.VINE_FLOWER if SurfaceMap.hash01(fx, fz, 15) < 0.15 else SurfaceBlocks.VINE
			_fill(buf, origin, lx, lz, top, top + reach, vine)
	_fill_overlays(buf, origin, lx, lz, fx, fz)


## The height of a wall right next to this voxel column (0 if none): only the
## voxels along the edge of the meter cell touch the wall.
func _wall_beside(fx: int, fz: int, mx: int, mz: int) -> int:
	var best := 0
	if fx & 3 == 3: best = maxi(best, map.cell_height(mx + 1, mz))
	if fx & 3 == 0: best = maxi(best, map.cell_height(mx - 1, mz))
	if fz & 3 == 3: best = maxi(best, map.cell_height(mx, mz + 1))
	if fz & 3 == 0: best = maxi(best, map.cell_height(mx, mz - 1))
	return best


func _fill_overlays(buf: VoxelBuffer, origin: Vector3i, lx: int, lz: int, fx: int, fz: int) -> void:
	var list: Variant = map.overlays.get(Vector2i(fx, fz))
	if list == null: return
	var segments: PackedInt32Array = list
	for i in range(0, segments.size(), 3):
		_fill(buf, origin, lx, lz, segments[i], segments[i + 1], segments[i + 2])


## Fills voxel range [y0, y1) of one column, clipped to the buffer.
func _fill(buf: VoxelBuffer, origin: Vector3i, lx: int, lz: int, y0: int, y1: int, value: int) -> void:
	var sy := buf.get_size().y
	var a := clampi(y0 - origin.y, 0, sy)
	var b := clampi(y1 - origin.y, 0, sy)
	if a < b:
		buf.fill_area(value, Vector3i(lx, a, lz), Vector3i(lx + 1, b, lz + 1), VoxelBuffer.CHANNEL_TYPE)


# --- Places -------------------------------------------------------------------------------

## Arrival in the capital's plaza. The second value points toward its portal.
func find_spawn() -> Array:
	var capital := villages[0]
	var at := Vector2(capital.center) + Vector2(0.5, 0.5) + Vector2(2.5, 2.5)
	return [surface(at), Vector2(0, 1)]


## Standing position on the ground at p (x/z).
func surface(p: Vector2) -> Vector3:
	return Vector3(p.x, ground_y(p.x, p.y), p.y)


## The baked towns, farms, fortresses and the launch pad.
func _plan_from_map() -> void:
	for s: Dictionary in map.settlements():
		var town := VillageFeature.from_baked(s, self)
		villages.append(town)
		_add_feature(town)
	for s: Dictionary in map.strongholds():
		var at := Vector2i(int(s.at[0]), int(s.at[1]))
		var toward := Vector2(at) + Vector2.from_angle(float(s.gate_angle)) * 10.0
		var fort := StrongholdFeature.plan(at, int(s.biome), int(s.height) - 1, int(s.seed), toward)
		fort.set_meta(&"gate_angle", float(s.gate_angle))
		strongholds.append(fort)
		_add_feature(fort)
	var rng := RandomNumberGenerator.new()
	rng.seed = realm_seed * 67 + 3
	for l: Dictionary in map.landmarks():
		var at := Vector2i(int(l.at[0]), int(l.at[1]))
		_add_feature(RealmFeature.create(str(l.type), at, true, int(l.height) - 1, rng))
	for r: Dictionary in map.data.get("roads", []):
		var points := PackedVector2Array()
		for p: Array in r.points: points.append(Vector2(p[0], p[1]))
		if points.size() >= 2: roads.append(points)


func _plan_features() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = realm_seed * 7 + 13
	for biome in _biomes:
		for spec in biome.features:
			var required: int = spec.get("required", 0)
			var count := required
			for i in spec.get("optional", 0):
				if rng.randf() < spec.get("chance", 0.5):
					count += 1
			for i in count:
				_place_feature(spec.type, biome.id, i < required, rng, spec.get("packs", []))


func _place_feature(type: String, biome_id: int, required: bool, rng: RandomNumberGenerator,
		packs: Array = []) -> void:
	# Required features get a second, looser pass so they always appear.
	for strict in ([true, false] if required else [true]):
		if _try_place_feature(type, biome_id, required, rng, strict):
			features[-1].packs = packs
			if type == "lord_den" and not packs.is_empty():
				var lord := str(packs[0].pack).trim_suffix("_den")
				if BiomeLords.LORDS.has(lord): features[-1].display_name = "%s's Ring" % BiomeLords.LORDS[lord].name
			return
	if required:
		push_warning("Could not place required feature '%s'" % type)


func _try_place_feature(type: String, biome_id: int, required: bool, rng: RandomNumberGenerator,
		strict: bool) -> bool:
	for attempt in (3000 if required else 300):
		var c := Vector2i(rng.randi_range(-int(RADIUS), int(RADIUS)), rng.randi_range(-int(RADIUS), int(RADIUS)))
		var base := _base_column(c.x, c.y)
		if base.y != biome_id or base.x < SEA_LEVEL:
			continue
		if type == "ravine" and base.x < SEA_LEVEL + 12:
			continue  # ravines cut into the mountains' flanks
		var f := RealmFeature.create(type, c, required, base.x, rng, _biomes[biome_id])
		if _fits(f, biome_id, strict):
			_add_feature(f)
			return true
	return false


## Registers a feature in the lookup grid.
func _add_feature(f: RealmFeature) -> void:
	features.append(f)
	for cz in range(f.bounds.position.y >> FEATURE_CELL_SHIFT, (f.bounds.end.y >> FEATURE_CELL_SHIFT) + 1):
		for cx in range(f.bounds.position.x >> FEATURE_CELL_SHIFT, (f.bounds.end.x >> FEATURE_CELL_SHIFT) + 1):
			if f is MountainCavern and not (f as MountainCavern).intersects_cell(cx, cz): continue
			var key := Vector2i(cx, cz)
			if not _feature_grid.has(key):
				_feature_grid[key] = []
			_feature_grid[key].append(f)
			if f.shapes_terrain():
				if not _shape_grid.has(key):
					_shape_grid[key] = []
				_shape_grid[key].append(f)


## strict: the whole feature must lie in its biome on fairly level ground,
## clear of towns, roads, rivers and fields.
func _fits(f: RealmFeature, biome_id: int, strict := true) -> bool:
	for other in features:
		if Vector2(f.center).distance_to(Vector2(other.center)) < f.radius + other.radius + FEATURE_GAP:
			return false
	var reach := maxf(f.radius, 4.0)
	for k in 9:
		var p := Vector2(f.center) + (Vector2.from_angle(k * TAU / 8.0) * reach if k < 8 else Vector2.ZERO)
		var x := floori(p.x)
		var z := floori(p.y)
		if map.cell_flags(x, z) & BUSY or map.cell_water(x, z) > 0:
			return false
		if not strict: continue
		var col := _base_column(x, z)
		if col.y != biome_id:
			return false
		if f.is_structure() and absi(col.x - f.base_height) > 2:
			return false  # structures need fairly flat ground
	return true


## Whether a column is road or town street.
func _near_town(p: Vector2) -> bool:
	for village in villages:
		if p.distance_to(Vector2(village.center)) < village.radius + TOWN_PACK_MARGIN:
			return true
	return false


func _find_mountain() -> void:
	var near := Vector2.ZERO
	for v in villages:
		if v.biome_id == Biomes.FOSEN and v.kind == "town": near = Vector2(v.center)
	var best := -1
	for z in range(-260, 261, 4):
		for x in range(-260, 261, 4):
			var p := near + Vector2(x, z)
			if map.cell_biome(floori(p.x), floori(p.y)) != Biomes.FOSEN: continue
			var h := map.cell_height(floori(p.x), floori(p.y))
			if h > best:
				best = h
				_mountain_center = p


# --- Lamps --------------------------------------------------------------------------------

## Lamppost spots beside the roads: [{pos, yaw}], the lantern arm over the road.
func lamp_sites() -> Array[Dictionary]:
	return _lamps


func _plan_lamps() -> void:
	for points in roads:
		var walked := LAMP_SPACING * 0.5
		var flip := 1.0
		for i in points.size() - 1:
			var seg := points[i + 1] - points[i]
			walked += seg.length()
			if walked < LAMP_SPACING:
				continue
			flip = -flip
			for setback: float in LAMP_SETBACK:
				var p := points[i] + seg.normalized().orthogonal() * setback * flip
				var x := floori(p.x)
				var z := floori(p.y)
				if not _lamp_spot_ok(x, z):
					continue
				var pos := Vector3(x + 0.5, ground_y(x + 0.5, z + 0.5), z + 0.5)
				var to_road := points[i] - Vector2(pos.x, pos.z)
				# The lantern arm points along the prefab's +x; turn +x toward the road.
				_lamps.append({pos = pos, yaw = atan2(-to_road.y, to_road.x)})
				var cell := Vector2i(x >> 3, z >> 3)
				if not _lamp_grid.has(cell):
					_lamp_grid[cell] = []
				_lamp_grid[cell].append(pos)
				walked = 0.0
				break


func _lamp_spot_ok(x: int, z: int) -> bool:
	var biome := _biomes[map.cell_biome(x, z)]
	if not biome.lampposts or map.cell_height(x, z) < (SEA_LEVEL + 1) * FINE:
		return false
	# Not in the gravel yard before a Rootwell mouth (the way in stays open).
	for entry: Dictionary in map.data.get("cavern", {}).get("entrances", []):
		var at := Vector2(float(entry.at[0]), float(entry.at[1]))
		if at.lerp(at * 1.05, 0.5).distance_to(Vector2(x + 0.5, z + 0.5)) < 16.0: return false
	var h := map.cell_height(x, z)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if absi(map.cell_height(x + dx, z + dz) - h) > 2 or map.cell_flags(x + dx, z + dz) & (KEEP_OPEN & ~SurfaceMap.CLEAR) \
					or feature_at(x + dx, z + dz) != null or map.cell_water(x + dx, z + dz) > 0:
				return false
	return true


func _near_lamp(pos: Vector3, distance: float) -> bool:
	var c := Vector2i(floori(pos.x) >> 3, floori(pos.z) >> 3)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			for lamp: Vector3 in _lamp_grid.get(c + Vector2i(dx, dz), []):
				if Vector2(lamp.x - pos.x, lamp.z - pos.z).length() < distance:
					return true
	return false


# --- Obstacles and trees ------------------------------------------------------------------

## Seeded breakable obstacles inside `area` (meters): [{id, prefab, biome,
## pos, yaw}]. Rocks, boulders, crystals... on open ground, never on roads,
## trails, fields, in towns or water, nor near the given points.
func obstacle_sites(area: Rect2i, keep_clear: Array[Vector3], keep_clear_radius: float) -> Array[Dictionary]:
	var sites: Array[Dictionary] = []
	for cz in range(ceili(float(area.position.y) / OBSTACLE_CELL), ceili(float(area.end.y) / OBSTACLE_CELL)):
		for cx in range(ceili(float(area.position.x) / OBSTACLE_CELL), ceili(float(area.end.x) / OBSTACLE_CELL)):
			var site := _obstacle_in_cell(cx, cz)
			if site.is_empty():
				continue
			var pos: Vector3 = site.pos
			var blocked := false
			for p in keep_clear:
				blocked = blocked or Vector2(p.x - pos.x, p.z - pos.z).length() < keep_clear_radius
			if not blocked:
				sites.append(site)
	return sites


func _obstacle_in_cell(cx: int, cz: int) -> Dictionary:
	var x := cx * OBSTACLE_CELL + 1 + int(_hash(cx, cz, 21) * (OBSTACLE_CELL - 2))
	var z := cz * OBSTACLE_CELL + 1 + int(_hash(cx, cz, 22) * (OBSTACLE_CELL - 2))
	var biome := _biomes[map.cell_biome(x, z)]
	if biome.obstacles.is_empty() or _hash(cx, cz, 23) >= biome.obstacle_density:
		return {}
	var prefab_name := _pick(biome.obstacles, _hash(cx, cz, 24))
	var prefab := ObstacleLibrary.get_prefab(prefab_name)
	var half := ceili(maxf(prefab.footprint.x, prefab.footprint.y) * 0.5)
	var lowest := INF
	var highest := -INF
	for offset in [Vector2i.ZERO, Vector2i(-half, -half), Vector2i(half, -half), Vector2i(-half, half), Vector2i(half, half)]:
		var ox: int = x + offset.x
		var oz: int = z + offset.y
		if map.cell_flags(ox, oz) & BUSY or map.cell_ground(ox, oz) in [SurfaceMap.Mat.SIDEWALK, SurfaceMap.Mat.STONE_TILES] or map.cell_water(ox, oz) > 0 or feature_at(ox, oz) != null or _near_den(Vector3(ox, 0, oz), 2.0):
			return {}
		var h := map.cell_height(ox, oz) / float(FINE)
		lowest = minf(lowest, h)
		highest = maxf(highest, h)
	if highest - lowest > 1.0 or lowest < SEA_LEVEL + 0.5:
		return {}
	var pos := Vector3(x + 0.5, lowest, z + 0.5)
	if _near_lamp(pos, maxf(prefab.footprint.x, prefab.footprint.y) * 0.5 + LAMP_CLEARANCE):
		return {}
	return {id = "%d_%d" % [cx, cz], prefab = prefab_name, biome = biome.id, pos = pos,
		yaw = _hash(cx, cz, 25) * TAU}


## What trees grow where (prefab -> weight), by biome; the forest's mood
## changes from patch to patch (birch groves, autumn maples, blossom).
const TREES := {
	Biomes.WOODS: [{"surface/oak_round": 6, "surface/oak_tall": 3, "surface/birch": 1, "surface/pine_tall": 1},
		{"surface/birch": 6, "surface/oak_round": 1, "surface/blossom": 0.6},
		{"surface/maple": 3, "surface/maple_red": 2, "surface/maple_gold": 2, "surface/oak_round": 1},
		{"surface/fir": 3, "surface/pine_tall": 3, "surface/oak_tall": 1}],
	Biomes.JUNGLE: [{"surface/jungle_giant": 3, "surface/palm": 1, "surface/oak_tall": 1}],
	Biomes.FOSEN: [{"surface/fir_snow": 4, "surface/fir_snow_tall": 3, "surface/fir": 1, "surface/birch": 0.4}],
	Biomes.BEACH: [{"surface/palm": 1}],
	Biomes.DESERT: [{"surface/saguaro": 3, "surface/acacia": 2, "surface/palm": 0.5}],
	Biomes.DEEP_DESERT: [{"surface/saguaro": 2, "surface/dead_tree": 1}],
	Biomes.DOOM: [{"surface/burnt_tree": 3, "surface/dead_tree": 1}],
	Biomes.BLUELAY: [{"surface/mushroom_giant": 3, "surface/willow": 1}],
	Biomes.DEEP_DARK: [{"surface/swamp_willow": 4, "surface/swamp_snag": 2, "surface/deep_lantern_tree": 1},
		{"surface/swamp_willow": 2, "surface/deep_lantern_tree": 2, "surface/ash_spire": 1}],
	# The outer ring.
	Biomes.MOONMOOR: [{"surface/moon_birch": 3, "surface/moon_birch_tall": 2}, {"surface/moon_birch_tall": 2, "surface/dead_tree": 1}],
	Biomes.EMBERLEAF: [{"surface/ember_maple": 3, "surface/amber_maple": 3, "surface/gold_oak": 2},
		{"surface/gold_oak": 3, "surface/amber_maple": 2, "surface/oak_round": 1}],
	Biomes.SHATTERPEAKS: [{"surface/shard_pine": 4, "surface/shard_pine_snow": 2}],
	Biomes.GOLDSTEPPE: [{"surface/acacia_wide": 3, "surface/baobab": 1, "surface/acacia": 1}],
	Biomes.PALE_RUINS: [{"surface/pale_tree": 3, "surface/dead_tree": 1}],
}
## The Mother Mount (tools/surface/mother_mount.py FOOT): its shelves grow cherry blossom.
const MOUNT_RADIUS := 540.0
const MOUNT_TREES := {"surface/blossom": 5, "surface/maple_red": 1, "surface/oak_round": 1, "surface/birch": 0.6}
## How thick each biome's forest grows (Fosen's tall firs are spread out so
## you can walk between them).
const TREE_DENSITY := {Biomes.FOSEN: 0.24, Biomes.WOODS: 0.684, Biomes.JUNGLE: 0.9, Biomes.DOOM: 0.3, Biomes.DEEP_DARK: 0.55,
	Biomes.MOONMOOR: 0.45, Biomes.EMBERLEAF: 0.75, Biomes.SHATTERPEAKS: 0.4, Biomes.GOLDSTEPPE: 0.8, Biomes.PALE_RUINS: 0.6}
## Near water: willows and reeds in the green biomes.
const WATERSIDE := {"surface/willow": 3, "surface/birch": 1}


## Trees in `area` (meters), the same on the server (trunk collision) and
## every client (meshes): [{prefab, pos, yaw, scale, biome}].
func tree_sites(area: Rect2i, keep_clear: Array[Vector3], keep_clear_radius: float) -> Array[Dictionary]:
	var sites: Array[Dictionary] = []
	var rocks := {}  # obstacle cell -> its site (or {}), looked up once
	for cz in range(ceili(float(area.position.y) / TREE_CELL), ceili(float(area.end.y) / TREE_CELL)):
		for cx in range(ceili(float(area.position.x) / TREE_CELL), ceili(float(area.end.x) / TREE_CELL)):
			var fx := (cx + 0.15 + _hash(cx, cz, 61) * 0.7) * TREE_CELL
			var fz := (cz + 0.15 + _hash(cx, cz, 62) * 0.7) * TREE_CELL
			var x := floori(fx)
			var z := floori(fz)
			var density: float = map.cell_flora(x, z) * TREE_DENSITY.get(map.cell_biome(x, z), 1.0)
			if _hash(cx, cz, 63) >= density * 0.62:
				continue
			if map.cell_flags(x, z) & KEEP_OPEN or map.cell_ground(x, z) in [SurfaceMap.Mat.SIDEWALK, SurfaceMap.Mat.STONE_TILES] or map.cell_water(x, z) > 0 or map.cell_shape(x, z) & SurfaceMap.CLIFF:
				continue
			var b := map.cell_biome(x, z)
			var groups: Array = TREES.get(b, [])
			if groups.is_empty():
				continue
			var mood := _mood(x, z)
			var choice: Dictionary = groups[mini(int(mood * groups.size()), groups.size() - 1)]
			if b in [Biomes.WOODS, Biomes.JUNGLE, Biomes.BLUELAY] and _near_water(x, z):
				choice = WATERSIDE
			elif b == Biomes.WOODS and Vector2(x, z).length() < MOUNT_RADIUS:
				choice = MOUNT_TREES  # cherry blossom up the Mother Mount
			var prefab := _pick(choice, _hash(cx, cz, 64))
			var pos := Vector3(fx, map.ground_y(fx, fz) - 0.1, fz)
			var scale := 0.8 + _hash(cx, cz, 66) * 0.45
			if pos.y < SEA_LEVEL + 0.6:
				continue
			if not _tree_clears_stairs(pos, prefab, scale): continue
			var blocked := false
			for p in keep_clear:
				blocked = blocked or Vector2(p.x - pos.x, p.z - pos.z).length() < keep_clear_radius
			if blocked or feature_at(x, z) != null or _near_den(pos, 5.0) or _near_lamp(pos, 2.0) or _near_obstacle(pos, rocks):
				continue
			sites.append({prefab = prefab, pos = pos, yaw = _hash(cx, cz, 65) * TAU,
				scale = scale, biome = b})
	return sites


## Reserve the full canopy around stairs, including trees rooted below them.
## Both near trees and distant forest use tree_sites, so the clearing agrees.
func _index_stair_clearance() -> void:
	for stair: Dictionary in map.data.get("stairways", []):
		var points: Array = stair.points
		for i in range(0, points.size() - 1, 4):
			var j := mini(i + 4, points.size() - 1)
			var a := Vector2(float(points[i][0]), float(points[i][1]))
			var b := Vector2(float(points[j][0]), float(points[j][1]))
			var bounds := Rect2(a, Vector2.ZERO).expand(b).grow(24.0)
			var segment := {a = a, b = b, ay = map.ground_y(a.x, a.y), by = map.ground_y(b.x, b.y), half = float(stair.half)}
			for z in range(floori(bounds.position.y / 16.0), floori(bounds.end.y / 16.0) + 1):
				for x in range(floori(bounds.position.x / 16.0), floori(bounds.end.x / 16.0) + 1):
					var key := Vector2i(x, z)
					if not _stair_clearance.has(key): _stair_clearance[key] = []
					_stair_clearance[key].append(segment)


func stair_walking_area(at: Vector2) -> bool:
	var key := Vector2i(floori(at.x / 16.0), floori(at.y / 16.0))
	for segment: Dictionary in _stair_clearance.get(key, []):
		var nearest := Geometry2D.get_closest_point_to_segment(at, segment.a, segment.b)
		if at.distance_to(nearest) < float(segment.half) + 0.6: return true
	return false


func _tree_clears_stairs(pos: Vector3, name: String, scale: float) -> bool:
	var key := Vector2i(floori(pos.x / 16.0), floori(pos.z / 16.0))
	if not _stair_clearance.has(key): return true
	var prefab := ObstacleLibrary.get_prefab(name)
	var radius := prefab.footprint.length() * scale * 0.5 + 0.75
	var at := Vector2(pos.x, pos.z)
	for segment: Dictionary in _stair_clearance[key]:
		var a: Vector2 = segment.a
		var b: Vector2 = segment.b
		var nearest := Geometry2D.get_closest_point_to_segment(at, a, b)
		if at.distance_to(nearest) > float(segment.half) + radius: continue
		var u := a.distance_to(nearest) / maxf(a.distance_to(b), 0.01)
		var height := lerpf(float(segment.ay), float(segment.by), u)
		if pos.y < height + 3.0 and pos.y + prefab.height * scale > height - 0.5: return false
	return true


## 0..1 slowly varying across the land: which kind of wood grows here.
func _mood(x: int, z: int) -> float:
	var a := _hash(x >> 6, z >> 6, 71)
	var b := _hash((x >> 6) + 1, z >> 6, 71)
	var c := _hash(x >> 6, (z >> 6) + 1, 71)
	var d := _hash((x >> 6) + 1, (z >> 6) + 1, 71)
	var tx := smoothstep(0.0, 1.0, (x & 63) / 64.0)
	var tz := smoothstep(0.0, 1.0, (z & 63) / 64.0)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), tz)


func _near_water(x: int, z: int) -> bool:
	for o in [Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4)]:
		if map.cell_water(x + o.x, z + o.y) > 0: return true
	return false


func _near_obstacle(pos: Vector3, rocks: Dictionary) -> bool:
	var cx := floori(pos.x / OBSTACLE_CELL)
	var cz := floori(pos.z / OBSTACLE_CELL)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := Vector2i(cx + dx, cz + dz)
			if not rocks.has(key): rocks[key] = _obstacle_in_cell(key.x, key.y)
			var site: Dictionary = rocks[key]
			if not site.is_empty() and Vector2(site.pos.x - pos.x, site.pos.z - pos.z).length() < 3.0:
				return true
	return false


# --- Enemies ----------------------------------------------------------------------------------

## Wild packs per square kilometre of a biome's land (split among its species by
## their densities, which makes each species' cap). 36 until 2026-12-09: the
## user barely met any enemies.
const WILD_PER_KM2 := 110.0
## Ordinary fauna on top, per square kilometre (2026-12-15: the user found the
## world too empty). Only packs without a god in them: Bluelay, Fosen, Doom, the
## deserts and the Deep Dark were mostly lone gods (finite, rare drops), so they
## felt empty. A second pass with its own seed and ids (wild2f_), so the first
## plan, and kills saved against it, stay as they were.
const FAUNA_PER_KM2 := 70.0
## No enemy lives on the Mother Mount (its first riser is at about 400 m, the
## shelves' edges wander up to ~27 m) or in the Rootwell beneath it: the whole
## hill out past the cave mouths' yards is a no-go zone. Its foothills are not.
const MOUNT_NO_ENEMIES := 450.0
## Packs keep this far from a travel beacon (where travellers arrive).
const BEACON_PACK_CLEAR := 45.0

var _wild: Array[Dictionary] = []
var _wild_by_cell := {}  # Vector2i (WILD_CELL) -> [site index]
const WILD_CELL := 64
var _beacon_spots: Array[Vector2] = []


## Whether enemy packs may live at `p` (x, z): not on the Mother Mount or in
## the Rootwell, not in or by a town, not by a travel beacon.
func enemies_allowed(p: Vector2) -> bool:
	if p.length() < MOUNT_NO_ENEMIES or _near_town(p): return false
	if _beacon_spots.is_empty():
		for b: Dictionary in map.data.get("beacons", []):
			_beacon_spots.append(Vector2(float(b.at[0]) + 0.5, float(b.at[1]) + 0.5))
	for b in _beacon_spots:
		if p.distance_to(b) < BEACON_PACK_CLEAR: return false
	return true


## Rolls where every wild pack lives in this world, once (the realm record's
## spawn_seed, new for each new realm): each biome gets packs by its area, each
## species up to its share, on dry walkable ground clear of towns, roads, water,
## features, beacons and the Mother Mount. They never respawn (finite): kill them
## all and the land is clear. Spots are drawn from the biome's own land, so small
## biomes (Shores, Deep Desert) fill up too.
func plan_wild_packs(spawn_seed: int) -> void:
	_wild.clear()
	_wild_by_cell.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = spawn_seed
	var half := SurfaceMap.HALF
	var land := {}  # biome -> [32 m cell corners on land]
	for z in range(-half, half, 32):
		for x in range(-half, half, 32):
			var b := map.cell_biome(x, z)
			if map.cell_height(x, z) <= SEA_LEVEL * FINE: continue
			if not land.has(b): land[b] = []
			land[b].append(Vector2i(x, z))
	for b: int in land:
		var biome := _biomes[b]
		if biome.enemy_packs.is_empty(): continue
		var cells: Array = land[b]
		var budget: float = WILD_PER_KM2 * float(cells.size()) * 32.0 * 32.0 / 1_000_000.0
		var total := 0.0
		for entry in biome.enemy_packs: total += float(entry.density)
		for entry in biome.enemy_packs:
			var cap := maxi(1, roundi(budget * float(entry.density) / total))
			var placed := 0
			for attempt in cap * 40:
				if placed >= cap: break
				var cell: Vector2i = cells[rng.randi_range(0, cells.size() - 1)]
				var x := clampi(cell.x + rng.randi_range(0, 31), -half + 8, half - 8)
				var z := clampi(cell.y + rng.randi_range(0, 31), -half + 8, half - 8)
				if map.cell_biome(x, z) != b or not _wild_spot_ok(x, z): continue
				var pos := surface(Vector2(x + 0.5, z + 0.5))
				# "wild2_": the ids of the denser plan (2026-12-09), so kills saved
				# against the old plan's spots never clear an unrelated new one.
				var site := {id = "wild2_%d" % _wild.size(), pack = str(entry.pack), pos = pos, finite = true,
						seed = rng.randi_range(0, 999_999) + realm_seed}
				var key := Vector2i(floori(x / float(WILD_CELL)), floori(z / float(WILD_CELL)))
				if not _wild_by_cell.has(key): _wild_by_cell[key] = []
				_wild_by_cell[key].append(_wild.size())
				_wild.append(site)
				placed += 1

	# Second pass: more ordinary fauna (FAUNA_PER_KM2).
	var fauna_rng := RandomNumberGenerator.new()
	fauna_rng.seed = spawn_seed + 7919
	var fauna_count := 0
	var biome_ids := land.keys()
	biome_ids.sort()  # the same order on every machine
	for b: int in biome_ids:
		var entries: Array = _biomes[b].enemy_packs.filter(func(e: Dictionary) -> bool: return _ordinary_fauna(str(e.pack)))
		if entries.is_empty(): continue
		var cells: Array = land[b]
		var budget: float = FAUNA_PER_KM2 * float(cells.size()) * 32.0 * 32.0 / 1_000_000.0
		var total := 0.0
		for entry in entries: total += float(entry.density)
		for entry in entries:
			var cap := maxi(1, roundi(budget * float(entry.density) / total))
			var placed := 0
			for attempt in cap * 40:
				if placed >= cap: break
				var cell: Vector2i = cells[fauna_rng.randi_range(0, cells.size() - 1)]
				var x := clampi(cell.x + fauna_rng.randi_range(0, 31), -half + 8, half - 8)
				var z := clampi(cell.y + fauna_rng.randi_range(0, 31), -half + 8, half - 8)
				if map.cell_biome(x, z) != b or not _wild_spot_ok(x, z): continue
				var site := {id = "wild2f_%d" % fauna_count, pack = str(entry.pack), pos = surface(Vector2(x + 0.5, z + 0.5)),
						finite = true, seed = fauna_rng.randi_range(0, 999_999) + realm_seed}
				var key := Vector2i(floori(x / float(WILD_CELL)), floori(z / float(WILD_CELL)))
				if not _wild_by_cell.has(key): _wild_by_cell[key] = []
				_wild_by_cell[key].append(_wild.size())
				_wild.append(site)
				fauna_count += 1
				placed += 1


## A pack with no god in it (members and leader): plain fauna for the second pass.
static func _ordinary_fauna(pack_id: String) -> bool:
	var def := Enemies.pack(pack_id)
	var ids: Array = def.get("members", []).map(func(m: Dictionary) -> String: return str(m.enemy))
	if def.has("leader"): ids.append(str(def.leader.enemy))
	for id: String in ids:
		var enemy := Enemies.get_def(id)
		if enemy == null or enemy.is_god: return false
	return true


func _wild_spot_ok(x: int, z: int) -> bool:
	if feature_at(x, z) != null or not enemies_allowed(Vector2(x + 0.5, z + 0.5)): return false
	if not walkable(x + 0.5, z + 0.5) or map.cell_flags(x, z) & (SurfaceMap.ROAD | SurfaceMap.LAKE | SurfaceMap.RIVER | SurfaceMap.TOWN): return false
	# Packs keep their distance from each other.
	var key := Vector2i(floori(x / float(WILD_CELL)), floori(z / float(WILD_CELL)))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			for i: int in _wild_by_cell.get(key + Vector2i(dx, dz), []):
				var p: Vector3 = _wild[i].pos
				if Vector2(p.x - x, p.z - z).length() < 30.0: return false
	return true


## Every wild pack planned for this world (map screens, checks).
func wild_packs() -> Array[Dictionary]:
	return _wild


## Enemy pack sites inside `area`: [{id, pack, pos, seed}]: the world's wild
## packs (plan_wild_packs) and the packs that live at features.
func pack_sites(area: Rect2i, keep_clear: Array[Vector3]) -> Array[Dictionary]:
	var sites: Array[Dictionary] = []
	if not _wild.is_empty():
		for cz in range(floori(area.position.y / float(WILD_CELL)), floori((area.end.y - 1) / float(WILD_CELL)) + 1):
			for cx in range(floori(area.position.x / float(WILD_CELL)), floori((area.end.x - 1) / float(WILD_CELL)) + 1):
				for i: int in _wild_by_cell.get(Vector2i(cx, cz), []):
					var site: Dictionary = _wild[i]
					var p: Vector3 = site.pos
					if not area.has_point(Vector2i(floori(p.x), floori(p.z))): continue
					var blocked := false
					for k in keep_clear:
						blocked = blocked or Vector2(k.x - p.x, k.z - p.z).length() < PACK_KEEP_CLEAR
					if not blocked: sites.append(site)
		sites.append_array(_feature_pack_sites(area, keep_clear))
		return sites
	for cz in range(floori(float(area.position.y) / PACK_CELL), ceili(float(area.end.y) / PACK_CELL)):
		for cx in range(floori(float(area.position.x) / PACK_CELL), ceili(float(area.end.x) / PACK_CELL)):
			var x := cx * PACK_CELL + 4 + int(_hash(cx, cz, 41) * (PACK_CELL - 8))
			var z := cz * PACK_CELL + 4 + int(_hash(cx, cz, 42) * (PACK_CELL - 8))
			if not area.has_point(Vector2i(x, z)):
				continue  # belongs to a neighbouring chunk
			var biome := _biomes[map.cell_biome(x, z)]
			if biome.enemy_packs.is_empty() or feature_at(x, z) != null or not enemies_allowed(Vector2(x + 0.5, z + 0.5)):
				continue
			if not walkable(x + 0.5, z + 0.5) or map.cell_flags(x, z) & (SurfaceMap.ROAD | SurfaceMap.LAKE):
				continue
			var weights := {}
			var density := 0.0
			for entry in biome.enemy_packs:
				weights[entry.pack] = entry.density
				density += entry.density
			if _hash(cx, cz, 43) >= density:
				continue
			var pos := surface(Vector2(x + 0.5, z + 0.5))
			var blocked := false
			for p in keep_clear:
				blocked = blocked or Vector2(p.x - pos.x, p.z - pos.z).length() < PACK_KEEP_CLEAR
			if blocked:
				continue
			sites.append({id = "pack_%d_%d" % [cx, cz], pack = _pick(weights, _hash(cx, cz, 44)), pos = pos,
					seed = int(_hash(cx, cz, 45) * 1_000_000) + realm_seed})
	sites.append_array(_feature_pack_sites(area, keep_clear))
	return sites


## Packs that live at a structure (crabs at the Tide Rocks, spirits in
## ruins, the bosses in their fortresses): each feature's `packs`
## ([{pack, chance, offset}]) roll once from the realm seed.
func _feature_pack_sites(area: Rect2i, keep_clear: Array[Vector3]) -> Array[Dictionary]:
	var sites: Array[Dictionary] = []
	for f in features:
		if f.packs.is_empty():
			continue
		var weights := {}
		var chance := 0.0
		var offsets := {}
		var always: Array = []
		for entry in f.packs:
			if entry.chance >= 1.0:
				always.append(entry)
				continue
			weights[entry.pack] = entry.chance
			chance += entry.chance
			offsets[entry.pack] = entry.get("offset", 0.0)
		var picks: Array = []
		for k in always.size():
			picks.append([always[k].pack, float(always[k].get("offset", 0.0)), k])
		if chance > 0.0 and _hash(f.center.x, f.center.y, 46) < chance:
			var pack := _pick(weights, _hash(f.center.x, f.center.y, 47))
			picks.append([pack, float(offsets[pack]), always.size()])
		for pick: Array in picks:
			var k: int = pick[2]
			var angle := _hash(f.center.x + k * 17, f.center.y, 48) * TAU
			var at: Vector2 = Vector2(f.center) + Vector2.from_angle(angle) * pick[1]
			var x := floori(at.x)
			var z := floori(at.y)
			if not area.has_point(Vector2i(x, z)):
				continue  # another chunk's
			var pos := Vector3(x + 0.5, ground_y(x + 0.5, z + 0.5), z + 0.5)
			var blocked := not enemies_allowed(Vector2(x + 0.5, z + 0.5))
			for p in keep_clear:
				blocked = blocked or Vector2(p.x - pos.x, p.z - pos.z).length() < PACK_KEEP_CLEAR
			if not blocked:
				sites.append({id = "feature_%d_%d%s" % [f.center.x, f.center.y, "" if k == 0 else "_%d" % k], pack = pick[0], pos = pos,
						seed = int(_hash(f.center.x + k, f.center.y, 49) * 1_000_000) + realm_seed})
	return sites


## Works before streamed terrain colliders are ready. Rejects structure
## interiors, walls, water and ground rising through the body's footprint.
func enemy_spawn_clear(pos: Vector3, radius: float, height: float, allow_towns := false) -> bool:
	var reach := radius + 0.12
	for z in range(floori(pos.z - reach), floori(pos.z + reach) + 1):
		for x in range(floori(pos.x - reach), floori(pos.x + reach) + 1):
			var feature := feature_at(x, z)
			if feature != null and feature.is_structure() and feature.type not in ["stronghold", "lord_den"] and not (allow_towns and feature is VillageFeature):
				return false
			if not walkable(x + 0.5, z + 0.5):
				return false
			var detail: Variant = _feature_detail(x, z)
			if detail == null:
				if map.cell_height(x, z) / float(FINE) > pos.y + 0.6:
					return false
				continue
			if detail[0] + 1 > pos.y + 0.15 or Blocks.is_hazard(detail[2]):
				return false
			for i in range(4, detail.size(), 3):
				if detail[i] < pos.y + height + 0.15 and detail[i + 1] > pos.y + 0.10:
					return false
	return not Blocks.is_hazard(surface_block(floori(pos.x), floori(pos.z)))


# --- Helpers -------------------------------------------------------------------------------

func _pick(weights: Dictionary, r: float) -> String:
	var total := 0.0
	for w in weights.values():
		total += w
	r *= total
	for key in weights:
		r -= weights[key]
		if r <= 0.0:
			return key
	return weights.keys()[-1]


## Deterministic 0..1 value for a coordinate pair, mixed with the realm seed.
func _hash(x: int, z: int, salt: int) -> float:
	var n := x * 374761393 + z * 668265263 + (realm_seed + salt * 1013) * 982451653
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xFFFFFF) / float(0xFFFFFF)
