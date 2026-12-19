extends Node
## Headless checks for the trading folk: every row's items exist, the Hunter's board is
## six rows and changes by the hour, the places resolve. No scene, accounts or sockets.
## godot_voxel_editor --headless --path . res://tools/npcs/check_npcs.tscn
var failures := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", what)

func _ready() -> void:
	var hour := 493000
	for npc: String in Exchanges.NPCS:
		var rows := Exchanges.offers(npc, hour)
		check(not rows.is_empty(), "%s has rows" % npc)
		for row: Dictionary in rows:
			for pair: Array in row.give + row.get: check(Items.exists(str(pair[0])), "%s %s: %s exists" % [npc, row.id, pair[0]])
			check(not row.get.is_empty() or int(row.dots) > 0, "%s %s gives something" % [npc, row.id])
		print("%s: %d rows" % [npc, rows.size()])
	var board := Exchanges.offers("hunter", hour)
	check(board.size() == 6, "six bounties")
	check(str(board.map(func(r: Dictionary) -> String: return r.id)) != str(Exchanges.offers("hunter", hour + 1).map(func(r: Dictionary) -> String: return r.id)), "board changes by the hour")
	for row: Dictionary in board:
		print("  bounty ", ", ".join(row.give.map(func(g: Array) -> String: return "%dx %s" % [g[1], g[0]])), "  ->  ",
			", ".join(row.get.map(func(g: Array) -> String: return "%dx %s" % [g[1], g[0]])), " +%d Dots" % int(row.dots) if int(row.dots) > 0 else "")
	for spot: Dictionary in NpcPlaces.summit() + NpcPlaces.rootwell():
		print("  %s at %s" % [spot.kind, spot.pos])
		check(Exchanges.NPCS.has(str(spot.kind)) or Shops.DEFS.has(str(spot.kind)), "%s is a trader or a shop" % spot.kind)
	check(NpcPlaces.rootwell().size() == 3, "three in the deep")
	print("  beacon ", NpcPlaces.beacon().pos)
	var food := Items.make("F_pet_feast")
	check(food != null and "Feed power" in food.abilities[0], "feed power shown")
	print("npc checks: %s" % ("ok" if failures == 0 else "%d failed" % failures))
	get_tree().quit(1 if failures else 0)
