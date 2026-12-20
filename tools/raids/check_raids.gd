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
		world.free()
	var sample := RaidLoot.roll("raid_fortress", "hoard_royal", RandomNumberGenerator.new())
	print("royal hoard: ", ", ".join(sample.map(func(i: Item) -> String: return "%s x%d (%d)" % [i.item_name, i.count, RaidLoot.rarity(i)])))
	check(Items.make("hoard_key") != null and not Items.make("hoard_key").soulbound(), "hoard key tradeable")
	# The Forgotten (docs/dungeons/THE_FORGOTTEN.md).
	var fw := Dungeons.create_world(Dungeons.record("dng_the_forgotten_1", "the_forgotten", 4242, "realm_1"))
	check(fw is ForgottenWorld, "the Forgotten makes a ForgottenWorld")
	check((fw as ForgottenWorld).order.size() >= 3, "monument rooms (%d)" % (fw as ForgottenWorld).order.size())
	print("forgotten: rooms %d, monuments %d" % [(fw as ForgottenWorld).layout.rooms.size(), (fw as ForgottenWorld).order.size()])
	fw.free()
	for id: String in ["ferryman", "forgotten_monument", "forgotten_grief", "forgotten_mire", "forgotten_unwept", "forgotten_soul", "forgotten_wraith"]:
		check(Enemies.get_def(id) != null and Enemies.get_def(id).id == id, "enemy %s" % id)
	check(Enemies.get_def("ferryman").portal_drop.get("dungeon", "") == "the_forgotten", "the Ferryman opens the Forgotten")
	for id: String in Items.DIVINE_SETS.Forgotten: check(Items.make(id) != null, "set piece %s" % id)
	for id: String in ["EB_forgotten_grief", "EB_forgotten_mire", "EB_forgotten_unwept"]: check(Items.exists(id), "essence %s" % id)
	print("raid checks: %s" % ("ok" if failures == 0 else "%d failed" % failures))
	get_tree().quit(1 if failures else 0)
