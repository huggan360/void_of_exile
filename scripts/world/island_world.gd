class_name IslandWorld
extends GameWorld
## A realm: a seeded island whose record (seed + destroyed obstacles) comes
## from the WorldServer. Players arrive in the central village next to a portal home.
##
## The Surface is big, so trees, obstacles, lampposts, water and ground cover
## are streamed: built in 32 x 32 m chunks around the player and freed again
## when the player moves away. Terrain streams on its own (VoxelTerrain, in
## 0.25 m voxels: the node is scaled by 1 / IslandGenerator.FINE).
##
## On the dedicated server (`server_build`) only what enemies collide with is
## built (terrain, obstacles, houses), around every player in the realm
## (update_streaming_multi); no decor, lights, signs or townsfolk.

const KEEP_CLEAR_RADIUS := 9.0
## Share of burnt trees that are still burning (Doom vs. elsewhere).
const BURNING_CHANCE_DOOM := 0.55
const BURNING_CHANCE := 0.3
const CHUNK := 32
const LOAD_RADIUS := 4  # chunks around the player that are kept built (~128 m)
const TOWN_PATHS_AHEAD := 320.0  # m: start a town's walking grid this far out
const STREAM_BUDGET_USEC := 1000
const UNLOADS_PER_FRAME := 1
const BUILD_TILE := 4
const FLORA_TILE := 4

var gates := StrongholdGates.new()
var generator: IslandGenerator
var gathering_spots: GatheringSpots
var gathering_view: GatheringView
## The Skyward Launch Pad (clients), if this island has one.
var surface_ships: SurfaceShipWorld
var launchpad: SurfaceLaunchpad
var far_terrain: FarTerrain
var mid_terrain: MidTerrain
var town_dressing: TownDressing
var river_walk: RiverWalk
var cavern_hub: CavernHub
var _record: Dictionary
var _destroyed := {}  # obstacle id -> true
var _portal_pos := Vector3.ZERO
var _keep_clear: Array[Vector3] = []
var _buildings_by_chunk := {}
var _town_navigation := {}
## Town walking grids being built on worker threads: village -> {task, holder}.
var _town_jobs := {}
var _village_plans := {}
var _services_by_chunk := {}
var _town_magic_by_chunk := {}  # chunk of a town's centre -> [VillageFeature] (TownMagic)
var _npcs_by_chunk := {}
var service_sites: Array[Dictionary] = []
var _lamps_by_chunk := {}  # Vector2i -> Array[Dictionary]
var _town_trees_by_chunk := {}  # Vector2i -> Array[Dictionary] (with the town's biome)
var _camps_by_chunk := {}  # Vector2i -> Array[Dictionary] (baked camps)
var _falls_by_chunk := {}  # Vector2i -> Array[Dictionary] (baked waterfalls)
var _pushers := PackedVector4Array()
var _retired: Array[Node3D] = []
var _chunks := {}  # Vector2i -> Node3D holding that chunk's content
var _queue: Array[Vector2i] = []
var _build_steps: Array[Callable] = []
## Residents whose town's walking grid is still building on a worker: [root, resident].
## They join the build steps once it is done, instead of stalling a frame on it.
var _residents_waiting: Array = []
var _building_root: Node3D
## Grass and flowers are gathered on worker threads, one task per chunk:
## {c, root, groups, task}. Their meshes are built on the main thread after.
var _decor_jobs: Array[Dictionary] = []
var _server_centers: Array[Vector2i] = []
var _server_want := {}
var _center_chunk := Vector2i(1 << 30, 0)
## Wakes enemy packs as the player comes near.
var enemy_director := EnemyDirector.new()
## Dedicated server: build only what matters for the simulation.
var server_build := false
var astral_site := Vector3.INF
var astral_station: AstralStation
var _obstacles := {}  # obstacle id -> Obstacle (built ones)
var deep_dark_glow: DeepDarkGlow


func _init(record: Dictionary, prepared_layout := {}) -> void:
	_record = record
	realm_id = record.id
	var number := str(record.id).trim_prefix("realm_")
	display_name = record.get("name", "The Surface" if number == "1" or not number.is_valid_int() else "The Surface %s" % number)
	for id in record.destroyed:
		_destroyed[id] = true
	# Every realm is the baked Surface (res://realm/surface/, see SurfaceMap).
	generator = IslandGenerator.new(record.seed, prepared_layout)
	generator.plan_wild_packs(int(record.get("spawn_seed", record.seed)))
	if record.get("astral_station",false): astral_site = AstralStation.plan(generator)
	half_extent = SurfaceMap.HALF
	var spawn := generator.find_spawn()
	spawn_point = spawn[0]
	var inland: Vector2 = spawn[1]
	_portal_pos = generator.surface(Vector2(spawn_point.x, spawn_point.z) + inland * 7.0)
	_keep_clear = [spawn_point, _portal_pos]
	_keep_clear.append_array(RaidSites.keep_clear())
	if astral_site.is_finite():
		for key in ["mechanic", "parts", "boarding", "rocket"]:
			_keep_clear.append(astral_anchor(key))
	for village in generator.villages:
		_village_plans[village.display_name] = village
		var centre_chunk := _chunk_of(Vector3(village.center.x, 0, village.center.y))
		if not _town_magic_by_chunk.has(centre_chunk): _town_magic_by_chunk[centre_chunk] = []
		_town_magic_by_chunk[centre_chunk].append(village)
		for building: Dictionary in village.houses + village.props:
			var chunk := _chunk_of(building.pos)
			if not _buildings_by_chunk.has(chunk):
				_buildings_by_chunk[chunk] = []
			_buildings_by_chunk[chunk].append(building)
		for tree: Dictionary in village.trees:
			var tree_chunk := _chunk_of(tree.pos)
			if not _town_trees_by_chunk.has(tree_chunk):
				_town_trees_by_chunk[tree_chunk] = []
			_town_trees_by_chunk[tree_chunk].append(tree.merged({biome = village.biome_id}))
		_place_townsfolk(village)
		service_sites.append_array(village.service_sites)
		for service in village.service_sites:
			var chunk := _chunk_of(service.door)
			if not _services_by_chunk.has(chunk):
				_services_by_chunk[chunk] = []
			_services_by_chunk[chunk].append(service)
		for resident in village.residents:
			var chunk := _chunk_of(resident.pos)
			if not _npcs_by_chunk.has(chunk):
				_npcs_by_chunk[chunk] = []
			_npcs_by_chunk[chunk].append(resident)
	for site in generator.lamp_sites():
		if site.pos.distance_to(spawn_point) < KEEP_CLEAR_RADIUS or site.pos.distance_to(_portal_pos) < KEEP_CLEAR_RADIUS:
			continue
		var c := _chunk_of(site.pos)
		if not _lamps_by_chunk.has(c):
			_lamps_by_chunk[c] = []
		_lamps_by_chunk[c].append(site)
	for camp: Dictionary in generator.map.data.get("camps", []):
		var c := _chunk_of(Vector3(camp.center[0], 0, camp.center[1]))
		if not _camps_by_chunk.has(c): _camps_by_chunk[c] = []
		_camps_by_chunk[c].append(camp)
	for fall: Dictionary in generator.map.data.get("waterfalls", []):
		var c := _chunk_of(Vector3(fall.x, 0, fall.z))
		if not _falls_by_chunk.has(c): _falls_by_chunk[c] = []
		_falls_by_chunk[c].append(fall)
	_pushers.resize(24)
	gathering_spots = GatheringSpots.new(generator, _keep_clear)


