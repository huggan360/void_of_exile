extends Node3D
## Scene-free authoritative layout, path connectivity, voxel and client checks.
var _failures := 0
var _report := PackedStringArray()


func check(ok: bool, what: String) -> void:
	var line := "[valley] %s %s" % ["PASS" if ok else "FAIL", what]
	print(line)
	_report.append(line)
	if not ok: _failures += 1


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var start := Time.get_ticks_msec()
	var world := FellowshipValleyWorld.new({id = "fvl_42"})
	world.server_build = true
	add_child(world)
	check(FellowshipValleyWorld.id_for(42) == "fvl_42" and FellowshipValleyWorld.is_valley("fvl_42")
		and FellowshipValleyWorld.is_valley("fellowship_valley") and not FellowshipValleyWorld.is_valley("hall"), "realm ids")
	check(world.get_child_count() == 0 and world.terrain == null and world.waygate == null, "server build creates layout data only")
	check(world.display_name == "Fellowship Valley" and world.spawn_point == FellowshipValleyWorld.SPAWN_POINT, "display name and arrival")
	check(world.is_walkable(world.spawn_point), "spawn is walkable")
	check(world.is_walkable(FellowshipValleyWorld.GATE_POS), "gate is walkable")
	check(not world.first_person_at(world.spawn_point), "outdoors keeps the selected camera")
	check(FellowshipValleyWorld.PLOTS.size() == 10, "ten housing plots")
	check(FellowshipValleyWorld.plot_at(Vector3(0, 0, 0)) == -1, "Green is outside all plots")
	var reached := _reachable(world)
	for i in FellowshipValleyWorld.PLOTS.size():
		var frame := FellowshipValleyWorld.plot_transform(i)
		var lo := INF
		var hi := -INF
		var samples_match := true
		for z in range(-24, 25, 2):
			for x in range(-24, 25, 2):
				var p := frame * Vector3(x, 0, z)
				var h := world.ground_height(p.x, p.z)
				lo = minf(lo, h)
				hi = maxf(hi, h)
				samples_match = samples_match and FellowshipValleyWorld.plot_at(p) == i
		check(hi - lo < 0.3 and absf(lo - frame.origin.y) < 0.01, "plot %d flat at its declared height (spread %.2f m)" % [i, hi - lo])
		check(samples_match, "plot_at recognizes plot %d including corners" % i)
		var drive := frame * Vector3(0, 0, 24)
		check(reached.has(Vector2i(roundi(drive.x), roundi(drive.z))), "plot %d drive reachable from Valley Green" % i)
		var clear_drive := true
		for j in FellowshipValleyWorld.DRIVE.size() - 1:
			clear_drive = clear_drive and world.clear_segment(frame * FellowshipValleyWorld.DRIVE[j], frame * FellowshipValleyWorld.DRIVE[j + 1])
		check(clear_drive, "plot %d drive connects road to house door" % i)
	var overlap := false
	for i in FellowshipValleyWorld.PLOTS.size():
		for j in range(i + 1, FellowshipValleyWorld.PLOTS.size()):
			var a: Vector3 = FellowshipValleyWorld.PLOTS[i].pos
			var b: Vector3 = FellowshipValleyWorld.PLOTS[j].pos
			if absf(a.x - b.x) < 48 and absf(a.z - b.z) < 48: overlap = true
	check(not overlap, "plot pads never overlap")
	var road_clear := true
	for i in FellowshipValleyWorld.ROAD.size() - 1:
		road_clear = road_clear and world.clear_segment(FellowshipValleyWorld.ROAD[i], FellowshipValleyWorld.ROAD[i + 1])
	check(road_clear, "entire loop road stays walkable")
	var scenery_clear := true
	for tree: Dictionary in FellowshipValleyWorld._trees:
		if FellowshipValleyWorld.plot_at(tree.pos) >= 0: scenery_clear = false
	for entry: Dictionary in FellowshipValleyWorld._furniture:
		if FellowshipValleyWorld.plot_at(entry.xform.origin) >= 0: scenery_clear = false
	check(scenery_clear, "all trees and furniture stay outside plot pads")
	var enclosed := true
	for i in range(-176, 177, 4):
		for p in [Vector3(i, 0, -131), Vector3(i, 0, 131), Vector3(-131, 0, i), Vector3(131, 0, i)]:
			p.y = world.ground_height(p.x, p.z)
			if world.is_walkable(p): enclosed = false
	check(enclosed, "continuous mountain perimeter blocks exit")
	check(world.is_water(Vector3(28, -0.5, 38)) and not world.is_water(Vector3(0, -0.5, 9)), "water query is limited to pond and river")
	check(not world.is_walkable(Vector3(28, -2, 38)), "pond bed cannot be walked")
	for i in FellowshipValleyWorld.BRIDGES.size():
		var b: Dictionary = FellowshipValleyWorld.BRIDGES[i]
		var p: Vector2 = b.rect.get_center()
		var at := Vector3(p.x, b.height, p.y)
		check(world.is_walkable(at) and not world.is_water(at) and reached.has(Vector2i(roundi(p.x), roundi(p.y))), "bridge %d is dry and reachable" % i)
		var half := Vector3(b.rect.size.x * 0.5 + 2, 0, 0) if b.along_x else Vector3(0, 0, b.rect.size.y * 0.5 + 2)
		check(world.clear_segment(at - half, at + half), "bridge %d has walkable approaches" % i)
	var trunk: Dictionary = FellowshipValleyWorld._trees[0]
	check(not world.is_walkable(trunk.pos), "server blocks the Green's old oak trunk")
	_check_voxels(world)
	# Directly exercise loader selection without networking or forbidden server edits.
	var loader := WorldLoader.new()
	add_child(loader)
	for record in [{id = "fvl_7"}, {id = "valley_test", valley = true}]:
		var loaded := await loader.prepare(record.id, record)
		check(loaded is FellowshipValleyWorld, "world loader recognizes %s" % record.id)
		if is_instance_valid(loaded): loaded.free()
	loader.free()
	world.free()
	var preview := load("res://tools/fellowship/valley_preview.gd") as Script
	check(preview != null and preview.can_instantiate(), "still-preview script loads without opening a window")
	if "--client" in OS.get_cmdline_user_args(): await _check_client()
	var summary := "[valley] complete failures=%d elapsed=%.2fs" % [_failures, (Time.get_ticks_msec() - start) / 1000.0]
	print(summary)
	_report.append(summary)
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--output="):
			var file := FileAccess.open(arg.trim_prefix("--output="), FileAccess.WRITE)
			if file: file.store_string("\n".join(_report) + "\n")
	get_tree().quit(1 if _failures else 0)


