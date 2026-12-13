extends Node3D
## Town placement review: for each town, a straight-down orthographic still
## (<town>.png, north up, `--span` metres across, centred on the town) and
## <town>.json with what stands there: crystal shrine, service keepers (role,
## position, facing, indoors), market shopkeepers, houses with their roles.
## Pixel = (x - left) / span * width, (z - top) / span * height.
## --shots=<dir> [--towns=A,B] [--span=110] [--wait=14] [--views] (also eye-level views of each keeper)

var world: IslandWorld
var camera := Camera3D.new()
var viewer := VoxelViewer.new()
var atmosphere := Atmosphere.new()


func _ready() -> void:
	Engine.max_fps = 60
	var args := {}
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else ""
	var folder: String = args.get("shots", "/tmp/town_review")
	DirAccess.make_dir_recursive_absolute(folder)
	WorldServer.save_dir = "user://town_review/"
	world = IslandWorld.new({id = "town_review", seed = WorldServer.MAP_SEED, destroyed = [], spawn_seed = 90817})
	add_child(world)
	world.enemy_director.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(atmosphere)
	atmosphere.day_cycle = true
	atmosphere.fog_of_war_hidden = true
	DayNight.forced = 0.5
	atmosphere.snap_to(Biomes.get_biome(Biomes.WOODS))
	camera.far = 4000.0
	add_child(camera)
	camera.make_current()
	viewer.view_distance = 160
	viewer.requires_collisions = false
	add_child(viewer)
	var wanted: PackedStringArray = str(args.get("towns", "")).split(",", false)
	var span := float(args.get("span", "110"))
	var wait := float(args.get("wait", "14"))
	for town: Dictionary in world.generator.map.data.get("settlements", []):
		if float(town.get("plaza_radius", 0.0)) <= 0.0: continue
		if not wanted.is_empty() and not str(town.name) in wanted: continue
		var c := Vector2(float(town.center[0]), float(town.center[1]))
		var ground := world.ground_height(c.x, c.y)
		var middle := Vector3(c.x, ground, c.y)
		await _settle(middle, wait)
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = span
		camera.keep_aspect = Camera3D.KEEP_HEIGHT
		camera.global_transform = Transform3D(Basis.IDENTITY, middle + Vector3(0, 300, 0)).looking_at(middle, Vector3.FORWARD)
		for i in 8: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var name := str(town.name).replace(" ", "_")
		get_viewport().get_texture().get_image().save_png(folder.path_join(name + ".png"))
		var record := _record(town, span)
		var file := FileAccess.open(folder.path_join(name + ".json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(record, "\t"))
		print("TOWN ", name)
		if args.has("views"):
			camera.projection = Camera3D.PROJECTION_PERSPECTIVE
			camera.fov = 62.0
			var spots: Array = record.services.map(func(s: Dictionary) -> Array: return [s.role, s.pos, s.yaw, s.indoors])
			if not record.crystal.is_empty(): spots.append(["crystal", record.crystal.pos, record.crystal.yaw])
			for m: Dictionary in record.markets: spots.append(["shop_" + str(m.shop), m.pos, m.yaw])
			for spot: Array in spots:
				var at := Vector3(spot[1][0], spot[1][1], spot[1][2])
				var facing := Vector3(-sin(float(spot[2])), 0, -cos(float(spot[2])))
				var inside: bool = spot.size() > 3 and spot[3]  # in a bar or forge: a close view from the room
				camera.global_transform = Transform3D(Basis.IDENTITY, at + facing * (3.0 if inside else 7.0) + Vector3.UP * (1.9 if inside else 3.4)).looking_at(at + Vector3.UP * 1.0)
				for i in 10: await get_tree().process_frame
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(folder.path_join("%s_%s.png" % [name, spot[0]]))
	world.queue_free()
	for i in 5: await get_tree().process_frame
	get_tree().quit()


func _settle(middle: Vector3, wait: float) -> void:
	viewer.position = middle
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.global_transform = Transform3D(Basis.IDENTITY, middle + Vector3(0, 40, 30)).looking_at(middle)
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < int(wait * 1000.0):
		world.update_streaming(middle)
		await get_tree().process_frame


static func _v(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


func _record(town: Dictionary, span: float) -> Dictionary:
	var c := Vector2(float(town.center[0]), float(town.center[1]))
	var record := {name = str(town.name), kind = str(town.kind), center = [c.x, c.y], plaza_radius = float(town.plaza_radius),
		radius = float(town.radius), left = c.x - span * 0.5 * 16.0 / 9.0, top = c.y - span * 0.5, span_x = span * 16.0 / 9.0, span_z = span,
		crystal = {}, services = [], markets = [], houses = []}
	var site := world.get_node_or_null("BlessingSites/Crystal_" + str(town.name).replace(" ", "_")) as Node3D
	if site: record.crystal = {pos = _v(site.global_position), yaw = site.global_rotation.y}
	var village: VillageFeature = world._village_plans.get(str(town.name))
	if village:
		for service: Dictionary in village.service_sites:
			record.services.append({role = service.role, pos = _v(service.npc.pos), yaw = float(service.npc.get("yaw", 0.0)),
				indoors = service.npc.get("indoors", false)})
		for h: Dictionary in village.houses:
			record.houses.append({role = h.role, asset = str(h.asset).get_file(), pos = _v(h.pos), yaw = float(h.yaw)})
	for keeper in world.find_children("*", "ShopKeeper", true, false):
		var at := (keeper as Node3D).global_position
		if Vector2(at.x, at.z).distance_to(c) < float(town.radius) + 6.0:
			record.markets.append({shop = keeper.get("shop_id"), pos = _v(at), yaw = (keeper as Node3D).global_rotation.y})
	return record