## Clients and the server resolve identical stations before chunk indexing.
func _place_townsfolk(village: VillageFeature) -> void:
	# Baked towns already stand their people on street spots (VillageFeature.
	# from_baked); their walking grid is only built once someone spawns there
	# (_build_resident), so opening a Surface stays quick for the server.
	if village.kind != "":
		return
	var navigation := TownNavigation.new(village, self)
	_town_navigation[village.display_name] = navigation
	var plaza := navigation._node(Vector3(village.center.x + 0.5, 0, village.center.y + 0.5))
	var taken: Array[Vector3] = []
	for resident in village.residents:
		var desired: Vector3 = resident.pos
		var best := Vector3.INF
		var score := INF
		for z in navigation.side:
			for x in navigation.side:
				var cell := Vector2i(x, z)
				if navigation.grid.is_point_solid(cell):
					continue
				var point := navigation.grid.get_point_position(cell)
				if not village.is_street(floori(point.x), floori(point.y)):
					continue
				var at := Vector3(point.x, ground_height(point.x, point.y), point.y)
				var distance := at.distance_squared_to(desired)
				if distance >= score or taken.any(func(other: Vector3) -> bool: return at.distance_squared_to(other) < 2.25):
					continue
				if navigation.grid.get_id_path(plaza, cell).is_empty():
					continue
				best = at
				score = distance
		if best == Vector3.INF:
			best = Vector3(desired.x, ground_height(desired.x, desired.z), desired.z)
		resident.pos = best
		if resident.role == "steward" or not resident.stationary:
			var toward := Vector3(village.center.x + 0.5, best.y, village.center.y + 0.5) - best
			resident.yaw = atan2(-toward.x, -toward.z)
		taken.append(best)
	for service in village.service_sites:
		service.door = service.npc.pos


func _warm_stream_assets() -> void:
	# The C++ terrain generator's tables (shared, built once) while loading.
	generator.terrain_generator()
	# VOX parsing and meshing belong to world loading, not a walk into town.
	for buildings in _buildings_by_chunk.values():
		for building in buildings: VillageHouse.warm_asset(str(building.asset))
	for id in range(2,Biomes.COUNT):
		var biome := Biomes.get_biome(id)
		if server_build or Net.is_server(): continue  # nothing is drawn there: no meshes to warm
		for prefab in biome.obstacles: ObstacleLibrary.get_prefab(str(prefab)).meshes_for(biome)
		for group: Dictionary in IslandGenerator.TREES.get(id, []):
			for prefab: String in group:
				ObstacleLibrary.get_prefab(prefab).meshes_for(biome)
				ObstacleLibrary.get_prefab(prefab).lod_mesh_for(biome)
	if not server_build:
		VoxelFire.warm(1.0)
		VoxelFire.warm(1.4)
	# The arrival town's walking grid, while loading (the rest build on workers).
	if not server_build and not Net.is_server() and not _village_plans.is_empty():
		var first: String = _towns_by_distance(spawn_point)[0]
		_town_navigation[first] = TownNavigation.new(_village_plans[first], self)

func _ready() -> void:
	if not get_meta("assets_prepared",false): _warm_stream_assets()
	if not server_build and not Net.is_server():
		gathering_view = GatheringView.new()
		gathering_view.world = self
		add_child(gathering_view)
		deep_dark_glow = DeepDarkGlow.new()
		deep_dark_glow.world = self
		add_child(deep_dark_glow)
		var raids := RaidEntrances.new()
		raids.world = self
		add_child(raids)
		var folk := NpcPlaces.Builder.new()
		folk.world = self
		add_child(folk)
	var r := half_extent * IslandGenerator.FINE
	var sources: Array = generator.map.sources + ["res://scripts/world/realm_feature.gd", "res://scripts/world/surface/surface_map.gd",
		"res://scripts/world/surface/surface_blocks.gd", "res://scripts/world/stronghold_feature.gd",
		"res://scripts/world/island_generator.gd", "res://scripts/world/surface/mountain_cavern.gd"]
	# The C++ generator makes terrain as fast as the disk cache gives it back,
	# so it needs none (and the GDScript one's old cache files go).
	var voxels := generator.terrain_generator()
	var cache := "surface_fine_%d" % generator.realm_seed
	if voxels != generator:
		TerrainCache.drop(cache)
		cache = ""
	_add_terrain(voxels, AABB(Vector3(-r, -32, -r), Vector3(r * 2, (IslandGenerator.MAX_HEIGHT + 8) * IslandGenerator.FINE, r * 2)),
		cache, sources, SurfaceBlocks.mesher())
	terrain.scale = Vector3.ONE / IslandGenerator.FINE
	terrain.mesh_block_size = 32
	terrain.max_view_distance = 640
	terrain.material_override = SurfaceBlocks.material()
	var format := VoxelFormat.new()
	format.set_channel_depth(VoxelBuffer.CHANNEL_TYPE, VoxelBuffer.DEPTH_8_BIT)
	terrain.format = format
	if not server_build:
		# One sea plane out to the horizon (SurfaceHorizon.OCEAN_REACH): a second far
		# ring shaded a little differently and showed a seam from the shore.
		var sea := _add_water(IslandGenerator.SEA_LEVEL + 0.6, SurfaceHorizon.OCEAN_REACH)
		var plane := sea.mesh as PlaneMesh
		plane.subdivide_width = 96  # room for the swell
		plane.subdivide_depth = 96
		sea.material_override = SurfaceWater.sea_material()
		# Past the map: the sea runs on to the horizon, with far mountain ranges.
		add_child(SurfaceHorizon.build(sea.position.y))
		# The far view: the whole world as one coarse mesh beyond the loaded voxels.
		far_terrain = FarTerrain.build(self)
		add_child(far_terrain)
		# Between the real voxels and the far view: coarser voxel columns (MidTerrain).
		mid_terrain = MidTerrain.create(self)
		add_child(mid_terrain)
		mid_terrain.set_near_radius(128.0 * GraphicsSettings.view_scale())
		far_terrain.set_near_radius(128.0 * GraphicsSettings.view_scale())
		for light: Dictionary in generator.map.data.get("lights", []):
			var lamp := _add_light(Vector3(light.x, light.y, light.z), Color(light.color[0], light.color[1], light.color[2]),
				float(light.energy), float(light.range))
			lamp.distance_fade_begin = 70.0
			lamp.distance_fade_length = 25.0
	_add_portal(_portal_pos, spawn_point - _portal_pos, "hall",
			Color(1.0, 0.6, 0.2), Color(1.0, 0.9, 0.5))
	if astral_site.is_finite():
		astral_station = AstralStation.new()
		astral_station.world = self
		add_child(astral_station)
	add_child(gates)
	var opened: Array = _record.get("opened_gates",[]).map(func(c: Array) -> Vector2i: return Vector2i(int(c[0]),int(c[1])))
	# Fortresses a campaign opened for good stay open.
	var forced: Array = _record.get("forced_open",[]).map(func(c: Array) -> Vector2i: return Vector2i(int(c[0]),int(c[1])))
	gates.build(generator.strongholds,server_build,opened+forced)
	gates.forced_open = forced
	gates.changed.connect(func(center: Vector2i, locked: bool, sealed: bool) -> void:
		if Net.is_server(): Net.server.fortress_gate(self,center,locked,sealed)
		if not Net.is_client(): WorldServer.report_gates(realm_id,gates.opened()))
	for state: Array in _record.get("stronghold_gates",[]):
		gates.apply_state(state[0],bool(state[1]),bool(state[2]) if state.size()>2 else bool(state[1]))
	enemy_director.world = self
	enemy_director.realm_id = realm_id
	add_child(enemy_director)
	if not Net.is_client(): FerrymanSite.register(self, int(_record.get("spawn_seed", _record.get("seed", 0))))
	_build_beacons()
	for f in (generator.features if not server_build else []):
		for spot in f.light_spots:
			var ground := ground_height(spot.x, spot.z)
			_add_light(Vector3(spot.x, ground + spot.y, spot.z), f.light_color, 2.0, 8.0)
	var pad := launchpad_center()
	if pad.is_finite():
		surface_ships = SurfaceShipWorld.new(self)
		add_child(surface_ships)
		if _record.has("surface_ship_state"): surface_ships.apply_state(_record.surface_ship_state)
	if pad.is_finite() and not server_build:
		launchpad = SurfaceLaunchpad.new()
		launchpad.name = "SkywardLaunchPad"
		launchpad.position = pad
		add_child(launchpad)
		launchpad.build(self)
	# The Mother Tree, its temple and the root arches over its road (clients only).
	var mother := WorldPlan.mother_tree(generator.map.data)
	if not mother.is_empty() and not server_build:
		add_child(MotherTree.build_from(self, mother))
		add_child(MountRoad.build(self))
	CrystalShrine.build_surface(self)
	# What was placed by hand (realm/surface/plan.json, the world editor).
	if not server_build:
		add_child(WorldPlan.build(self))
		town_dressing = TownDressing.create(self)
		add_child(town_dressing)
		add_child(TownDressing.road_signs(self))
		river_walk = RiverWalk.create(self)
		add_child(river_walk)
		if generator.mountain_cavern != null:
			cavern_hub = CavernHub.create(self, generator.mountain_cavern)
			add_child(cavern_hub)


