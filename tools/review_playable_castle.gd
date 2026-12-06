extends Node3D
func _ready() -> void:
	var world := load("res://scenes/castle/hollow_castle.tscn").instantiate() as CastleWorld
	world.realm_id = "castle_visual_review"
	add_child(world)
	world.enemy_director.set_process(false)
	world.encounter.set_physics_process(false)
	var atmosphere := Atmosphere.new()
	add_child(atmosphere)
	atmosphere.snap_to(world.biome_at(Vector3.ZERO))
	var camera := Camera3D.new()
	camera.far=600
	camera.current=true
	add_child(camera)
	var viewer := VoxelViewer.new()
	viewer.view_distance=448
	world.terrain.max_view_distance=448
	add_child(viewer)
	var shots := [{id="bridge",from=Vector3(24,22,93),look=Vector3(0,4,36)},
		{id="hall",from=Vector3(19,22,14),look=Vector3(0,0,-12)},
		{id="throne",from=Vector3(17,24,-33),look=Vector3(0,1,-65)},
		{id="camp",from=Vector3(-124,19,-119),look=CastleWoods.SPAWNS[0]}]
	for shot in shots:
		viewer.position=shot.look
		camera.position=shot.from
		camera.look_at(shot.look)
		await get_tree().create_timer(7).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/home/hugo/tmp/castle-remake-%s.png" % shot.id)
		print("[castle-review] ",shot.id)
	get_tree().quit()
