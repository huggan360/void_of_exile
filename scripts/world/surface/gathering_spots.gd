class_name GatheringSpots
extends RefCounted
## Lazy, scene-free Surface sites. Both peers resolve a cell from the same
## realm seed and baked map; no prop data or placement lists cross the wire.
const CELL := 80
const REACH := 3.5
const RESPAWN_MIN := 480.0
const RESPAWN_MAX := 900.0
const KINDS := ["herb", "mushroom", "wood", "ore", "crystal", "bone", "glimmer"]
const DEFS := {
	herb = {title = "Herb patch", action = "Pick", item = "M_herb"},
	mushroom = {title = "Mushroom ring", action = "Pick", item = "M_mushroom"},
	wood = {title = "Fallen log", action = "Gather", item = "M_wood"},
	ore = {title = "Ore vein", action = "Mine", item = "M_ore"},
	crystal = {title = "Crystal cluster", action = "Mine", item = "M_crystal"},
	bone = {title = "Bone pile", action = "Gather", item = "M_bone"},
	glimmer = {title = "Glimmer stone", action = "Gather", item = "M_dust"},
}
const TOAST_NAMES := {
	M_herb = "Herbs", M_mushroom = "Glowcaps", M_wood = "Enchanted Wood", M_ore = "Iron Ore",
	M_crystal = "Mana Crystals", M_gem = "Rough Gems", M_bone = "Bone Shards", M_hide = "Beast Hide",
	M_dust = "Magic Dust", M_seed = "Rare Seeds", M_fragment = "Ancient Fragments",
}

var generator: IslandGenerator
var _keep_clear: Array[Vector3] = []
var _cache := {}


func _init(source: IslandGenerator, keep_clear: Array[Vector3] = []) -> void:
	generator = source
	_keep_clear = keep_clear


static func cell_at(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))


static func site_id(cell: Vector2i) -> String:
	return "%d_%d" % [cell.x, cell.y]


func resolve(id: String) -> Dictionary:
	if id.length() > 20: return {}
	var parts := id.split("_")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int(): return {}
	var cell := Vector2i(int(parts[0]), int(parts[1]))
	if site_id(cell) != id: return {}
	return in_cell(cell)


func in_cell(cell: Vector2i) -> Dictionary:
	if absi(cell.x) > ceili(SurfaceMap.HALF / float(CELL)) or absi(cell.y) > ceili(SurfaceMap.HALF / float(CELL)): return {}
	if _cache.has(cell): return _cache[cell]
	var rng := RandomNumberGenerator.new()
	rng.seed = ("gather_v1:%d:%d:%d" % [generator.realm_seed, cell.x, cell.y]).hash()
	var result := {}
	for attempt in 6:
		var at := Vector2(cell * CELL) + Vector2(rng.randf_range(14.0, CELL - 14.0), rng.randf_range(14.0, CELL - 14.0))
		var y := _ground(at)
		if not is_finite(y): continue
		var biome := generator.map.cell_biome(floori(at.x), floori(at.y))
		var tier := tier_at(biome, at.length())
		var beast := _near_beast(at)
		var kind := _kind(biome, tier, beast, rng)
		result = {id = site_id(cell), cell = cell, kind = kind, biome = biome, tier = tier,
			pos = Vector3(at.x, y - 0.06, at.y), yaw = rng.randf() * TAU, beast = beast}
		break
	# Bound caches even on long-running servers. Eviction cannot change a site.
	if _cache.size() >= 256: _cache.clear()
	_cache[cell] = result
	return result