## The Skyward Launch Pad's centre on its paving (the "launchpad" landmark),
## or INF when this island has none.
## The travel beacons (one per biome, baked; docs/ENDGAME.md section 5):
## [{name, biome, pos (its foot), arrive (where travellers land), color}].
func beacon_spots() -> Array:
	if _beacons.is_empty() and generator and generator.map:
		for b: Dictionary in generator.map.data.get("beacons", []):
			var x := float(b.at[0]) + 0.5
			var z := float(b.at[1]) + 0.5
			var pos := Vector3(x, ground_height(x, z), z)
			var arrive := Vector3(x, 0, z + 2.6)
			arrive.y = ground_height(arrive.x, arrive.z)
			_beacons.append({name = str(b.name), biome = int(b.biome), pos = pos, arrive = arrive,
				color = BEACON_COLORS.get(int(b.biome), Color("c8f0ff"))})
		# The Mother Tree's own, on its summit by the stalls (docs/NPCS.md).
		_beacons.append(NpcPlaces.beacon())
	return _beacons

var _beacons: Array = []
const BEACON_COLORS := {Biomes.WOODS: Color("7af06a"), Biomes.FOSEN: Color("9ad8ff"), Biomes.DOOM: Color("ff7a2a"),
	Biomes.DESERT: Color("ffd060"), Biomes.DEEP_DESERT: Color("ffa040"), Biomes.BLUELAY: Color("5a8aff"),
	Biomes.JUNGLE: Color("c8ff5a"), Biomes.DEEP_DARK: Color("ff6ad8"), Biomes.MOONMOOR: Color("a8c8ff"),
	Biomes.EMBERLEAF: Color("ff8a2a"), Biomes.SHATTERPEAKS: Color("b07aff"), Biomes.GOLDSTEPPE: Color("ffd060"),
	Biomes.PALE_RUINS: Color("e8e0ff")}


## A beacon: a dark stone obelisk (solid) with a crystal in its biome's colour
## and a pillar of light that shows from far off.
func _build_beacons() -> void:
	for b: Dictionary in beacon_spots():
		var body := StaticBody3D.new()
		body.collision_layer = Player.TERRAIN_LAYER
		body.collision_mask = 0
		body.position = b.pos
		add_child(body)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.4, 3.2, 1.4)
		shape.shape = box
		shape.position.y = 1.6
		body.add_child(shape)
		if server_build or Net.is_server(): continue
		var stone := StandardMaterial3D.new()
		stone.albedo_color = Color("2a2c36")
		stone.roughness = 0.85
		var trim := StandardMaterial3D.new()
		trim.albedo_color = Color("c8a24a")
		trim.metallic = 0.6
		trim.roughness = 0.4
		var glow := StandardMaterial3D.new()
		glow.albedo_color = b.color
		glow.emission_enabled = true
		glow.emission = b.color
		glow.emission_energy_multiplier = 3.0
		var beam := StandardMaterial3D.new()
		beam.albedo_color = Color(b.color, 0.18)
		beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		beam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beam.emission_enabled = true
		beam.emission = b.color
		beam.cull_mode = BaseMaterial3D.CULL_DISABLED
		for part: Array in [[Vector3(0, 0.2, 0), Vector3(2.2, 0.4, 2.2), stone], [Vector3(0, 0.5, 0), Vector3(1.8, 0.2, 1.8), trim],
				[Vector3(0, 1.5, 0), Vector3(1.1, 2.0, 1.1), stone], [Vector3(0, 2.55, 0), Vector3(1.3, 0.12, 1.3), trim],
				[Vector3(0, 3.1, 0), Vector3(0.6, 0.9, 0.6), glow], [Vector3(0, 9.0, 0), Vector3(0.35, 11.0, 0.35), beam]]:
			var mesh := MeshInstance3D.new()
			var cube := BoxMesh.new()
			cube.size = part[1]
			mesh.mesh = cube
			mesh.material_override = part[2]
			mesh.position = part[0]
			if part[2] == beam: mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.add_child(mesh)
		var crystal: MeshInstance3D = body.get_child(body.get_child_count() - 2)
		var spin := create_tween().set_loops()
		spin.tween_property(crystal, "rotation:y", TAU, 6.0).from(0.0)
		var light := OmniLight3D.new()
		light.light_color = b.color
		light.light_energy = 1.6
		light.omni_range = 9.0
		light.position = Vector3(0, 3.2, 0)
		light.distance_fade_enabled = true
		light.distance_fade_begin = 60.0
		light.distance_fade_length = 20.0
		body.add_child(light)


func launchpad_center() -> Vector3:
	for f in generator.features:
		if f.type == "launchpad":
			var x := f.center.x + 0.5
			var z := f.center.y + 0.5
			return Vector3(x, ground_height(x, z), z)
	return Vector3.INF

## Where someone coming down from Space stands on the pad.
func launchpad_arrival() -> Vector3:
	var pad := launchpad_center()
	return pad + SurfaceLaunchpad.ARRIVAL if pad.is_finite() else Vector3.INF


