extends Node3D
## Exercise partial mesh-block bounds, two viewers and repeated teleports.
func _ready() -> void: _run.call_deferred()
func _run() -> void:
	GameServer.set_physics_process(false)
	var world := GameWorld.new()
	add_child(world)
	var generator := VoxelGeneratorFlat.new()
	generator.channel = VoxelBuffer.CHANNEL_TYPE
	generator.type = Blocks.STONE
	generator.height = 0
	world._add_terrain(generator,AABB(Vector3(-48,-16,-48),Vector3(96,48,96)))
	world.terrain.mesh_block_size = 32
	var visual := VoxelViewer.new()
	visual.view_distance = 64
	visual.requires_collisions = false
	add_child(visual)
	var collision := VoxelViewer.new()
	collision.view_distance = 24
	collision.requires_visuals = false
	collision.requires_collisions = true
	visual.add_child(collision)
	for i in 12:
		visual.position = Vector3(32 if i%2 else -32,2,16 if i%3 else -32)
		await get_tree().create_timer(0.15).timeout
	visual.queue_free()
	await get_tree().create_timer(0.3).timeout
	world.queue_free()
	await get_tree().process_frame
	print("TERRAIN BOUNDARY STREAM: complete")
	get_tree().quit()
