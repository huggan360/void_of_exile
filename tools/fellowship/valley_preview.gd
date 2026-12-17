extends Node3D
## Run with a renderer: valley_preview.tscn -- out.png x y z look_x look_y look_z
## This tool is provided for the user to run; development needs no window.
var world: FellowshipValleyWorld


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 7:
		push_error("Usage: valley_preview.tscn -- <out.png> <x> <y> <z> <look_x> <look_y> <look_z>")
		get_tree().quit(2)
		return
	if DisplayServer.get_name() == "headless":
		push_error("The still preview requires a rendering display. Run check_valley.tscn for headless validation.")
		get_tree().quit(2)
		return
	Engine.max_fps = 60
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = Vector3(float(args[1]), float(args[2]), float(args[3]))
	camera.look_at(Vector3(float(args[4]), float(args[5]), float(args[6])))
	camera.far = 900
	camera.fov = 65
	camera.current = true
	var atmosphere := Atmosphere.new()
	add_child(atmosphere)
	atmosphere.volumetric.anchor = camera
	world = FellowshipValleyWorld.new({id = "fvl_preview"})
	add_child(world)
	atmosphere.snap_to(world.biome_at(camera.position))
	# Cover the valley independently of the chosen camera, including overview
	# cameras outside the mountains. This also makes readiness deterministic.
	for x in [-80, 80]:
		for z in [-80, 80]:
			var viewer := VoxelViewer.new()
			viewer.view_distance = 240
			viewer.requires_collisions = false
			viewer.position = Vector3(x, 30, z)
			add_child(viewer)
	# The terrain's coordinates are voxels. Wait for the whole visible valley,
	# including high mountains, rather than a fixed screenshot delay.
	var deadline := Time.get_ticks_msec() + 120000
	var ready_frames := 0
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		var flora_ready := true
		for child in world.get_children():
			if child.has_method("is_stream_ready"): flora_ready = child.is_stream_ready()
		var meshed := world.terrain.is_area_meshed(AABB(Vector3(-688, -32, -688), Vector3(1376, 384, 1376)))
		if world.is_presentation_ready() and flora_ready and meshed:
			ready_frames += 1
			if ready_frames >= 8: break
	if ready_frames < 8:
		push_error("Valley preview timed out while waiting for terrain or scenery")
		get_tree().quit(1)
		return
	await RenderingServer.frame_post_draw
	var output := args[0]
	var error := get_viewport().get_texture().get_image().save_png(output)
	if error != OK: push_error("Could not save valley still: " + error_string(error))
	else: print("[valley-preview] Saved ", output)
	get_tree().quit(0 if error == OK else 1)