## Builds chunks near `pos` and frees far ones. Call every frame.
func update_streaming(pos: Vector3, build_all_now := false) -> void:
	if gathering_view != null: gathering_view.update(pos)
	if SpaceLayout.pocket_at(pos)>=0: pos = launchpad_center()
	var cave := generator.mountain_cavern
	var inside_cave := cave != null and cave.contains_actor(pos)
	var deep_cave := inside_cave and cave.deep_inside(pos)
	if cavern_hub != null: cavern_hub.visible = inside_cave or Vector2(pos.x, pos.z).length() < 470.0
	if far_terrain != null: far_terrain.visible = not deep_cave
	if mid_terrain != null: mid_terrain.visible = not deep_cave
	var mother := get_node_or_null("MotherTree") as Node3D
	if mother != null: mother.visible = not deep_cave
	var mount := get_node_or_null("MountRoad") as Node3D
	if mount != null: mount.visible = not deep_cave
	var center := _chunk_of(pos)
	# The View distance setting trims the client's ring (the server keeps LOAD_RADIUS).
	var radius := mini(LOAD_RADIUS, ceili(LOAD_RADIUS * GraphicsSettings.view_scale()))
	var t0 := Time.get_ticks_usec() if FrameTrace.enabled else 0
	if town_dressing != null: town_dressing.update(pos, get_process_delta_time())
	if FrameTrace.enabled: FrameTrace.record("stream/town_dressing", t0)
	if not server_build: RenderingServer.global_shader_parameter_set(&"flora_eye", pos)
	_flora_timer -= get_process_delta_time()
	if _flora_timer <= 0.0:
		_flora_timer = 0.2
		t0 = Time.get_ticks_usec() if FrameTrace.enabled else 0
		_update_flora_reach(pos)
		if FrameTrace.enabled: FrameTrace.record("stream/flora_reach", t0)
	t0 = Time.get_ticks_usec() if FrameTrace.enabled else 0
	if river_walk != null: river_walk.update(pos, get_process_delta_time())
	if FrameTrace.enabled: FrameTrace.record("stream/river_walk", t0)
	if mid_terrain != null:
		far_terrain.set_view_origin(pos)
		if not is_equal_approx(mid_terrain.near_radius, 128.0 * GraphicsSettings.view_scale()):
			mid_terrain.set_near_radius(128.0 * GraphicsSettings.view_scale())
			far_terrain.set_near_radius(mid_terrain.near_radius)
		t0 = Time.get_ticks_usec() if FrameTrace.enabled else 0
		if not deep_cave: mid_terrain.update(pos, get_process_delta_time())
		if FrameTrace.enabled: FrameTrace.record("stream/mid_terrain", t0)
	if center != _center_chunk:
		_center_chunk = center
		if not server_build and not Net.is_server(): _start_town_navigation(pos)
		_queue.clear()
		for dz in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				var c := center + Vector2i(dx, dz)
				if not _chunks.has(c):
					_queue.append(c)
		# Nearest chunks first.
		_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return (a - center).length_squared() < (b - center).length_squared())
	var keep := {}
	for c: Vector2i in _chunks:
		if maxi(absi(c.x - center.x), absi(c.y - center.y)) <= radius + 1:
			keep[c] = true
	t0 = Time.get_ticks_usec() if FrameTrace.enabled else 0
	if debug_pause_chunks: return
	_prune_chunks(keep, build_all_now)
	_build_queued(build_all_now)
	if FrameTrace.enabled: FrameTrace.record("stream/prune_build", t0)


## Server: keeps chunks built around every player (and frees the rest).
func update_streaming_multi(positions: Array, build_all_now := false) -> void:
	var centers: Array[Vector2i] = []
	for pos: Vector3 in positions:
		if SpaceLayout.pocket_at(pos)>=0: pos = launchpad_center()
		var center := _chunk_of(pos)
		if not centers.has(center): centers.append(center)
	centers.sort()
	if centers == _server_centers:
		_prune_chunks(_server_want, build_all_now)
		_build_queued(build_all_now)
		return
	_server_centers = centers
	var want := {}
	var priority := {}
	for center: Vector2i in centers:
		for dz in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
			for dx in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
				var c := center + Vector2i(dx, dz)
				want[c] = true
				priority[c] = mini(int(priority.get(c, 1 << 30)), dx * dx + dz * dz)
	_server_want = want
	_prune_chunks(want, build_all_now)
	_queue.clear()
	for c: Vector2i in want:
		if not _chunks.has(c):
			_queue.append(c)
	_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return priority[a] < priority[b])
	_build_queued(build_all_now)


func _retire_step() -> void:
	var started := Time.get_ticks_usec() if FrameTrace.enabled else 0
	var deadline := Time.get_ticks_usec()+600
	var count := 0
	while not _retired.is_empty() and count<8:
		var root := _retired[0]
		if root.get_child_count()==0:
			root.queue_free()
			_retired.pop_front()
		else:
			var child := root.get_child(root.get_child_count()-1)
			root.remove_child(child)
			child.queue_free()
		count += 1
		if Time.get_ticks_usec()>=deadline: break
	if FrameTrace.enabled: FrameTrace.record("stream/retire",started)

func _prune_chunks(keep: Dictionary, all_now: bool) -> void:
	_retire_step()
	var removed := 0
	for c: Vector2i in _chunks.keys():
		if keep.has(c): continue
		var root: Node3D = _chunks[c]
		if root == _building_root:
			_build_steps.clear()
			_building_root = null
		# Remove collision and processing immediately; destruction is deferred.
		var unload_started := Time.get_ticks_usec() if FrameTrace.enabled else 0
		if all_now or server_build:
			remove_child(root)
			root.queue_free()
		else:
			# Disable the subtree (including collision), then release small
			# batches instead of freeing hundreds of render/physics RIDs at once.
			root.hide()
			root.process_mode = Node.PROCESS_MODE_DISABLED
			_retired.append(root)
		_chunks.erase(c)
		if FrameTrace.enabled: FrameTrace.record("stream/unload",unload_started)
		enemy_director.remove_chunk(c)
		removed += 1
		if not all_now and removed >= UNLOADS_PER_FRAME: break


func _build_queued(build_all_now: bool) -> void:
	var deadline := Time.get_ticks_usec() + (3000 if get_meta("asynchronous_load",false) else FrameBudget.usec(STREAM_BUDGET_USEC))
	_collect_decor()
	_release_residents()
	while not _queue.is_empty() or not _build_steps.is_empty():
		if _build_steps.is_empty():
			_start_chunk(_queue.pop_front())
		if not _build_steps.is_empty():
			var step: Callable = _build_steps.pop_front()
			var started := Time.get_ticks_usec() if FrameTrace.enabled else 0
			step.call()
			if FrameTrace.enabled: FrameTrace.record("stream/"+str(step.get_method()),started)
		if not build_all_now and Time.get_ticks_usec() >= deadline: break
	if build_all_now:
		_collect_decor(true)
		while not _build_steps.is_empty(): _build_steps.pop_front().call()
		for w: Array in _residents_waiting:
			if is_instance_valid(w[0]): _build_resident(w[0], w[1], true)
		_residents_waiting.clear()


## Residents whose town grid has finished go back into the build steps (a
## retired chunk's are dropped).
func _release_residents() -> void:
	if _residents_waiting.is_empty(): return
	var still: Array = []
	for w: Array in _residents_waiting:
		var root: Node3D = w[0]
		if not is_instance_valid(root) or root.process_mode == Node.PROCESS_MODE_DISABLED: continue
		if _town_navigation_ready(w[1].village): _build_steps.push_front(_build_resident.bind(root, w[1]))
		else: still.append(w)
	_residents_waiting = still

func is_presentation_ready() -> bool:
	return super.is_presentation_ready() and _queue.is_empty() and _build_steps.is_empty() and _decor_jobs.is_empty()



## A conversation with a townsperson. The steward also offers to make the
## town your home.
## Inside a town's walk-in house or bar: the camera goes first person there.
func first_person_at(position: Vector3) -> bool:
	# Asked many times a tick for the same spot (every GroundView.free_look()):
	# each answer walks every village's houses.
	if position == _indoors_at: return _indoors_was
	_indoors_at = position
	_indoors_was = false
	for v in generator.villages:
		if v.indoors(position):
			_indoors_was = true
			break
	return _indoors_was
var _indoors_at := Vector3.INF
var _indoors_was := false


## Inside the Rootwell the camera goes over the shoulder (the user's choice: not first person there).
func shoulder_view_at(position: Vector3) -> bool:
	return generator.mountain_cavern != null and generator.mountain_cavern.contains_actor(position)


## A town smith close enough to work the forge for you (EconomyServer.dismantle).
func near_smith(position: Vector3) -> bool:
	for service: Dictionary in service_sites:
		if service.role == "smith" and (service.npc.pos as Vector3).distance_to(position) < 6.0: return true
	return false


