extends Node
## Read-only Surface contract, including an on-foot route up the stone flights.
## No server, account service, renderer, terrain streaming or network listener.
var world: IslandWorld
var failures := 0
var checks := 0

func verify(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("SURFACE CAMPAIGN FAILED: " + label)

func anchor(at: Variant, label: String) -> void:
	if at is String: return # Runtime death and dungeon positions use recovery QA.
	var pos := Campaigns.resolve(at, world)
	verify(pos.is_finite() and Campaigns.spawn_clear(pos, world), label + " resolves clear and dry: " + str(pos))
	if pos.is_finite() and not Campaigns.spawn_clear(pos, world):
		print("ANCHOR DIAGNOSTIC ", label, " terrain=", world.generator.enemy_spawn_clear(pos, 0.6, 4.0, true), " water=", world.is_water(pos), " landmark=", Campaigns._landmark_clear(pos, world, 0.6, 4.0))
		for corner in [Vector2(-0.6, -0.6), Vector2(0.6, -0.6), Vector2(-0.6, 0.6), Vector2(0.6, 0.6)]:
			print("corner rise ", world.ground_height(pos.x + corner.x, pos.z + corner.y) - pos.y)

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	GameServer.set_physics_process(false)
	world = IslandWorld.new({id = "camp_surface_contract", seed = WorldServer.MAP_SEED, destroyed = [], astral_station = true})
	for npc: String in Campaigns.NPCS:
		var info: Dictionary = Campaigns.NPCS[npc]
		if info.world == "campaign": anchor(info.at, "npc/" + npc)
	for id: String in Campaigns.LIST:
		var def := Campaigns.get_def(id)
		for step: Dictionary in def.steps + def.get("side", []):
			if step.get("world", "") != "campaign": continue
			if step.has("at"): anchor(step.at, id + "/" + step.id)
			for object: Dictionary in step.get("objects", []): anchor(object.at, id + "/" + object.id)
			if step.has("village"):
				anchor({village = step.village}, id + "/" + step.id + "/town")
				var town: VillageFeature = world._village_plans.get(str(step.village))
				if step.kind == "ask_around": verify(town != null and town.residents.size() >= 3, id + " has villagers to ask")
				if step.kind == "set_home": verify(town != null and not town.residents.filter(func(resident: Dictionary) -> bool: return resident.role == "steward").is_empty(), id + " has a home steward")
	# Film references are locations too: no fallback to the player's feet.
	for id: String in Cutscenes.all():
		var film: Dictionary = Cutscenes.all()[id]
		for entry: Dictionary in film.get("shots", []) + film.get("actors", []):
			if entry.has("place"): anchor(entry.place, "film/" + id)
			if entry.has("village"): anchor({village = entry.village}, "film/" + id)
	for mouth in 4: anchor({rootwell = mouth}, "Rootwell mouth " + str(mouth))
	anchor(Campaigns.CASTLE_GATE, "summit crowned gate")
	var gate := Campaigns.resolve(Campaigns.CASTLE_GATE, world)
	verify(Campaigns.spawn_clear(gate, world, 2.2, 5.0), "Whole gate is outside roots and Sanctum collision")
	var tree: Dictionary = world.generator.map.data.mother_tree
	verify(not Campaigns.spawn_clear(Vector3(float(tree.at[0]), float(tree.y), float(tree.at[1])), world), "Tree trunk is rejected before streaming")
	var temple: Dictionary = tree.temple
	verify(not Campaigns.spawn_clear(Vector3(float(temple.at[0]), float(temple.y), float(temple.at[1])), world), "Sanctum is rejected before streaming")
	await _climb()
	print("CAMPAIGN SURFACE: %d checks, %d failures; finale NPC %s; gate %s" % [checks, failures, Campaigns.resolve(Campaigns.NPCS.aurelian.at, world), gate])
	world.gates.free()
	world.enemy_director.free()
	world.free()
	get_tree().quit(1 if failures else 0)

func _climb() -> void:
	var stairs: Array = world.generator.map.data.stairways
	var first: Array = stairs[0].points[0]
	var start := Vector3(float(first[0]), 0, float(first[1]))
	start.y = world.ground_height(start.x, start.z)
	var goal := Campaigns.resolve(Campaigns.NPCS.aurelian.at, world)
	var finder := QuestPathfinder.new()
	# The same step height and sub-metre edge sampling as the player's guide.
	finder.begin(start, [goal], _walk_sample, Rect2i(-510, -510, 1020, 1020), 1.0)
	var started := Time.get_ticks_msec()
	while not finder.finished and Time.get_ticks_msec() - started < 180000:
		finder.step(1024, 10000)
		await get_tree().process_frame
	verify(finder.finished and finder.reached, "Stone flights provide a continuous foot route from foothill to Aurelian")
	print("SUMMIT FOOT ROUTE: reached=", finder.reached, " points=", finder.path.size(), " sampled=", finder._samples.size())

func _walk_sample(at: Vector2) -> Dictionary:
	var y := world.ground_height(at.x, at.y)
	var pos := Vector3(at.x, y, at.y)
	# Keep this search on the baked road network and clear summit apron. This
	# proves the flights work, rather than finding a way up a natural slope.
	var flags := world.generator.map.cell_flags(floori(at.x), floori(at.y))
	var on_route := (flags & (SurfaceMap.ROAD | SurfaceMap.TRAIL | SurfaceMap.TOWN)) != 0 or at.length() < 86.0
	var passable := on_route and world.is_walkable(pos) and not world.is_hazard(pos) and not world.is_water(pos)
	if passable: passable = Campaigns._landmark_clear(pos, world, 0.4, 2.0)
	return {height = y, passable = passable, road = on_route}
