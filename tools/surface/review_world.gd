extends Node3D
## Free-camera captures of the actual Surface, with no HUD or player model.
## --shots=<folder> [--at=x,y,z --look=x,y,z --fov=65 --time=0.78]
## Coordinates and frame timing are saved beside the PNG for repeatable edits.

var world: IslandWorld
var camera := Camera3D.new()
var viewer := VoxelViewer.new()
var atmosphere := Atmosphere.new()
var _at := Vector3.ZERO


func _ready() -> void:
	Engine.max_fps = 60
	var args := {}
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else ""
	if args.has("benchmark"):
		Engine.max_fps = 0
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var folder: String = args.get("shots", "/home/hugo/tmp/world-review")
	DirAccess.make_dir_recursive_absolute(folder)
	get_window().size = Vector2i(1920, 1080)
	WorldServer.save_dir = "user://world_camera_review/"
	world = IslandWorld.new({id = "camera_review", seed = WorldServer.MAP_SEED, destroyed = [], spawn_seed = 90817})
	add_child(world)
	world.enemy_director.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(atmosphere)
	atmosphere.day_cycle = true
	atmosphere.fog_of_war_hidden = true
	DayNight.forced = float(args.get("time", 0.79))
	atmosphere.snap_to(Biomes.get_biome(Biomes.WOODS))
	camera.fov = float(args.get("fov", 66.0))
	camera.far = 60000.0
	add_child(camera)
	camera.make_current()
	atmosphere.attach_particles(camera)
	if args.has("play"): set_meta("interactive_camera", true)
	viewer.view_distance = 128
	viewer.requires_collisions = false
	add_child(viewer)
	_at = _vector(args.get("at", "450,100,650"))
	if not args.has("at"): _at.y = world.ground_height(_at.x, _at.z) + 8.0
	camera.position = _at
	atmosphere.snap_to(world.biome_at(_at))
	var target := _vector(args.get("look", "0,175,0"))
	camera.look_at(target)
	viewer.position = _at
	var started := Time.get_ticks_msec()
	var worst := 0.0
	var recent_frames: Array[float] = []
	var last := Time.get_ticks_usec()
	while Time.get_ticks_msec() - started < int(float(args.get("wait", 38.0)) * 1000):
		world.update_streaming(_at)
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		recent_frames.append((now - last) / 1000.0)
		if recent_frames.size() > 120: recent_frames.pop_front()
		if (now - started * 1000) / 5000000 != (last - started * 1000) / 5000000:
			print("WORLD WAIT %.0f s, frame %.1f ms, middle %d pending %d" % [(now / 1000 - started) / 1000.0, (now - last) / 1000.0, world.mid_terrain._tiles.size(), world.mid_terrain._pending.size()])
		last = now
	if args.has("benchmark"):
		var metrics := await _benchmark()
		var measurements := FileAccess.open(folder.path_join("benchmark.json"), FileAccess.WRITE)
		measurements.store_string(JSON.stringify(metrics, "\t"))
	print("WORLD shot: waiting for a drawn frame")
	await RenderingServer.frame_post_draw
	print("WORLD shot: saving")
	var filename: String = args.get("name", "concept-view")
	get_viewport().get_texture().get_image().save_png(folder.path_join(filename + ".png"))
	var record := {camera = [_at.x, _at.y, _at.z], look = [target.x, target.y, target.z], fov = camera.fov,
		time = DayNight.forced, middle_tiles = world.mid_terrain._tiles.size(), pending_tiles = world.mid_terrain._pending.size(),
		forest_tiles = world.far_terrain._forest._tiles.size(), pending_forests = world.far_terrain._forest._pending.size(),
		average_frame_ms = recent_frames.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / recent_frames.size(), worst_loading_frame_ms = worst}
	var file := FileAccess.open(folder.path_join(filename + ".json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(record, "\t"))
	print("WORLD CAMERA ", record)
	if args.has("play"): return
	world.queue_free()
	for i in 5: await get_tree().process_frame
	get_tree().quit()


func _process(delta: float) -> void:
	if not has_meta("interactive_camera") or world == null: return
	var direction := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): direction.z -= 1.0
	if Input.is_physical_key_pressed(KEY_S): direction.z += 1.0
	if Input.is_physical_key_pressed(KEY_A): direction.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D): direction.x += 1.0
	if Input.is_physical_key_pressed(KEY_Q): direction.y -= 1.0
	if Input.is_physical_key_pressed(KEY_E): direction.y += 1.0
	var speed := 60.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 12.0
	camera.position += camera.basis * direction * delta * speed
	_at = camera.position
	viewer.position = _at
	world.update_streaming(_at)


func _unhandled_input(event: InputEvent) -> void:
	if not has_meta("interactive_camera"): return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera.rotation.y -= event.relative.x * 0.002
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * 0.002, -1.5, 1.5)


func _vector(text: String) -> Vector3:
	var xyz := text.split_floats(",")
	return Vector3(xyz[0], xyz[1], xyz[2])


func _benchmark() -> Dictionary:
	var result := {}
	for phase in ["all", "no_forest", "no_middle"]:
		world.far_terrain._forest.visible = phase != "no_forest"
		world.mid_terrain.visible = phase != "no_middle"
		for i in 12: await get_tree().process_frame
		var times: Array[float] = []
		var gpu := 0.0
		var last := Time.get_ticks_usec()
		for i in 180:
			world.update_streaming(_at)
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			times.append((now - last) / 1000.0)
			last = now
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		times.sort()
		result[phase] = {median_frame_ms = times[times.size() / 2], average_gpu_ms = gpu / times.size()}
		print("WORLD BENCH ", phase, " ", result[phase])
	world.far_terrain._forest.visible = true
	world.mid_terrain.visible = true
	for i in 12: await get_tree().process_frame
	return result