func _talk_target(resident: Dictionary) -> InteractionTarget:
	var role := str(resident.role)
	var village := str(resident.village)
	var target := InteractionTarget.new()
	target.title = "%s of %s" % [str(resident.get("title", role.capitalize())).split("  ")[0], village]
	var portrait := "res://creatures/%s/portrait.png" % str(resident.get("model", "npc_" + role))
	if ResourceLoader.exists(portrait):
		target.portrait = load(portrait)
	target.position.y = 1.0
	target.reach = 3.0
	var service := str(resident.get("service", ""))
	if service != "":
		target.large = true
		_service_talk(target, service, village)
		return target
	if role == "steward":
		target.description = "The steward keeps the town book of %s." % village
		target.action_text = "Talk"
		target.confirm_text = "Yes"
		target.cancel_text = "No"
		target.activated.connect(func(player: Node3D) -> void:
			var stats := GameServer.character(player.player_id)
			var welcome := "Welcome to %s. I keep this town's book of residents." % village
			if stats and stats.home == village:
				welcome = "Your characters already call %s home. You're always welcome here." % village
			target.response = welcome + "|Would you like to make %s the realm spawn town for all your characters?" % village)
		target.confirmed.connect(func(player: Node3D) -> void:
			GameServer.request_set_home(player.player_id, village))
	else:
		target.description = "Say hello?"
		target.action_text = "Talk"
		target.activated.connect(func(_player: Node3D) -> void: target.response = TownTalk.line(role, village))
	return target


## What a town's trades do: the smith works the forge (gear into Dots) and
## sells weapons, the herbalist sells elixirs, the barkeep pours and chats, and
## the wizard waits for the work he will have for you one day.
func _service_talk(target: InteractionTarget, service: String, village: String) -> void:
	target.action_text = "Talk"
	match service:
		"smith":
			target.description = "Forge and weapons"
			target.confirm_text = "Buy weapons"
			target.cancel_text = "Close"
			target.activated.connect(func(_player: Node3D) -> void:
				target.response = TownTalk.line("smith", village) + "|Lay anything on the anvil and the forge turns it into Dots. Or buy a weapon off my rack."
				get_tree().call_group("forge_panels", "open_for", target, target))
			target.confirmed.connect(func(_player: Node3D) -> void:
				get_tree().call_group("forge_panels", "close")
				get_tree().call_group("shop_panels", "open_for", target, "weaponsmith"))
		"herbalist":
			target.description = "Elixirs and potions"
			target.action_text = "Trade"
			target.activated.connect(func(_player: Node3D) -> void:
				target.response = TownTalk.line("herbalist", village)
				get_tree().call_group("shop_panels", "open_for", target, "alchemist"))
		"inn":
			target.description = "Drinks and rumours"
			target.activated.connect(func(_player: Node3D) -> void: target.response = TownTalk.line("inn", village))
		"magician":
			target.description = "The wizard of %s" % village
			target.activated.connect(func(_player: Node3D) -> void: target.response = TownTalk.line("magician", village))
		_:
			target.description = "Say hello?"
			target.activated.connect(func(_player: Node3D) -> void: target.response = TownTalk.line(service, village))


## Where you arrive when `village` is your home (by its town hall), or INF.
func home_point(village: String) -> Vector3:
	for v in generator.villages:
		if v.display_name != village:
			continue
		for r: Dictionary in v.residents:
			if r.role == "steward":
				var p: Vector3 = r.pos
				var inward := (Vector3(v.center.x, p.y, v.center.y) - p).normalized()
				var at := p + inward * 2.2
				return Vector3(at.x, ground_height(at.x, at.z), at.z)
		return generator.surface(Vector2(v.center) + Vector2(3, 3))
	return Vector3.INF


func is_road(pos: Vector3) -> bool:
	if generator.mountain_cavern != null and generator.mountain_cavern.contains_actor(pos): return true
	return generator.is_road(floori(pos.x), floori(pos.z))


## The same X/Z has an outdoor surface and an underground road. Actors use
## their current height to choose, so fall recovery and aiming stay in the cavern.
func walking_height(pos: Vector3) -> float:
	if generator.mountain_cavern != null and generator.mountain_cavern.contains_actor(pos):
		return generator.mountain_cavern.walking_height(pos)
	return ground_height(pos.x, pos.z)


## The top of a Rootwell walkway under `pos` (NAN off them): the player is held
## on it even before its collision has streamed in.
func cave_deck(pos: Vector3) -> float:
	var cave := generator.mountain_cavern
	if cave == null or not cave.contains_actor(pos): return NAN
	return cave.deck_top(pos)


func biome_at(pos: Vector3) -> BiomeDef:
	if SpaceLayout.pocket_at(pos)>=0 and is_instance_valid(surface_ships): return surface_ships.biome_at(pos)
	if generator.mountain_cavern != null and generator.mountain_cavern.contains_actor(pos): return generator.mountain_cavern.biome()
	return Biomes.get_biome(generator.column(floori(pos.x), floori(pos.z)).y)


func is_walkable(pos: Vector3) -> bool:
	if SpaceLayout.pocket_at(pos)>=0 and is_instance_valid(surface_ships): return surface_ships.ship_in_slot(SpaceLayout.pocket_at(pos))!=null
	# Shallow water is fine; deep rivers, lakes and the sea are not.
	# Lava pits can be walked into, but they burn (see is_hazard).
	return generator.walkable(pos.x, pos.z)


func is_hazard(pos: Vector3) -> bool:
	var x := floori(pos.x)
	var z := floori(pos.z)
	# Most of the land: one lookup (lava is a ground material).
	if not generator._shape_grid.has(Vector2i(x >> IslandGenerator.FEATURE_CELL_SHIFT, z >> IslandGenerator.FEATURE_CELL_SHIFT)):
		return generator.map.cell_ground(x, z) == SurfaceMap.Mat.LAVA
	if SpaceLayout.pocket_at(pos)>=0: return false
	return Blocks.is_hazard(generator.surface_block(x, z))

func is_water(pos: Vector3) -> bool:
	if SpaceLayout.pocket_at(pos)>=0: return false
	# Also available on the headless server, where the water mesh is omitted.
	return pos.y<=generator.water_y(pos.x, pos.z)+0.1 and not is_hazard(pos)


func astral_anchor(key: String) -> Vector3:
	if not astral_site.is_finite(): return Vector3.INF
	var at: Vector3 = astral_site+(AstralStation.ROCKET_OFFSET if key=="rocket" else AstralStation.OFFSETS.get(key,Vector3.ZERO))
	at.y = generator.ground_y(at.x, at.z)
	return at


func ground_height(x: float, z: float) -> float:
	return generator.ground_y(x, z)


## The whole Surface as one picture (baked with the map), for the map screen.
func full_map() -> Image:
	var file := FileAccess.open(SurfaceMap.DIR + "map.bin.gz", FileAccess.READ)
	if file == null: return null
	var size := SurfaceMap.N
	var pixels := file.get_buffer(file.get_length()).decompress(size * size * 3, FileAccess.COMPRESSION_GZIP)
	if pixels.size() != size * size * 3: return null
	return Image.create_from_data(size, size, false, Image.FORMAT_RGB8, pixels)


func map_color(x: int, z: int) -> Color:
	var top := generator.top_of(x, z)
	var map := generator.map
	var h := map.cell_height(x, z) / float(IslandGenerator.FINE)
	var west := map.cell_height(x - 1, z) / float(IslandGenerator.FINE)
	var c := SurfaceBlocks.map_color(top.y)
	if top.x + 1 > h + 0.5:
		h = top.x + 1  # a wall or tower
	var shade := 1.0 + clampf((h - west) * 0.12, -0.35, 0.35) + (h - IslandGenerator.SEA_LEVEL) * 0.004
	c = Color(c.r * shade, c.g * shade, c.b * shade)
	var water := map.cell_water(x, z)
	if water > 0:
		c = c.lerp(WATER_COLOR.lightened(0.15), 0.75)
	elif h < IslandGenerator.SEA_LEVEL + 0.6:
		c = c.lerp(WATER_COLOR, clampf(0.6 + (IslandGenerator.SEA_LEVEL - h) * 0.08, 0.0, 0.9))
	# Each town is washed in its own color on the map.
	for v in generator.villages:
		var d := Vector2(x - v.center.x, z - v.center.y).length()
		if d < v.radius:
			return c.lerp(v.map_color, 0.45 if d < v.radius - 2.0 else 0.85)
	if generator.is_road(x, z):
		c = c.lerp(Color(0.92, 0.86, 0.7), 0.35)
	return c