func _check_voxels(world: FellowshipValleyWorld) -> void:
	var generator := FellowshipValleyTerrain.new()
	var deck := FellowshipValleyWorld.BRIDGES[0].rect.get_center() as Vector2
	var vx := floori(deck.x * 4)
	var vz := floori(deck.y * 4)
	var buf := VoxelBuffer.new()
	buf.create(4, 32, 4)
	generator._generate_block(buf, Vector3i(vx, -12, vz), 0)
	var top := roundi(world.ground_height(deck.x, deck.y) * 4)
	check(buf.get_voxel(0, top - 1 + 12, 0, VoxelBuffer.CHANNEL_TYPE) == SurfaceBlocks.PLANKS, "quarter-metre bridge deck is generated")
	check(buf.get_voxel(0, 11, 0, VoxelBuffer.CHANNEL_TYPE) == Blocks.AIR, "bridge leaves air over the riverbed")
	check(buf.get_voxel(0, 3, 0, VoxelBuffer.CHANNEL_TYPE) == SurfaceBlocks.RIVERBED, "riverbed remains below bridge")


func _reachable(world: FellowshipValleyWorld) -> Dictionary:
	var start := Vector2i(roundi(world.spawn_point.x), roundi(world.spawn_point.z))
	var found := {start: true}
	var todo: Array[Vector2i] = [start]
	var index := 0
	while index < todo.size():
		var at := todo[index]
		index += 1
		var h := world.ground_height(at.x, at.y)
		for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = at + step
			if found.has(next): continue
			var nh := world.ground_height(next.x, next.y)
			if absf(nh - h) > 0.75 or not world.is_walkable(Vector3(next.x, nh, next.y)): continue
			found[next] = true
			todo.append(next)
	return found


func _check_client() -> void:
	var world := FellowshipValleyWorld.new({id = "fvl_99"})
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = Vector3(0, 20, 20)
	camera.current = true
	add_child(world)
	while not world.is_presentation_ready(): await get_tree().process_frame
	var viewer := VoxelViewer.new()
	viewer.view_distance = 36
	viewer.requires_collisions = false
	viewer.position = world.spawn_point
	add_child(viewer)
	var deadline := Time.get_ticks_msec() + 15000
	var meshed := false
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		var center := world.terrain.to_local(world.spawn_point)
		meshed = world.terrain.is_area_meshed(AABB(center - Vector3(24, 8, 24), Vector3(48, 16, 48)))
		if meshed: break
	check(meshed, "native voxel terrain streams around arrival")
	check(world.waygate != null and world.waygate.destination == "hall", "client creates travel waygate")
	var roots := true
	for i in 10:
		var root := world.plot_root(i)
		roots = roots and root != null and root.transform.is_equal_approx(FellowshipValleyWorld.plot_transform(i)) and root.get_child_count() == 0
	check(roots and world.plot_root(-1) == null and world.plot_root(10) == null, "ten empty client plot roots with local frames")
	check(world.terrain != null, "client terrain and dressing build headlessly")
	var nature: Node3D
	var life: Node3D
	for child in world.get_children():
		if child.has_method("is_stream_ready"): nature = child
		if child.has_method("configure_ambience"): life = child
	check(nature != null and nature.has_node("DistantMountains"), "single distant mountain mesh builds")
	check(life != null and life._ducks.size() == 4, "four existing voxel duck models populate the pond")
	if life != null:
		var ducks_wet := true
		for i in 600:
			life._process(1.0 / 30)
			for duck: Dictionary in life._ducks:
				var p: Vector3 = duck.node.position
				ducks_wet = ducks_wet and world.is_water(p)
		check(ducks_wet, "wandering ducks remain on pond water")
	viewer.free()
	world.free()
	camera.free()
	await get_tree().process_frame
