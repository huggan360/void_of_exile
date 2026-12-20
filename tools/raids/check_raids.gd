extends Node
## Headless raid data checks: plans, layouts, a run's chests and wards, loot.
## godot_voxel_editor --headless --path . res://tools/raids/check_raids.tscn
var failures := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", what)

func _ready() -> void:
	for id: String in RaidSites.ORDER:
		var site := RaidSites.site(id)
		var definition := Dungeons.definition(str(site.dungeon))
		check(not definition.is_empty(), "%s has a definition" % id)
		var layout := DungeonLayout.new(definition, 1234)
		check(layout.spots.hoard.size() == 1, "%s one main hoard" % id)
		check(layout.open(floori(layout.spawn.x), floori(layout.spawn.z)), "%s spawn on floor" % id)
		check(layout.open(floori(layout.spawn.x), floori(layout.spawn.z) + 4), "%s exit on floor" % id)
		for at: Vector3 in layout.spots.chests + layout.spots.wards + layout.spots.posts + layout.spots.hoard:
			check(layout.open(floori(at.x), floori(at.z)), "%s spot %s on floor" % [id, at])
		var record := Dungeons.record("dng_%s_1" % site.dungeon, str(site.dungeon), 777, "realm_1")
		var world := Dungeons.create_world(record)
		check(world is RaidWorld, "%s makes a RaidWorld" % id)
		var raid := world as RaidWorld
		check(raid.wards.size() >= 2, "%s at least two wards" % id)
		var hoards := raid.chests.filter(func(c: Dictionary) -> bool: return RaidLoot.is_hoard(str(c.type)))
		check(hoards.size() in [1, 2], "%s one or two hoards" % id)
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		for kind: String in LootBag.RAID:
			var items := RaidLoot.roll(str(site.dungeon), kind, rng)
			check(items.size() >= 2, "%s %s has items" % [id, kind])
			for item: Item in items: check(item != null and Items.exists(item.id), "%s %s item exists" % [id, kind])
		print("%s: %d x %d m, rooms %d, chests %d (hoards %d), wards %d, posts %d, door %s yaw %.2f" % [id,
			layout.extent * 2, layout.extent * 2, layout.rooms.size(), raid.chests.size(), hoards.size(), raid.wards.size(),
			layout.spots.posts.size(), RaidSites.door(id), RaidSites.facing(id)])
		_check_interior(raid)
		_check_routes(raid)
		if id == "manor": _check_guards(raid)
		if raid.guards != null: raid.guards.release()
		if raid.enemy_director.get_parent() == null: raid.enemy_director.free()
		world.free()
	var sample := RaidLoot.roll("raid_fortress", "hoard_royal", RandomNumberGenerator.new())
	print("royal hoard: ", ", ".join(sample.map(func(i: Item) -> String: return "%s x%d (%d)" % [i.item_name, i.count, RaidLoot.rarity(i)])))
	check(Items.make("hoard_key") != null and not Items.make("hoard_key").soulbound(), "hoard key tradeable")
	# The Forgotten (docs/dungeons/THE_FORGOTTEN.md).
	var fw := Dungeons.create_world(Dungeons.record("dng_the_forgotten_1", "the_forgotten", 4242, "realm_1"))
	check(fw is ForgottenWorld, "the Forgotten makes a ForgottenWorld")
	check((fw as ForgottenWorld).order.size() >= 3, "monument rooms (%d)" % (fw as ForgottenWorld).order.size())
	print("forgotten: rooms %d, monuments %d" % [(fw as ForgottenWorld).layout.rooms.size(), (fw as ForgottenWorld).order.size()])
	(fw as DungeonWorld).enemy_director.free()
	fw.free()
	for id: String in ["ferryman", "forgotten_monument", "forgotten_grief", "forgotten_mire", "forgotten_unwept", "forgotten_soul", "forgotten_wraith"]:
		check(Enemies.get_def(id) != null and Enemies.get_def(id).id == id, "enemy %s" % id)
	check(Enemies.get_def("ferryman").portal_drop.get("dungeon", "") == "the_forgotten", "the Ferryman opens the Forgotten")
	for id: String in Items.DIVINE_SETS.Forgotten: check(Items.make(id) != null, "set piece %s" % id)
	for id: String in ["EB_forgotten_grief", "EB_forgotten_mire", "EB_forgotten_unwept"]: check(Items.exists(id), "essence %s" % id)
	print("raid checks: %s" % ("ok" if failures == 0 else "%d failed" % failures))
	get_tree().quit(1 if failures else 0)


