extends Node
## Off-screen stills of the House screen with a made-up fellowship.
## godot --path . res://tools/dev/house_screen_preview.tscn -- --shots=<dir> [--pages=home,shop,...]
func _ready() -> void:
	var out := "user://house_shots"
	var pages := ["home", "shop", "upgrades", "planner", "research", "treasury", "style"]
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--shots="): out = a.substr(8)
		if a.begins_with("--pages="): pages = Array(a.substr(8).split(","))
	DirAccess.make_dir_recursive_absolute(out)
	var now := Time.get_unix_time_from_system()
	var proj := func(kind: String, target: Variant, to: int, started: float, ends: float, paid := 1.0) -> Dictionary:
		return {kind = kind, target = target, to_level = to, slot = "", needs = {dots = 4000, items = {M_wood = 10}},
				paid = {dots = int(4000 * paid), items = {M_wood = int(10 * paid)}}, contrib = {}, started = started, ends = ends}
	FellowshipClient.view = {id = 1, name = "Star Mages", treasury = 48200, permissions = {},
		members = [{account_id = 1, username = "Hugo", rank = "leader", online = true, contributed = 12000},
			{account_id = 2, username = "Mira", rank = "officer", online = true, contributed = 5400},
			{account_id = 3, username = "Tobbe", rank = "member", online = false, contributed = 800}],
		data = {tier = 3, tier_project = proj.call("tier", 4, 4, 0.0, 0.0, 0.4), research_project = null, research = {swift_hands = 1},
			slots = {bench = {c = "house_bench", lvl = 1, project = null}, i1 = {c = "alchemy_table", lvl = 2, project = null},
				i2 = {c = "chest", lvl = 1, project = null}, i3 = {c = "cooking_station", lvl = 1, project = proj.call("upgrade", "cooking_station", 2, now - 50, now + 240)},
				i4 = {c = "refinery", lvl = 0, fresh = true, project = proj.call("build", "refinery", 1, now - 200, now - 5)},
				u1 = {c = "research_desk", lvl = 1, project = null}, u3 = {c = "armchair", lvl = 1, fresh = true, project = null},
				y1 = {c = "garden_bed", lvl = 1, project = null}, pet_yard = {c = "pet_yard", lvl = 1, project = null}},
			jobs = [{id = 3, slot = "i1", recipe = "plank", account = 1, started = now - 100, ends = now + 300}],
			cosmetics = {wall = "cream", roof = "teal"}, owned_cosmetics = ["wall:cream", "roof:teal"], completed = []}}
	FellowshipClient.me = {account_id = 1, rank = "leader"}
	FellowshipClient._service_now = now
	FellowshipClient._received_at = Time.get_ticks_msec() / 1000.0
	var screen := HouseScreen.open(self, null, null)
	for p: String in pages:
		screen.show_page(p)
		for i in 20: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/house_%s.png" % [out, p])
		print("[shots] ", p)
	get_tree().quit()