func region_at(pos: Vector3) -> String:
	var f := generator.feature_at(floori(pos.x), floori(pos.z))
	return f.display_name if f else ""


## Packs that were wiped out for good (they never respawn in this realm).
func cleared_packs() -> Array:
	return _record.get("cleared_packs", [])


func pack_survivors() -> Dictionary:
	return _record.get("pack_survivors", {})


## Debug helper: the nearest enemy pack site of a type around `near`.
func find_pack_site(pack_id: String, near: Vector3) -> Dictionary:
	var best := {}
	var c := _chunk_of(near)
	for dz in range(-6, 7):
		for dx in range(-6, 7):
			var area := Rect2i((c + Vector2i(dx, dz)) * CHUNK, Vector2i(CHUNK, CHUNK))
			for site in generator.pack_sites(area, _keep_clear):
				if site.pack == pack_id and (best.is_empty() or site.pos.distance_to(near) < best.pos.distance_to(near)):
					best = site
	return best


## Required features: guaranteed spots for enemies and bosses later.
func required_features() -> Array[RealmFeature]:
	return generator.features.filter(func(f: RealmFeature) -> bool: return f.required)


## Plants show by the player's distance to their chunk (its nearest edge), not
## by the camera's: the camera circles ~37 m off, and Godot's visibility range
## from it switched whole chunks of grass beside the player on and off.
var _flora_timer := 0.0
## Profiling only (tools/probe/gpu_cost_probe.gd): stop building and freeing chunks.
var debug_pause_chunks := false


var _flora_seen := {}  # chunk -> [distance it was last set for, child count]


func _update_flora_reach(pos: Vector3) -> void:
	if server_build: return
	var at := Vector2(pos.x, pos.z)
	for c: Vector2i in _chunks:
		var root := _chunks[c] as Node3D
		if not is_instance_valid(root): continue
		var corner := Vector2(c) * CHUNK
		var d := at.distance_to(at.clamp(corner, corner + Vector2.ONE * CHUNK))
		# Only chunks whose distance or plants changed since last time.
		var count := root.get_child_count()
		var seen: Array = _flora_seen.get(c, [-100.0, -1])
		if absf(d - float(seen[0])) < 0.75 and int(seen[1]) == count: continue
		_flora_seen[c] = [d, count]
		for child in root.get_children():
			if child is MultiMeshInstance3D and child.has_meta("flora_far"):
				var show := d < float(child.get_meta("flora_far"))
				if child.visible != show: child.visible = show


func _chunk_of(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / CHUNK), floori(pos.z / CHUNK))


func _build_chunk(c: Vector2i) -> void:
	while not _build_steps.is_empty(): _build_steps.pop_front().call()
	if _chunks.has(c): return
	_start_chunk(c)
	while not _build_steps.is_empty(): _build_steps.pop_front().call()
	_collect_decor(true)
	while not _build_steps.is_empty(): _build_steps.pop_front().call()


func _start_chunk(c: Vector2i) -> void:
	var root := Node3D.new()
	root.name = "Chunk_%d_%d" % [c.x, c.y]
	add_child(root)
	_chunks[c] = root
	_building_root = root
	var area := Rect2i(c * CHUNK, Vector2i(CHUNK, CHUNK))
	for z in range(0, CHUNK, BUILD_TILE):
		for x in range(0, CHUNK, BUILD_TILE):
			_build_steps.append(_build_obstacles.bind(root, Rect2i(area.position + Vector2i(x, z), Vector2i(BUILD_TILE, BUILD_TILE))))
	var trees := {groups = {}, sites = [], glowing = PackedVector3Array()}
	for z in range(0, CHUNK, BUILD_TILE):
		for x in range(0, CHUNK, BUILD_TILE):
			_build_steps.append(_build_trees.bind(root, Rect2i(area.position + Vector2i(x, z), Vector2i(BUILD_TILE, BUILD_TILE)), trees))
	_build_steps.append(_finish_trees.bind(root, trees))
	_build_steps.append(_build_lamps.bind(root, c))
	for building: Dictionary in _buildings_by_chunk.get(c, []):
		_build_steps.append(_build_house.bind(root, building))
	for camp: Dictionary in _camps_by_chunk.get(c, []):
		_build_steps.append(_build_camp.bind(root, camp))
	if not server_build:
		# Shared lookups and materials exist before any worker reads them.
		SurfaceFlora.prepare(generator.map)
		SurfaceWater.material()
		SurfaceWater.fall_material()
		var groups := {}
		var built := {}
		_decor_jobs.append({c = c, root = root, groups = groups, built = built,
			task = WorkerThreadPool.add_task(_gather_chunk_decor.bind(groups, built, area), false, "surface decor")})
		for tree: Dictionary in _town_trees_by_chunk.get(c, []):
			_build_steps.append(_build_town_tree.bind(root, tree))
		for service: Dictionary in _services_by_chunk.get(c, []):
			_build_steps.append(_build_service.bind(root, service))
		for resident: Dictionary in _npcs_by_chunk.get(c, []):
			_build_steps.append(_build_resident.bind(root, resident))
		for village: VillageFeature in _town_magic_by_chunk.get(c, []):
			_build_steps.append(_build_town_magic.bind(root, village))
	_build_steps.append(_build_pack_sites.bind(c, area))


func _build_house(root: Node3D, building: Dictionary) -> void:
	root.add_child(VillageHouse.new().setup(building))


func _build_pack_sites(c: Vector2i, area: Rect2i) -> void:
	enemy_director.add_sites(c, generator.pack_sites(area, _keep_clear))


func _build_town_tree(root: Node3D, tree: Dictionary) -> void:
	var biome := Biomes.get_biome(tree.biome)
	var planted := Obstacle.new().setup("", ObstacleLibrary.get_prefab(tree.prefab), biome, true)
	planted.position = tree.pos
	planted.rotation.y = tree.yaw
	root.add_child(planted)


func _build_service(root: Node3D, service: Dictionary) -> void:
	# A signpost beside the keeper, square to the house front.
	var words: String = {smith = "Smith", magician = "Wizard", inn = "Bar", herbalist = "Herbalist"}.get(service.role, "Home")
	var icon: String = {smith = "sword", magician = "potion", inn = "beer", herbalist = "heart"}.get(service.role, "")
	var sign := SignBoard.post(words, "plank", icon, 2.0, 0.55)
	var yaw := float(service.npc.get("yaw", 0.0))
	sign.position = service.door+Vector3(cos(yaw), 0, -sin(yaw))*1.6+Vector3.DOWN*1.0
	sign.rotation.y = yaw
	root.add_child(sign)


func _build_town_magic(root: Node3D, village: VillageFeature) -> void:
	var magic := TownMagic.new()
	magic.village = village
	magic.ground = ground_height
	root.add_child(magic)
	# Market stall keepers (VillageFeature.markets): buying needs no server-side keeper.
	for market: Dictionary in village.markets:
		var at: Vector3 = market.pos
		at.y = ground_height(at.x, at.z)
		var keeper := ShopKeeper.place(root, str(market.shop), Transform3D(Basis(Vector3.UP, float(market.yaw)), at))
		keeper.target.reach = 4.5  # over the counter


