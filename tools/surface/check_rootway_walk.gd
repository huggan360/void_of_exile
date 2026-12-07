extends Node3D
## Walk the actual Player over all suspended routes and test the hub's rails.

var world: IslandWorld
var actor: Player
var failed := false

func _ready() -> void:
	Engine.max_fps = 0
	Engine.physics_ticks_per_second = 120
	WorldServer.save_dir = "user://cavern_walk_check/"
	world = IslandWorld.new({id = "cavern_walk_check", seed = WorldServer.MAP_SEED, destroyed = [], spawn_seed = 90817})
	world.server_build = true
	add_child(world)
	world.enemy_director.process_mode = Node.PROCESS_MODE_DISABLED
	actor = Player.new()
	actor.stats = PlayerStats.new()
	actor.stats.reset()
	add_child(actor)
	actor.set_physics_process(false)
	actor.set_process(false)
	actor.terrain_viewer.requires_visuals = false
	actor.terrain = world.terrain
	actor.ground_height = func(x: float, z: float) -> float: return world.walking_height(Vector3(x, actor.position.y, z))
	var cave := world.generator.mountain_cavern
	if cave == null:
		push_error("Cavern is missing")
		get_tree().quit(1)
		return
	for route_index in (0 if "--stairs-only" in OS.get_cmdline_user_args() else cave.routes.size()):
		if "--route=1" in OS.get_cmdline_user_args() and route_index != 1: continue
		var route: Array = cave.routes[route_index]
		actor.position = route[0] + Vector3.UP * 0.1
		actor.velocity = Vector3.ZERO
		await _wait_for_floor()
		var reached := 0
		for target: Vector3 in route.slice(1):
			var arrived := false
			for i in 180:
				world.update_streaming(actor.position)
				await get_tree().physics_frame
				actor._fall_guard()
				var offset := Vector3(target.x - actor.position.x, 0, target.z - actor.position.z)
				if offset.length() < 0.3:
					arrived = true
					break
				actor.velocity = offset.normalized() * 18.0 + Vector3.DOWN * 2.0
				actor._move_ground(1.0 / 120.0)
			if not arrived or actor.position.y < MountainCavern.WATER:
				push_error("Bridge blocked or unsafe at %s (target %s)" % [actor.position, target])
				for k in actor.get_slide_collision_count():
					var hit := actor.get_slide_collision(k)
					print("CAVERN CONTACT ", hit.get_collider(), " at ", hit.get_position(), " normal ", hit.get_normal())
				var probe := Vector2i(floori(actor.position.x), floori(actor.position.z + 0.9))
				print("CAVERN COLUMN ", probe, " ", world.generator._detail(probe.x, probe.y))
				print("CAVERN SHAPE floor ", cave.floor_at(Vector2(probe) + Vector2.ONE * 0.5), " ceiling ", cave.ceiling_at(Vector2(probe) + Vector2.ONE * 0.5), " inside ", cave.inside(Vector2(probe) + Vector2.ONE * 0.5))
				var buffer := VoxelBuffer.new()
				buffer.create(16, 16, 16)
				var origin := Vector3i(probe.x * 4 & ~15, 176, probe.y * 4 & ~15)
				world.generator._generate_block(buffer, origin, 0)
				var fast := VoxelBuffer.new()
				fast.create(16, 16, 16)
				world.generator.terrain_generator().generate_block(fast, Vector3(origin), 0)
				print("CAVERN VOXEL script/native ", buffer.get_voxel(probe.x * 4 - origin.x, 12, probe.y * 4 - origin.z, VoxelBuffer.CHANNEL_TYPE), "/", fast.get_voxel(probe.x * 4 - origin.x, 12, probe.y * 4 - origin.z, VoxelBuffer.CHANNEL_TYPE))
				failed = true
				break
			reached += 1
		print("CAVERN WALK %d/%d waypoints, ended %s" % [reached, route.size() - 1, actor.position])
		if failed: break
	# The deck is a real platform, and its guards stop walking into the lake.
	actor.position = Vector3(0, MountainCavern.DECK + 0.1, 0)
	actor.velocity = Vector3.ZERO
	await _wait_for_floor()
	for i in 300:
		await get_tree().physics_frame
		actor._fall_guard()
		actor.velocity = Vector3(-18, -2, 0)
		actor._move_ground(1.0 / 120.0)
	if absf(actor.position.x) > 18.0 or actor.position.y < MountainCavern.DECK - 0.5:
		failed = true
		push_error("Hub guardrail allowed a fall: %s" % actor.position)
	print("CAVERN RAIL position=", actor.position)
	if "--stairs-only" in OS.get_cmdline_user_args():
		for stair: Dictionary in world.generator.map.data.stairways:
			var points: Array = stair.points
			actor.position = Vector3(float(points[0][0]), world.ground_height(float(points[0][0]), float(points[0][1])) + 0.1, float(points[0][1]))
			actor.velocity = Vector3.ZERO
			await _wait_for_floor()
			var reached := 0
			for raw: Array in points.slice(1):
				var target := Vector3(float(raw[0]), 0, float(raw[1]))
				var arrived := false
				for i in 180:
					world.update_streaming(actor.position)
					await get_tree().physics_frame
					actor._fall_guard()
					var offset := Vector3(target.x - actor.position.x, 0, target.z - actor.position.z)
					if offset.length() < 0.3:
						arrived = true
						break
					actor.velocity = offset.normalized() * 18.0 + Vector3.DOWN * 2.0
					actor._move_ground(1.0 / 120.0)
				if not arrived:
					failed = true
					push_error("Stone stair blocked at %s target %s" % [actor.position, target])
					break
				reached += 1
			print("STONE STAIR ", stair.angle, " ", reached, "/", points.size() - 1)

	print("CAVERN WALK ", "FAIL" if failed else "PASS")
	world.queue_free()
	actor.queue_free()
	for i in 5: await get_tree().process_frame
	get_tree().quit(1 if failed else 0)

func _wait_for_floor() -> void:
	for i in 1800:
		world.update_streaming(actor.position)
		await get_tree().physics_frame
		var ray := PhysicsRayQueryParameters3D.create(actor.position + Vector3.UP, actor.position + Vector3.DOWN * 2.0, Player.TERRAIN_LAYER)
		if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): return
	failed = true
	push_error("Cavern collision failed to stream at %s" % actor.position)