func _check_interior(raid: RaidWorld) -> void:
	var before := raid.layout.floor_cells.size()
	var interior := RaidInterior.new()
	var started := Time.get_ticks_msec()
	interior.build(raid)
	var instances := 0
	var batches := 0
	var pending: Array[Node] = [interior]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		for child in node.get_children(): pending.append(child)
		if node is MultiMeshInstance3D:
			batches += 1
			instances += node.multimesh.instance_count
	check(interior._lamps.size() >= 10, "%s has practical lighting" % raid.site_id)
	check(instances > 1000, "%s builds detailed geometry" % raid.site_id)
	check(batches < 550, "%s spatially batched (%d batches)" % [raid.site_id, batches])
	check(raid.layout.floor_cells.size() == before, "interior preserves authored floor")
	check(raid.roofed and is_equal_approx(raid.roof_cut_height(Vector3(0, 1, 0)), 3.5), "section follows player height")
	check(RaidInterior.outdoors("fortress", Vector2i(27, 22)), "courtyard open")
	check(not RaidInterior.outdoors("fortress", Vector2i(6, 22)), "barracks covered")
	check(RaidInterior.outdoors("maze", Vector2i(12, 12)), "hedge paths open")
	if raid.site_id == "observatory":
		check(interior._motion.size() >= 12, "clock room has moving gears, planets and pendulums")
		var gear_a: Dictionary = interior._motion[0]
		var gear_b: Dictionary = interior._motion[1]
		check(is_equal_approx(float(gear_a.speed) * 56, -float(gear_b.speed) * 28), "meshing gears match tooth speeds")
		var previous: Basis = gear_a.node.basis
		interior._process(0.5)
		check(gear_a.node.basis != previous, "gear actually rotates")
	print("  interior: %d boxes, %d batches, %d ms" % [instances, batches, Time.get_ticks_msec() - started])
	interior.free()
	var terrain_generator := FineDungeonGenerator.new(raid.layout, raid.theme)
	var buffer := VoxelBuffer.new()
	buffer.create(8, 32, 8)
	terrain_generator._generate_block(buffer, Vector3i.ZERO, 0)
	check(buffer.get_voxel(1, 3, 1, VoxelBuffer.CHANNEL_TYPE) != 0, "fine floor retained")
	check(buffer.get_voxel(1, 20, 1, VoxelBuffer.CHANNEL_TYPE) == 0, "fine terrain no longer draws generic walls")
	RaidInterior.add_walls(raid)
	check(raid.get_node("RaidWalls").get_child_count() > 0, "server wall collision exists independently of visuals")


func _check_routes(raid: RaidWorld) -> void:
	raid.guards = RaidGuards.new(raid)
	check(raid.guards.sheltered(raid.layout.spawn), "arrival sheltered")
	check(raid.guards.sheltered(raid.layout.spawn + Vector3.BACK * 4), "return portal sheltered")
	for chest in raid.chests:
		var approach: Vector3 = chest.pos + Vector3.FORWARD.rotated(Vector3.UP, chest.yaw) * 1.5
		check(raid.is_walkable(approach), "latch faces open floor")
		check(not raid.guards.path(raid.layout.spawn, chest.pos).is_empty(), "chest accessible from arrival")
	for at: Vector3 in raid.layout.spots.posts:
		var route := raid.guards.route(at)
		check(route.size() >= 2, "%s post has a patrol loop" % raid.site_id)
		for i in route.size():
			var path := raid.guards.path(route[i], route[(i + 1) % route.size()], true)
			check(not path.is_empty(), "route closes through reachable cells")
			for p in path:
				check(raid.layout.open(floori(p.x), floori(p.y)), "patrol stays on authored floor")
				check(not raid.guards.sheltered(Vector3(p.x, 1, p.y)), "patrol avoids arrival")


class GuardActor extends Enemy:
	func _ready() -> void: pass
	func _process(_delta: float) -> void: pass
	func _physics_process(_delta: float) -> void: pass