func _build_resident(root: Node3D, resident: Dictionary, wait := false) -> void:
	if not wait and not _town_navigation_ready(resident.village):
		_residents_waiting.append([root, resident])
		return
	var npc := TownNPC.new().setup(resident, town_navigation(resident.village))
	root.add_child(npc)
	npc.add_child(_talk_target(resident))


func _build_obstacles(root: Node3D, area: Rect2i) -> void:
	for site in generator.obstacle_sites(area, _keep_clear, KEEP_CLEAR_RADIUS):
		if _destroyed.has(site.id):
			continue
		var obstacle := Obstacle.new().setup(site.id, ObstacleLibrary.get_prefab(site.prefab),
				Biomes.get_biome(site.biome))
		obstacle.position = site.pos
		obstacle.rotation.y = site.yaw
		obstacle.destroyed.connect(_on_obstacle_destroyed)
		root.add_child(obstacle)
		if deep_dark_glow and site.biome == Biomes.DEEP_DARK and site.prefab != "surface/rock_dark":
			deep_dark_glow.register_points(obstacle, PackedVector3Array([site.pos + Vector3.UP * obstacle.prefab.height * 0.6]))
		_obstacles[site.id] = obstacle
		obstacle.tree_exiting.connect(func() -> void: _obstacles.erase(site.id))
		if site.prefab == "campfire":
			obstacle.ignite(0.15, 1.0)
		elif site.prefab == "burnt_tree":
			var chance := BURNING_CHANCE_DOOM if site.biome == Biomes.DOOM else BURNING_CHANCE
			if hash(site.id) % 100 < chance * 100.0:
				obstacle.ignite(-1.0, 1.4)


func _build_lamps(root: Node3D, c: Vector2i) -> void:
	if _lamps_by_chunk.get(c, []).is_empty(): return
	var prefab := ObstacleLibrary.get_prefab("lamppost")
	for site in _lamps_by_chunk.get(c, []):
		var biome := biome_at(site.pos)
		if biome.obstacle_colors.is_empty():
			biome = Biomes.get_biome(Biomes.WOODS)
		var lamp := Obstacle.new().setup("", prefab, biome, true)
		lamp.torch_post = true
		lamp.position = site.pos
		lamp.rotation.y = site.yaw
		root.add_child(lamp)


## Grass, flowers, crops, reeds, bushes, small stones (SurfaceFlora): one
## MultiMesh per kind in the chunk. No collision; clients only.
## Leaving (or freed): no worker may still be reading this world.
func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_PREDELETE:
		for job: Dictionary in _decor_jobs: WorkerThreadPool.wait_for_task_completion(job.task)
		_decor_jobs.clear()
		for village: String in _town_jobs.keys(): town_navigation(village)


## A town's walking grid (some 15 000 ground samples) is built on a worker
## thread once you come within TOWN_PATHS_AHEAD of it, so walking into a town
## never stalls (a teleport straight into one still waits for it).
func _start_town_navigation(near: Vector3) -> void:
	for village: String in _village_plans:
		if _town_navigation.has(village) or _town_jobs.has(village): continue
		var plan: VillageFeature = _village_plans[village]
		if Vector2(plan.center).distance_to(Vector2(near.x, near.z)) > TOWN_PATHS_AHEAD: continue
		_start_town_job(village)


func _start_town_job(village: String) -> void:
	var plan: VillageFeature = _village_plans[village]
	var holder := {}
	_town_jobs[village] = {holder = holder, task = WorkerThreadPool.add_task(func() -> void:
		holder.navigation = TownNavigation.new(plan, self), false, "town paths")}


## True when town_navigation(village) won't stall: the grid is made (or the
## town has none). Otherwise its worker is started if it wasn't yet.
func _town_navigation_ready(village: String) -> bool:
	if _town_navigation.has(village) or not _village_plans.has(village): return true
	if not _town_jobs.has(village):
		_start_town_job(village)
		return false
	return WorkerThreadPool.is_task_completed(_town_jobs[village].task)


func _towns_by_distance(from: Vector3) -> Array:
	var order: Array = _village_plans.keys()
	var away := func(name: String) -> float:
		return Vector2((_village_plans[name] as VillageFeature).center).distance_squared_to(Vector2(from.x, from.z))
	order.sort_custom(func(a: String, b: String) -> bool: return away.call(a) < away.call(b))
	return order


## A town's walking grid (waits for its worker if it is still building).
func town_navigation(village: String) -> TownNavigation:
	if not _town_navigation.has(village):
		if _town_jobs.has(village):
			var job: Dictionary = _town_jobs[village]
			WorkerThreadPool.wait_for_task_completion(job.task)
			_town_jobs.erase(village)
			_town_navigation[village] = job.holder.navigation
		elif _village_plans.has(village):
			_town_navigation[village] = TownNavigation.new(_village_plans[village], self)
		else:
			return null
	return _town_navigation[village]


## Worker thread: a chunk's river and lake mesh and every flora tile (only
## reads the baked map; the main thread adds them to the chunk).
func _gather_chunk_decor(groups: Dictionary, built: Dictionary, area: Rect2i) -> void:
	built.water = SurfaceWater.build_chunk(generator.map, area)
	for z in range(0, CHUNK, FLORA_TILE):
		for x in range(0, CHUNK, FLORA_TILE):
			SurfaceFlora.gather(self, Rect2i(area.position + Vector2i(x, z), Vector2i(FLORA_TILE, FLORA_TILE)), groups)
	built.bounds = SurfaceFlora.group_bounds(groups)


## Gathered chunks get their plant meshes built (dropped if the chunk went).
## `wait`: finish every job now (a chunk built at once).
func _collect_decor(wait := false) -> void:
	for i in range(_decor_jobs.size() - 1, -1, -1):
		var job: Dictionary = _decor_jobs[i]
		if not wait and not WorkerThreadPool.is_task_completed(job.task): continue
		WorkerThreadPool.wait_for_task_completion(job.task)
		_decor_jobs.remove_at(i)
		if _chunks.get(job.c) == job.root and is_instance_valid(job.root):
			_finish_decor(job.root, job.groups, job.built.get("bounds", {}))
			# A build step (stream budget): the water's meshes upload as it runs.
			_build_steps.push_front(_add_water_chunk.bind(job.root, job.c, job.built.get("water", {})))


func _finish_decor(root: Node3D, groups: Dictionary, bounds: Dictionary = {}) -> void:
	# One kind of plant per step, so no single frame builds them all.
	for kind: String in groups:
		_build_steps.push_front(_build_flora_kind.bind(root, kind, groups[kind], bounds.get(kind, []), {}))


## One kind of plant, FLORA_SLICE plants per build step: a dense grass kind
## filled in one go held a frame for up to ~55 ms.
const FLORA_SLICE := 384
func _build_flora_kind(root: Node3D, kind: String, list: Array, bounds: Array, state: Dictionary) -> void:
	if not is_instance_valid(root): return
	if state.is_empty():
		state.mm = SurfaceFlora.begin_kind(kind, list, bounds)
		state.at = 0
	var to: int = mini(int(state.at) + FLORA_SLICE, list.size())
	SurfaceFlora.fill_kind(state.mm, kind, list, state.at, to)
	state.at = to
	if to < list.size():
		_build_steps.push_front(_build_flora_kind.bind(root, kind, list, bounds, state))
	else:
		SurfaceFlora.finish_kind(root, kind, state.mm, list, deep_dark_glow)


## Trees: trunk collision everywhere, meshes on clients.
func _build_trees(root: Node3D, area: Rect2i, staged: Dictionary = {}) -> void:
	SurfaceFlora.build_trees(self, root, area, not server_build, staged)


