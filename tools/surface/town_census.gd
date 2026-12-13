extends Node
## Prints every Surface town's trades: whether the barkeep is inside a bar,
## where the smith stands, the market shops and whether its crystal found a spot.
func _ready() -> void:
	await get_tree().process_frame
	var world := IslandWorld.new({id = "census", seed = WorldServer.MAP_SEED, destroyed = [], spawn_seed = 90817})
	world.server_build = true
	add_child(world)
	for i in 3: await get_tree().process_frame
	for name: String in world._village_plans:
		var v: VillageFeature = world._village_plans[name]
		var trades := []
		for s: Dictionary in v.service_sites: trades.append("%s%s" % [s.role, "(in)" if s.npc.get("indoors", false) else "(out)"])
		var crystal := world.get_node_or_null("BlessingSites/Crystal_" + name.replace(" ", "_")) != null
		print("CENSUS %-16s %-8s %s shops=%s crystal=%s" % [name, v.kind, " ".join(trades), v.markets.map(func(m: Dictionary) -> String: return m.shop), crystal])
	get_tree().quit()
