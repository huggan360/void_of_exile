class_name FerrymanSite
extends RefCounted
## Where the Ferryman wanders in a Surface realm (docs/dungeons/THE_FORGOTTEN.md): one spot
## per realm, rolled from its spawn seed, in the Woods, well away from every town and off
## the Mother Mount. Killed, he opens The Forgotten and does not come back to that realm.
const MIN_TOWN := 320.0
const PACK := "ferryman_pack"


static func spot(generator: IslandGenerator, spawn_seed: int) -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = spawn_seed * 7919 + 31
	var towns: Array[Vector2] = []
	for s: Dictionary in generator.map.data.get("settlements", []): towns.append(Vector2(s.center[0], s.center[1]))
	for attempt in 600:
		var at := Vector2(rng.randf_range(-1700, 1700), rng.randf_range(-1700, 1700))
		if generator.map.cell_biome(floori(at.x), floori(at.y)) != Biomes.WOODS: continue
		if not generator.enemies_allowed(at): continue
		if generator.map.cell_water(floori(at.x), floori(at.y)) > 0: continue
		var far := true
		for t in towns:
			if t.distance_to(at) < MIN_TOWN: far = false
		if not far: continue
		return Vector3(at.x, generator.ground_y(at.x, at.y), at.y)
	return Vector3.INF


## Registers his pack with the realm's enemies (server and offline).
static func register(world: IslandWorld, spawn_seed: int) -> void:
	var at := spot(world.generator, spawn_seed)
	if not at.is_finite(): return
	Enemies.pack_overrides[PACK] = {members = [{enemy = "ferryman", min = 1, max = 1}], respawn_time = -1.0, activate_radius = 80.0}
	world.enemy_director.add_quest_site({id = "ferryman_%s" % world.realm_id, pack = PACK, pos = at, seed = spawn_seed})
