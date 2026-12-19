class_name ValleyLook
extends Node
## --valley-look=<dir> (online, on a real window, a --test server so the
## camera may jump): stills of Fellowship Valley from the places players look
## at, over the shoulder: the sea and far mountains all round, the shore, the pond and river, the
## fellowship's house from outside and in, its chests. For reviewing the look.

var main: Node
var dir := ""


func run(out: String) -> void:
	dir = out
	DirAccess.make_dir_recursive_absolute(dir)
	await _wait(3.0)
	if not FellowshipClient.member():
		FellowshipClient.send("create", {name = "Look %d" % (randi() % 900 + 100)})
		await _until(func() -> bool: return FellowshipClient.member(), 8.0)
	await main.travel("fellowship_valley")
	await _wait(5.0)
	var world: FellowshipValleyWorld = main.world
	var view: GroundView = main.player.ground_view
	view.camera_mode = 1
	var only := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--look-only="): only = arg.substr(12)
	if only != "":
		await _focused(world, only)
		print("[look] done")
		get_tree().quit(0)
		return
	# The skyline: from the Green, four ways round, and from high on a slope.
	for i in 4:
		await _shot("mountains_%d" % i, Vector3(0, 0.75, 0), PI * 0.5 * i, 0.05)
	await _shot("mountains_up", Vector3(0, 0.75, 0), 0.6, -0.35)
	await _shot("pond", Vector3(28, 0, 62), 0.0, 0.25)
	await _shot("river", Vector3(40, 0, -60), PI * 0.35, 0.2)
	await _shot("river_mouth", Vector3(31, 0, -112), 0.0, 0.1)
	await _shot("shore_east", Vector3(128, 0, 10), -PI * 0.5, 0.05)
	await _shot("shore_corner", Vector3(-100, 0, 100), PI * 0.75, 0.15)
	# The house: front, side, a window close, inside, and its chests.
	var house: FellowshipHouse = null
	for h: FellowshipHouse in world.houses.values():
		if is_instance_valid(h): house = h
	if house:
		var front := house.global_transform * Vector3(0, 0, 14)
		var yaw := house.global_rotation.y
		await _shot("house_front", front, yaw, 0.2)
		await _shot("house_corner", house.global_transform * Vector3(10, 0, 10), yaw + PI * 0.25, 0.25)
		await _shot("house_close", house.global_transform * Vector3(2, 0, 6.5), yaw, 0.05)
		await _shot("house_roof", house.global_transform * Vector3(-6, 0, 9), yaw - PI * 0.2, 0.45)
		await _shot("gate", house.global_transform * Vector3(0, 0, 32), yaw, 0.15)
		if is_instance_valid(house._fence): house._fence.set_open(true)
		await _shot("gate_open", house.global_transform * Vector3(-3, 0, 31), yaw + 0.3, 0.2)
		await _shot("fence_corner", house.global_transform * Vector3(30, 0, 33), yaw + PI * 0.22, 0.2)
		# The other looks the Plot Wall gives, for review.
		for look: String in ["stone", "grand"]:
			if is_instance_valid(house._fence): house._fence.queue_free()
			house._fence = PlotFence.new(house, look, Color("a8443a"))
			house.add_child(house._fence)
			await _shot("fence_" + look, house.global_transform * Vector3(9, 0, 33), yaw + 0.35, 0.18)
		house._fence_key = ""
		house._plot_fence()
		await _shot("house_gable_east", house.global_transform * Vector3(16, 0, 0), yaw + PI * 0.5, 0.15)
		await _shot("house_gable_west", house.global_transform * Vector3(-16, 0, 0), yaw - PI * 0.5, 0.15)
		await _shot("house_back", house.global_transform * Vector3(0, 0, -15), yaw + PI, 0.15)
		# The chests and the vault, from inside, looking at them.
		for slot_id: String in house.props:
			var c := str(house.wire.get("slots", {}).get(slot_id, {}).get("c", ""))
			if not ("chest" in c or "vault" in c): continue
			var at: Vector3 = (house.props[slot_id] as Node3D).global_position
			var toward := Vector3(house.global_position.x - at.x, 0, house.global_position.z - at.z).normalized()
			var eye := at + toward * 2.6
			var f := (at - eye).normalized()
			await _shot("chest_%s_%s" % [c, slot_id], eye, atan2(-f.x, -f.z), 0.35)
	else:
		print("[look] no house in the valley")
	print("[look] done")
	get_tree().quit(0)


