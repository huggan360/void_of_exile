extends Node3D
## The Hollow Castle's terrain streaming, headless: a viewer runs from a camp
## down the lane, over the bridge to the throne at `--speed` m/s with the same
## terrain settings as CastleWorld, and reports how often the ground under it
## had no collision yet and how far the voxel queues fell behind.
##   godot --headless --path . res://tools/probe/castle_stream_probe.tscn -- --speed=12 [--gd]
## --gd uses the GDScript CastleTerrain instead of the C++ generator.
var terrain: VoxelTerrain
var viewer: VoxelViewer
var collision_viewer: VoxelViewer

func _ready() -> void:
	var speed := 12.0
	var gd := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--speed="): speed = float(arg.get_slice("=", 1))
		if arg == "--gd": gd = true
	var map := CastleMap.new(3)
	var source := CastleTerrain.new(map)
	terrain = VoxelTerrain.new()
	terrain.generator = source if gd else source.terrain_generator()
	terrain.mesher = SurfaceBlocks.mesher()
	var f := CastleTerrain.FINE
	var lo := Vector3i(floori(CastleMap.MIN.x * f / 32.0) * 32, -128, floori(CastleMap.MIN.y * f / 32.0) * 32)
	var hi := Vector3i(ceili(CastleMap.MAX.x * f / 32.0) * 32, 96, ceili(CastleMap.MAX.y * f / 32.0) * 32)
	terrain.bounds = AABB(Vector3(lo), Vector3(hi - lo))
	terrain.scale = Vector3.ONE / f
	terrain.mesh_block_size = 32
	terrain.max_view_distance = 256
	var format := VoxelFormat.new()
	format.set_channel_depth(VoxelBuffer.CHANNEL_TYPE, VoxelBuffer.DEPTH_8_BIT)
	terrain.format = format
	add_child(terrain)
	viewer = VoxelViewer.new()
	viewer.view_distance = 256
	viewer.requires_collisions = false
	add_child(viewer)
	collision_viewer = VoxelViewer.new()
	collision_viewer.view_distance = 48
	collision_viewer.requires_visuals = false
	collision_viewer.requires_collisions = true
	viewer.add_child(collision_viewer)
	# The route: the first lane to the Crossing, the road, the bridge, the court, the throne.
	var route: Array[Vector3] = []
	for p in map.lanes[0]: route.append(Vector3(p.x, 0.5, p.y))
	for z in [60.0, 0.0, -40.0, -78.0, -125.0]: route.append(Vector3(0, 0.5, z))
	viewer.global_position = route[0]
	var started := Time.get_ticks_msec()
	for k in 10: await get_tree().physics_frame
	while _pending() > 0 and Time.get_ticks_msec() - started < 120000:
		await get_tree().physics_frame
	print("CASTLE %s: first area ready in %.1f s" % ["gdscript" if gd else "c++", (Time.get_ticks_msec() - started) / 1000.0])
	var ticks := 0
	var missing := 0
	var worst_queue := 0
	var i := 1
	var at := route[0]
	while i < route.size():
		await get_tree().physics_frame
		var step := speed / Engine.physics_ticks_per_second
		var to := route[i]
		if at.distance_to(to) <= step:
			at = to
			i += 1
		else:
			at = at.move_toward(to, step)
		viewer.global_position = at
		ticks += 1
		var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 3.0)
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty(): missing += 1
		worst_queue = maxi(worst_queue, _pending())
	print("CASTLE %s %.0f m/s: ground missing %.1f%% of %d ticks, worst voxel queue %d" % ["gdscript" if gd else "c++", speed, 100.0 * missing / maxi(1, ticks), ticks, worst_queue])
	get_tree().quit()

func _pending() -> int:
	var tasks: Dictionary = VoxelEngine.get_stats().get("tasks", {})
	var n := 0
	for k in tasks: n += int(tasks[k])
	return n