class GuardTarget extends Node3D:
	var frozen := false

func _test_pack(raid: RaidWorld, at: Vector3, index: int) -> EnemyPack:
	var pack := EnemyPack.new()
	pack.site = {id = "check_%d" % index, pos = at, guard_index = index}
	var actor := GuardActor.new()
	actor.setup(Enemies.get_def("lost_soul"), pack, raid.enemy_director)
	actor.position = at
	actor.state = Enemy.State.IDLE
	raid.enemy_director.add_child(actor)
	pack.members.append(actor)
	raid.guards.attach(pack)
	return pack

func _check_guards(raid: RaidWorld) -> void:
	var director := raid.enemy_director
	director.world = raid
	director.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(director)
	var at := RaidInterior.plan_position(RaidPlans.PLANS.manor, Vector2i(25, 22))
	var first := _test_pack(raid, at, 1)
	var second := _test_pack(raid, raid.layout.spots.posts[4], 2)
	var guard := first.members[0].raid_guard
	var other := second.members[0].raid_guard
	var player := GuardTarget.new()
	add_child(player)
	player.position = at + Vector3(0, 0, 3)
	director.players.append(player)
	first.members[0]._facing = PI
	player.position = raid.layout.spawn
	guard.actor.position = player.position + Vector3.FORWARD
	guard.tick(3.0)
	check(not raid.woken and guard.suspicion == 0.0, "arrival blocks hearing and sight")
	guard.actor.position = at
	player.position = at + Vector3.RIGHT * 8
	guard.actor._facing = -PI / 2
	for step in 20: guard.tick(0.1)
	check(guard.suspicion > 0.0 and guard.suspicion < 1.0 and not raid.woken, "two seconds of midrange sight leave time to react")
	guard.stage = RaidGuards.Stage.PATROL
	guard.suspicion = 0.0
	guard.sense_timer = 0
	guard.actor._facing = PI
	player.position = at + Vector3.BACK * 3
	guard.tick(0.2)
	check(guard.stage == RaidGuards.Stage.SUSPICIOUS, "sight stops patrol and raises suspicion")
	player.frozen = true
	guard.tick(0.7)
	check(guard.stage == RaidGuards.Stage.INVESTIGATE, "suspicious guard investigates last sighting")
	guard.tick(0.1)
	check(guard.move != Vector3.ZERO, "investigation walks a navigable path")
	player.frozen = false
	guard.sense_timer = 0
	guard.tick(2.0)
	check(guard.stage == RaidGuards.Stage.ALERTED and other.stage == RaidGuards.Stage.ALERTED, "full sight suspicion alerts every pack")
	other.stage = RaidGuards.Stage.PATROL
	first.alert(player.position)
	check(raid.woken and other.stage == RaidGuards.Stage.ALERTED, "pack hit raises instance-wide alarm")
	check(raid.wire_state().woken, "late client state includes alarm")
	var late := _test_pack(raid, raid.layout.spots.posts[5], 3)
	check(late.members[0].raid_guard.stage == RaidGuards.Stage.ALERTED, "newly spawned guard inherits alarm")
	player.frozen = true
	raid.guards.alarm_until = 0.0
	guard.tick(19.0)
	check(guard.stage == RaidGuards.Stage.SEARCH, "lost target leads to search")
	guard.tick(7.1)
	check(guard.stage == RaidGuards.Stage.PATROL, "search expires back to patrol")
	guard.tick(0.1)
	check(guard.move != Vector3.ZERO, "patrol resumes after alarm without omniscience")
	var walked_from := guard.actor.position
	for step in 100:
		guard.tick(0.1)
		guard.actor.position += guard.move * 0.22
		check(raid.is_walkable(guard.actor.position), "patrol motion stays out of walls")
	check(walked_from.distance_to(guard.actor.position) > 2.0, "patrol progresses along its route")
	player.free()
	director.players.clear()
	raid.guards.release()
	for pack in [first, second, late]:
		for actor: Enemy in pack.members:
			actor.pack = null
			actor.free()
		pack.members.clear()
	remove_child(director)
	for key in raid._packs: Enemies.pack_overrides.erase(key)