## --look-only=door,petyard: the house door (closed, open, from inside) and
## a full Pet Yard with every add-on, built on this client for review.
func _focused(world: FellowshipValleyWorld, only: String) -> void:
	if "sea" in only:
		# From the beach out over the sea to the far ranges, four ways round.
		await _shot("sea_east", Vector3(138, 0, 4), -PI * 0.5, 0.05)
		await _shot("sea_west", Vector3(-138, 0, -4), PI * 0.5, 0.05)
		await _shot("sea_south", Vector3(-30, 0, 138), PI, 0.05)
		await _shot("sea_north", Vector3(-20, 0, -138), 0.0, 0.05)
		await _shot("sea_high", Vector3(0, 0, 60), 0.0, -0.3)
		return
	var house: FellowshipHouse = null
	for h: FellowshipHouse in world.houses.values():
		if is_instance_valid(h): house = h
	if house == null:
		print("[look] no house in the valley")
		return
	var yaw := house.global_rotation.y
	if "door" in only and is_instance_valid(house.door):
		var dx := house.door.center_x
		if is_instance_valid(house._fence): house._fence.set_open(true)
		await _shot("door_closed", house.global_transform * Vector3(dx + 1.5, 0, 6.0), yaw + 0.2, 0.1)
		house.door.set_open(true)
		await _shot("door_open", house.global_transform * Vector3(dx + 2.5, 0, 5.5), yaw + 0.35, 0.1)
		await _shot("door_inside", house.global_transform * Vector3(dx, 0, -3.0), yaw + PI, 0.1)
	if "inside" in only:
		# The rooms with their wall torches, from the door looking in and back.
		var lay := FellowshipHouse.layout(house.tier())
		var room: Array = lay.get("inside", [[-12, -6, -4, 0.6, 0]])[0]
		var mid := Vector3((float(room[0]) + float(room[2])) * 0.5, 0, (float(room[1]) + float(room[3])) * 0.5)
		await _shot("inside_back", house.global_transform * (mid + Vector3(0, 0, 2.5)), yaw, 0.05)
		await _shot("inside_side", house.global_transform * mid, yaw + PI * 0.5, 0.05)
	if "soulforge" in only:
		var spot: Array = FellowshipHouse.layout(house.tier()).get("slots", {}).get("y1", [-17, 0, 8, 0])
		var holder := Node3D.new()
		holder.position = Vector3(float(spot[0]), float(spot[1]), float(spot[2]))
		house.add_child(holder)
		holder.add_child(SoulforgeShrine.new(FellowshipHouse.stage_asset("soulforge", 3)))
		await _shot("soulforge_front", holder.global_transform * Vector3(1.5, 0, 7.5), yaw + 0.2, 0.25)
		await _shot("soulforge_side", holder.global_transform * Vector3(6, 0, 4), yaw + 0.95, 0.3)
	if "petyard" in only:
		var anchor: Array = FellowshipHouse.layout(house.tier()).get("slots", {}).get("pet_yard", [])
		if anchor.is_empty():
			print("[look] no pet yard anchor at tier %d" % house.tier())
			return
		var holder := Node3D.new()
		holder.position = Vector3(float(anchor[0]), float(anchor[1]), float(anchor[2]))
		holder.rotation.y = float(anchor[3])
		house.add_child(holder)
		var addons: Array = FellowshipCatalog.data().get("pet_addons", {}).keys()
		holder.add_child(PetYardFence.new(3, anchor, [], addons))
		var front := holder.global_transform * Vector3(0, 0, 9.5)
		await _shot("petyard_front", front, holder.global_rotation.y, 0.35)
		await _shot("petyard_corner", holder.global_transform * Vector3(7, 0, 9), holder.global_rotation.y + 0.6, 0.4)
		await _shot("petyard_gate", holder.global_transform * Vector3(0, 0, 5.0), holder.global_rotation.y, 0.25)


## Camera over the shoulder at `at`, facing `yaw` (0 = north), pitched down by `pitch`.
func _shot(name: String, at: Vector3, yaw: float, pitch: float) -> void:
	var player: Player = main.player
	var world: GameWorld = main.world
	at.y = world.ground_height(at.x, at.z) + 0.1
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.camera_yaw = yaw
	player.ground_view.look_pitch = -pitch
	await get_tree().create_timer(2.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name])
	print("[look] ", name)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
	while main.get("_traveling"): await get_tree().process_frame


func _until(check: Callable, timeout: float) -> void:
	var end := Time.get_ticks_msec() / 1000.0 + timeout
	while not check.call() and Time.get_ticks_msec() / 1000.0 < end:
		await get_tree().create_timer(0.25).timeout
