extends Node
## Off-screen stills of the House screen with a made-up fellowship.
## godot --path . res://tools/dev/house_screen_preview.tscn -- --shots=<dir> [--pages=home,shop,...]
func _ready() -> void:
	var out := "user://house_shots"
	var pages := ["home", "shop", "upgrades", "planner", "research", "style"]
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
			cosmetics = {wall = "cream", roof = "teal"}, owned_cosmetics = ["wall:cream", "roof:teal"], completed = [], pet_addons = ["hatching_station", "toy_ball"]}}
	FellowshipClient.view.chests = [{slot = "i2", name = "Potions", min_rank = "officer", used = 3, capacity = 8}]
	FellowshipClient.me = {account_id = 1, rank = "leader"}
	FellowshipClient._service_now = now
	FellowshipClient._received_at = Time.get_ticks_msec() / 1000.0
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--market="):
			var t := Time.get_unix_time_from_system()
			MarketClient.last_search = {page = 0, total = 4, listings = [
				{id = 1, seller = 7, item = {id = "M_herb", count = 12}, price = 240, created = t - 300, category = "material"},
				{id = 2, seller = 8, item = {id = "M_crystal", count = 4}, price = 180, created = t - 4000, category = "material"},
				{id = 3, seller = 9, item = {id = "P_swift", count = 2}, price = 260, created = t - 90000, category = "potion"},
				{id = 4, seller = 7, item = {id = "E_fungal", count = 6}, price = 900, created = t - 60, category = "essence"}]}
			MarketClient.mine = {open = [{id = 5, seller = 0, item = {id = "M_ore", count = 8}, price = 200, created = t - 600}],
				history = [{id = 6, seller = 0, buyer = 3, item = {id = "M_wood", count = 16}, price = 300, closed = t - 7200}]}
			var ms := MarketScreen.open(self, PlayerStats.new(), null)
			ms.show_page(a.substr(9))
			await get_tree().create_timer(0.6).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/market_%s.png" % [out, a.substr(9)])
			get_tree().quit()
			return
		if a.begins_with("--registrar"):
			if a == "--registrar=outsider":
				FellowshipClient.view = {}
				FellowshipClient.invites = [{fellowship_id = 4, name = "Moon Owls", sender = "Mira"}]
			var reg := RegistrarDialog.open(self)
			await get_tree().create_timer(0.8).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/registrar.png" % out)
			reg.show_page("invites" if FellowshipClient.view.is_empty() else "about")
			await get_tree().create_timer(0.6).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/registrar_2.png" % out)
			get_tree().quit()
			return
		if a.begins_with("--tooltips="):
			var x := 40.0
			for id: String in a.substr(11).split(","):
				var tip := ItemTooltip.new()
				tip.stats = PlayerStats.new()
				add_child(tip)
				tip.show_item(Items.make(id))
				tip.set_process(false)
				tip.position = Vector2(x, 40)
				x += 460.0
			for i in 10: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/tooltips.png" % out)
			get_tree().quit()
			return
		if a.begins_with("--demo-items="):
			# The demo stack's stock (Play Fellowship): every essence, then the
			# materials, pet food and eggs, a full stack of each ("id count").
			var lines: PackedStringArray = ["# Play Fellowship's demo stock: every essence first (they fill the bags), then the rest (the Chambers)."]
			var lesser: Array[String] = []
			var boss: Array[String] = []
			for id: String in Essences.all_ids():
				if id.begins_with("EB_"): boss.append(id)
				else: lesser.append(id)
			for id: String in lesser + boss: lines.append("%s %d" % [id, Items.make(id).stack_max])
			for item: Item in Materials.all(): lines.append("%s %d" % [item.id, item.stack_max])
			lines.append("pet_egg %d" % Items.make("pet_egg").stack_max)
			var f := FileAccess.open(a.substr(13), FileAccess.WRITE)
			f.store_string("\n".join(lines) + "\n")
			f.close()
			print("[demo] %d lines" % lines.size())
			get_tree().quit()
			return
		if a == "--thumbs" or a.begins_with("--thumbs="):
			# Shop pictures for things with none: 192 px, transparent, from the front left.
			# --thumbs=plot_wall_2,toy_ball makes only those.
			var list := {hatching_station = "res://props/pets/hatching_nest", feeding_trough = "res://props/fellowship/yard_trough",
					toy_ball = "res://props/fellowship/yard_ball", pet_house = "res://props/fellowship/yard_pet_house",
					scratching_post = "res://props/fellowship/yard_scratcher", plot_wall = "wall_stone", plot_wall_2 = "wall_grand",
					pet_yard = "yard1", pet_yard_2 = "yard3"}
			var only := a.trim_prefix("--thumbs=").split(",", false) if a.begins_with("--thumbs=") else PackedStringArray()
			for id: String in list:
				if not only.is_empty() and id not in only: continue
				var vp := SubViewport.new()
				vp.size = Vector2i(192, 192)
				vp.transparent_bg = true
				vp.own_world_3d = true
				vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
				add_child(vp)
				var root := Node3D.new()
				vp.add_child(root)
				if str(list[id]).begins_with("wall_"):
					var look := str(list[id]).trim_prefix("wall_")
					for piece: Array in [["fence_%s_section" % look, Vector3.ZERO], ["fence_%s_post" % look, Vector3(-0.95, 0, 0)], ["fence_%s_post" % look, Vector3(0.95, 0, 0)]]:
						var art := PlotFence.art(piece[0])
						for part: String in art.meshes:
							if art.meshes[part] == null or art.meshes[part].get_surface_count() == 0: continue
							var m := MeshInstance3D.new()
							m.mesh = art.meshes[part]
							m.transform = Transform3D(Basis.IDENTITY, piece[1]) * art.offset
							m.material_override = VoxModel.glow_material() if part == "glow" else VoxModel.material()
							root.add_child(m)
				elif str(list[id]).begins_with("yard"):
					root.add_child(PetYardFence.new(int(str(list[id]).substr(4)), [0, 0, 0, 0, 12, 14], [], ["hatching_station", "pet_house", "toy_ball", "feeding_trough"]))
				else:
					root.add_child(VillageHouse.new().setup({asset = list[id], pos = Vector3.ZERO, yaw = 0.0, solid_size = Vector3.ZERO}))
				await get_tree().process_frame
				var box := AABB()
				var first := true
				for m: Node in root.find_children("*", "VisualInstance3D", true, false):
					var b: AABB = (m as VisualInstance3D).global_transform * (m as VisualInstance3D).get_aabb()
					box = b if first else box.merge(b)
					first = false
				var light := DirectionalLight3D.new()
				light.rotation = Vector3(-0.9, -0.6, 0)
				vp.add_child(light)
				var env := WorldEnvironment.new()
				env.environment = Environment.new()
				env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
				env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
				env.environment.background_mode = Environment.BG_CLEAR_COLOR
				vp.add_child(env)
				var cam := Camera3D.new()
				cam.projection = Camera3D.PROJECTION_ORTHOGONAL
				cam.size = maxf(box.size.length() * 0.92, 0.5)
				var c := box.get_center()
				cam.position = c + Vector3(-0.65, 0.62, 1.0).normalized() * 20.0
				vp.add_child(cam)
				cam.look_at(c)
				for i in 6: await get_tree().process_frame
				await RenderingServer.frame_post_draw
				vp.get_texture().get_image().save_png("res://props/fellowship/thumbs/%s.png" % (id if id.ends_with("_2") else id + "_1"))
				print("[thumb] ", id)
				vp.queue_free()
			get_tree().quit()
			return
		if a == "--celebrate":
			var screen := HouseScreen.open(self, null, null)
			screen.show_page("upgrades")
			for i in 10: await get_tree().process_frame
			FellowshipCelebration.play(self, "NEW MATERIAL REFINERY", "[Star Mages] built it together.")
			await get_tree().create_timer(1.0).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/celebrate.png" % out)
			get_tree().quit()
			return
		if a == "--soulforge":
			var st := PlayerStats.new()
			SoulforgePanel.open(self, st, 3, null)
			for i in 20: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/soulforge.png" % out)
			get_tree().quit()
			return
		if a.begins_with("--facility="):
			var stats := PlayerStats.new()
			FacilityPanel.open(self, stats, a.substr(11), null)
			for i in 20: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/facility.png" % out)
			get_tree().quit()
			return
	var screen := HouseScreen.open(self, null, null)
	if "--buy" in OS.get_cmdline_user_args():
		screen.show_page("shop")
		for i in 10: await get_tree().process_frame
		screen._buy("build", "alchemy_table")
		await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/house_buy.png" % out)
		get_tree().quit()
		return
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--pick="): screen._planner_pick = a.substr(7)
	for p: String in pages:
		screen.show_page(p)
		for i in 20: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/house_%s.png" % [out, p])
		print("[shots] ", p)
	get_tree().quit()