## The pack planner's town/beacon/mountain exclusion also protects the Rootwell.
## Sample the footprint and a 4 m approach, rejecting water, cliffs and roads.
func _ground(at: Vector2) -> float:
	if not generator.enemies_allowed(at): return INF
	for p in _keep_clear:
		if at.distance_to(Vector2(p.x, p.z)) < IslandWorld.KEEP_CLEAR_RADIUS + 3.0: return INF
	var map := generator.map
	var low := INF
	var high := -INF
	var foot_low := INF
	var foot_high := -INF
	for offset: Vector2 in [Vector2.ZERO, Vector2(-4, 0), Vector2(4, 0), Vector2(0, -4), Vector2(0, 4),
			Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var p := at + offset
		var x := floori(p.x)
		var z := floori(p.y)
		if not map.inside(x, z) or map.cell_biome(x, z) < Biomes.BEACH: return INF
		if map.cell_flags(x, z) & (IslandGenerator.BUSY | SurfaceMap.CLEAR | SurfaceMap.BRIDGE): return INF
		if map.cell_water(x, z) > 0 or map.cell_shape(x, z) & (SurfaceMap.CLIFF | SurfaceMap.CLIFF_BASE): return INF
		if map.cell_ground(x, z) in [SurfaceMap.Mat.LAVA, SurfaceMap.Mat.SIDEWALK, SurfaceMap.Mat.STONE_TILES]: return INF
		if generator.feature_at(x, z) != null: return INF
		var y := generator.ground_y(p.x, p.y)
		if y <= IslandGenerator.SEA_LEVEL + 0.8: return INF
		low = minf(low, y)
		high = maxf(high, y)
		if offset.length_squared() <= 2.0:
			foot_low = minf(foot_low, y)
			foot_high = maxf(foot_high, y)
	if high - low > 1.0: return INF
	if foot_high - foot_low > 0.3: return INF
	# Reuse deterministic tree/rock sites, including their footprint metadata,
	# so a target cannot be hidden inside a trunk or an unbroken boulder.
	var area := Rect2i(Vector2i(at.floor()) - Vector2i(12, 12), Vector2i(24, 24))
	for tree in generator.tree_sites(area, _keep_clear, IslandWorld.KEEP_CLEAR_RADIUS):
		if at.distance_to(Vector2(tree.pos.x, tree.pos.z)) < 2.2 * float(tree.scale): return INF
	for rock in generator.obstacle_sites(area, _keep_clear, IslandWorld.KEEP_CLEAR_RADIUS):
		var prefab := ObstacleLibrary.get_prefab(str(rock.prefab))
		if at.distance_to(Vector2(rock.pos.x, rock.pos.z)) < prefab.footprint.length() * 0.5 + 1.8: return INF
	return foot_low


static func tier_at(biome: int, distance: float) -> int:
	if biome >= Biomes.MOONMOOR: return 3
	if biome in [Biomes.DOOM, Biomes.FOSEN, Biomes.BLUELAY, Biomes.DEEP_DARK, Biomes.DEEP_DESERT] or distance > 1000.0: return 2
	return 1


func _near_beast(at: Vector2) -> bool:
	var key := Vector2i(floori(at.x / IslandGenerator.WILD_CELL), floori(at.y / IslandGenerator.WILD_CELL))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			for index: int in generator._wild_by_cell.get(key + Vector2i(dx, dz), []):
				var pack: Dictionary = generator._wild[index]
				if at.distance_to(Vector2(pack.pos.x, pack.pos.z)) < 65.0 and Essences.is_beast(str(pack.pack)): return true
	return false


static func _kind(biome: int, tier: int, beast: bool, rng: RandomNumberGenerator) -> String:
	var green := biome in [Biomes.WOODS, Biomes.JUNGLE, Biomes.EMBERLEAF, Biomes.GOLDSTEPPE]
	var damp := biome in [Biomes.BLUELAY, Biomes.DEEP_DARK, Biomes.MOONMOOR, Biomes.JUNGLE]
	var rocky := biome in [Biomes.FOSEN, Biomes.DOOM, Biomes.SHATTERPEAKS, Biomes.DEEP_DESERT]
	# Common ingredients retain substantial weight in every biome.
	var weights := [22.0, 18.0 if damp else 7.0, 24.0 if green else 12.0,
		22.0 if rocky else 12.0, (12.0 if rocky or damp else 4.0) * tier,
		24.0 if beast else 8.0, 3.0 * tier * tier]
	var total := 0.0
	for weight: float in weights: total += weight
	var pick := rng.randf() * total
	for i in KINDS.size():
		pick -= float(weights[i])
		if pick <= 0.0: return KINDS[i]
	return KINDS[0]


## The server owns the reward RNG. Bonus ingredients replace one unit so the
## whole gather is always 1-3 items, with richer sites tending toward three.
static func rewards(site: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var tier := int(site.tier)
	var count := rng.randi_range(1, 3)
	if tier > 1 and count < 3 and rng.randf() < 0.2 * (tier - 1): count += 1
	var result := {str(DEFS[site.kind].item): count}
	var bonus := ""
	var chance := 0.0
	match str(site.kind):
		"herb": bonus = "M_seed"; chance = 0.10
		"ore", "crystal": bonus = "M_gem"; chance = 0.025 * tier
		"bone": bonus = "M_hide"; chance = 0.55 if site.beast else 0.0
		"glimmer": bonus = "M_fragment"; chance = 0.04 * (tier - 1)
	if count > 1 and bonus != "" and rng.randf() < chance:
		result[str(DEFS[site.kind].item)] = count - 1
		result[bonus] = 1
	return result