func _finish_trees(root: Node3D, staged: Dictionary) -> void:
	if server_build: return
	SurfaceFlora._falling_leaves(root, staged.sites)
	if deep_dark_glow: deep_dark_glow.register_points(root, staged.glowing)
	# Keep one MultiMesh per species in the whole chunk while spreading uploads.
	for kind: String in staged.groups:
		_build_steps.push_front(SurfaceFlora.build_tree_kind.bind(root, kind, staged.groups[kind]))


## Rivers, lakes (built on a worker) and waterfalls in this chunk.
func _add_water_chunk(root: Node3D, c: Vector2i, built: Dictionary) -> void:
	if not is_instance_valid(root) or _chunks.get(c) != root: return
	var upload_started := Time.get_ticks_usec()
	var water := SurfaceWater.chunk_node(built)
	GpuUploads.spend(upload_started)
	if water: root.add_child(water)
	for fall: Dictionary in _falls_by_chunk.get(c, []):
		if float(fall.top) - float(fall.bottom) > 1.6:
			root.add_child(SurfaceWater.waterfall_mist(fall))


## A camp: tents around a crackling fire in a stone ring.
func _build_camp(root: Node3D, camp: Dictionary) -> void:
	for tent: Dictionary in camp.tents:
		root.add_child(VillageHouse.new().setup({asset = tent.asset, pos = Vector3(tent.pos[0], tent.pos[1], tent.pos[2]),
			yaw = float(tent.yaw), scale = float(tent.scale), solid_size = Vector3(tent.solid[0], tent.solid[1], tent.solid[2]),
			solid_offset = Vector3(tent.offset[0], tent.offset[1], tent.offset[2])}))
	var ring := Obstacle.new().setup("", ObstacleLibrary.get_prefab("surface/campfire_ring"), Biomes.get_biome(int(camp.biome)), true)
	ring.position = Vector3(camp.fire[0], camp.fire[1], camp.fire[2])
	root.add_child(ring)
	if not server_build:
		ring.ignite(0.2, 1.0)


## Who the grass leans away from: the local player, other players and
## creatures near the camera (clients only; the server grows no grass).
func _process(delta: float) -> void:
	super._process(delta)
	if server_build or Net.is_server(): return
	var camera := get_viewport().get_camera_3d()
	if camera == null: return
	var eye := camera.global_position
	var found: Array = []
	for node in get_tree().get_nodes_in_group("local_player") + get_tree().get_nodes_in_group("remote_players"):
		var body := node as Node3D
		if body and body.is_visible_in_tree():
			found.append([body.global_position, 0.75])
	for node in get_tree().get_nodes_in_group("realm_creatures"):
		var creature := node as Enemy
		if creature == null or not creature.is_inside_tree(): continue
		var at := creature.global_position
		if at.distance_squared_to(eye) > 4900.0: continue
		var size := 0.6
		if creature.def: size = maxf(0.5, creature.def.hit_radius * creature.def.model_scale + 0.25)
		found.append([at, size])
	found.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector3).distance_squared_to(eye) < (b[0] as Vector3).distance_squared_to(eye))
	for i in _pushers.size():
		if i < found.size():
			var p: Vector3 = found[i][0]
			_pushers[i] = Vector4(p.x, p.y, p.z, found[i][1])
		else:
			_pushers[i] = Vector4.ZERO
	SurfaceFlora.set_pushers(_pushers)



## Breakable obstacles (ids) within `radius` of `pos` (a gravestone landing).
func obstacles_near(pos: Vector3, radius: float) -> Array:
	var out := []
	for id: String in _obstacles:
		var o: Obstacle = _obstacles[id]
		if is_instance_valid(o) and not o.indestructible and Vector2(o.global_position.x - pos.x, o.global_position.z - pos.z).length() < radius:
			out.append(id)
	return out


## Someone else hit this obstacle (online): it chips here too, and keeps count.
func hit_obstacle(obstacle_id: String, damage: int, at: Vector3) -> void:
	var o: Obstacle = _obstacles.get(obstacle_id)
	if is_instance_valid(o):
		o.net_remote = true
		o.take_hit(at, Vector3.ZERO, damage)
		if is_instance_valid(o):
			o.net_remote = false


## Someone else broke this obstacle (online): it breaks here too.
func remove_obstacle(obstacle_id: String) -> void:
	_destroyed[obstacle_id] = true
	var o: Obstacle = _obstacles.get(obstacle_id)
	if is_instance_valid(o):
		o.destroyed.disconnect(_on_obstacle_destroyed)
		o.net_remote = true
		o.take_hit(o.global_position, Vector3.ZERO, 1 << 30)


func _on_obstacle_destroyed(obstacle: Obstacle) -> void:
	_destroyed[obstacle.obstacle_id] = true
	obstacle_broken.emit(obstacle)
	WorldServer.report_obstacle_destroyed(realm_id, obstacle.obstacle_id)


## Debug helper: an open, walkable spot as close as possible to the middle
## of the first feature of a type (not inside a wall or pillar).
func find_feature_point(type: String) -> Vector3:
	for f in generator.features:
		if f.type != type:
			continue
		for ring in range(0, int(f.radius) + 6):
			for k in maxi(1, ring * 8):
				var p := Vector2(f.center) + Vector2.from_angle(k * TAU / maxi(1, ring * 8)) * ring
				var x := floori(p.x)
				var z := floori(p.y)
				if generator._detail(x, z).size() == 4 and is_walkable(Vector3(x, 0, z)):
					return generator.surface(Vector2(x, z))
	return spawn_point


## Debug helper: a walkable spot inside the given biome, searching rings
## outward from where that biome usually lies.
func find_biome_point(biome_id: int) -> Vector3:
	var from := Vector2(spawn_point.x, spawn_point.z)
	for ring in range(6, int(IslandGenerator.RADIUS) * 2, 6):
		for k in 64:
			var p := from + Vector2.from_angle(k / 64.0 * TAU) * ring
			if generator.map.cell_biome(floori(p.x), floori(p.y)) == biome_id and generator.walkable(p.x, p.y):
				return generator.surface(p)
	return spawn_point


## Enemies on the Surface walk on the ground height instead of sliding
## their bodies over the fine voxel terrain (far too costly for a whole pack):
## they stop colliding with the terrain and are set onto it every frame. Trees,
## rocks and houses still block them physically.
func hold_enemy(enemy: CharacterBody3D) -> void:
	if enemy.collision_mask & Player.TERRAIN_LAYER:
		enemy.collision_mask &= ~Player.TERRAIN_LAYER
	var ground := ground_height(enemy.global_position.x, enemy.global_position.z)
	enemy.global_position.y = ground
	enemy.velocity.y = 0.0


## What the terrain collision used to stop: walls more than a step high and
## the walls of fortresses and ruins.
func enemy_step_blocked(from: Vector3, to: Vector3) -> bool:
	if ground_height(to.x, to.z) > from.y + Player.STEP_HEIGHT:
		return true
	if not generator._shape_grid.has(Vector2i(floori(to.x) >> IslandGenerator.FEATURE_CELL_SHIFT, floori(to.z) >> IslandGenerator.FEATURE_CELL_SHIFT)):
		return false
	var detail: Variant = generator._feature_detail(floori(to.x), floori(to.z))
	if detail == null: return false
	for i in range(4, detail.size(), 3):
		if detail[i] < from.y + 1.8 and detail[i + 1] > from.y + 0.1:
			return true
	return false


func enemy_spawn_clear(pos: Vector3, radius: float, height: float) -> bool:
	for clear in _keep_clear:
		if Vector2(pos.x - clear.x, pos.z - clear.z).length() < KEEP_CLEAR_RADIUS + radius:
			return false
	return generator.enemy_spawn_clear(pos, radius, height) and super.enemy_spawn_clear(pos, radius, height)
