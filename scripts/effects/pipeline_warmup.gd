extends Node
## Precompile the game's shaders while the arrival screen is up.
## Rendering representative meshes also requests their specialized pipelines;
## loading Shader resources alone does not compile their draw pipelines.
## Three passes, all in a hidden 32 x 32 viewport with a shadow-casting sun
## (so shadow-pass pipelines compile too):
##   1. every spatial and particle shader in the project (res://shaders, the
##      Binbun packs, props, creatures), on a mesh and a MultiMesh;
##   2. the falling leaves (a ParticleProcessMaterial);
##   3. every combat and magic effect (EffectWarmup): spells, shields, shots,
##      enemy bullets, fire, explosions, Binbun bursts. Their materials are
##      kept for the session: generated shaders (ParticleProcessMaterial,
##      StandardMaterial3D) are freed with their last material.
## Effect sounds are muted meanwhile (GameAudio.effects_muted).
##
## It runs at launch, before the menu (LaunchIntro shows "Shaders N of
## total" under the logo, from `progressed`), with vsync off between its
## frames. Paths that skip the menu run it on arrival instead. If an arrival
## ever finds a run under way, it waits only on the first run of this game
## version on this GPU (MARKER); otherwise the disk caches make the rest
## cheap and the remaining effect batches are skipped.
signal finished
## Shaders and effects prepared so far, of `total` (the launch loading bar).
signal progressed(done: int, total: int)
var done_count := 0
var total_count := 0
const MARKER := "user://shader_warmup.cfg"
var _done := false
var _running := false
var _stop_effects := false  # arrived during a background run: skip the remaining effect batches
var _progress: Callable = func(_p: float) -> void: pass
var _materials: Array[ShaderMaterial] = []
var _requested := {}
var _kept: Array[Resource] = []


## Arrival: warms (or finishes warming) behind the loading screen, showing
## `progress`; returns early when a background run is under way and the disk
## caches are already warm for this version.
func prepare(progress: Callable) -> void:
	if _done or DisplayServer.get_name() == "headless": return
	var quiet := func(_p: float) -> void: pass
	if _running:
		if _warmed_before():
			# Its effects would play into the game's sound (GameAudio.effects_muted).
			_stop_effects = true
			return
		_progress = progress
		await finished
		_progress = quiet
		return
	_progress = progress
	await _run()
	_progress = quiet


func _marker_key() -> String:
	return "%s|%s|%s|%s|%s" % [Engine.get_version_info().string, Net.VERSION,
		RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version(), _build_stamp()]


## A new export or engine build has new pipelines to compile even when the game
## version is the same: its pack's (else the executable's) modification time.
## Without it an update's first arrival skipped waiting and the warm-up ran
## behind the game (8 fps for over a minute).
static func _build_stamp() -> int:
	var exe := OS.get_executable_path()
	var pck := exe.get_basename() + ".pck"
	var stamp := FileAccess.get_modified_time(exe)
	if OS.has_feature("template") and FileAccess.file_exists(pck):
		stamp = maxi(stamp, FileAccess.get_modified_time(pck))
	return stamp


func _warmed_before() -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(MARKER) == OK and str(cfg.get_value("warmup", "key", "")) == _marker_key()


func _run() -> void:
	_running = true
	await _warm_all()
	_running = false
	_done = true
	var cfg := ConfigFile.new()
	cfg.set_value("warmup", "key", _marker_key())
	cfg.save(MARKER)
	finished.emit()

## Start loading and compiling every shader file on worker threads, so the
## warm-up loop below only collects them and the main thread stays free for
## the loading screen. Safe to call more than once.
func preload_shaders() -> void:
	if _done or DisplayServer.get_name() == "headless": return
	var paths: Array[String] = []
	_find_shaders("res://", paths)
	for path in paths:
		if _requested.has(path): continue
		if ResourceLoader.load_threaded_request(path, "Shader", true) == OK: _requested[path] = true


func _shader(path: String) -> Shader:
	if _requested.has(path): return ResourceLoader.load_threaded_get(path) as Shader
	return load(path) as Shader


## Wait (rendering frames) until a worker has finished this shader file:
## load_threaded_get would otherwise block the loading screen on it.
func _await_shader(path: String) -> void:
	while _requested.has(path) and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame

const SKIP_DIRS := ["res://.godot", "res://tools", "res://addons", "res://engine", "res://release", "res://perf_logs"]


func _warm_all() -> void:
	# Frames here only carry compiles: don't wait for the display between them.
	var vsync := DisplayServer.window_get_vsync_mode()
	var max_fps := Engine.max_fps
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var viewport := SubViewport.new()
	viewport.size = Vector2i(32, 32)
	viewport.own_world_3d = true
	viewport.msaa_3d = get_viewport().msaa_3d
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var camera := Camera3D.new()
	camera.position.z = 3.0
	viewport.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-50, 30, 0)
	viewport.add_child(sun)
	var lamp := OmniLight3D.new()
	lamp.shadow_enabled = true
	lamp.position = Vector3(0, 2, 1)
	viewport.add_child(lamp)
	preload_shaders()
	var paths: Array[String] = []
	_find_shaders("res://", paths)
	var batches := EffectWarmup.batches()
	done_count = 0
	total_count = paths.size() + 1
	for b: Dictionary in batches: total_count += int(b.count)
	progressed.emit(0, total_count)
	var mesh := BoxMesh.new()
	var quad := QuadMesh.new()
	var batch := Node3D.new()
	viewport.add_child(batch)
	for i in paths.size():
		await _await_shader(paths[i])
		var shader := _shader(paths[i])
		if shader == null: continue
		var mode := shader.get_mode()
		if mode != Shader.MODE_SPATIAL and mode != Shader.MODE_PARTICLES: continue
		var material := ShaderMaterial.new()
		material.shader = shader
		_materials.append(material)  # retain compiled resources for this session
		if mode == Shader.MODE_PARTICLES:
			var particles := GPUParticles3D.new()
			particles.process_material = material
			particles.draw_pass_1 = quad
			particles.amount = 4
			batch.add_child(particles)
		else:
			var instance := MeshInstance3D.new()
			instance.mesh = mesh
			instance.material_override = material
			batch.add_child(instance)
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = mesh
			multi.instance_count = 1
			multi.set_instance_transform(0, Transform3D.IDENTITY)
			var instances := MultiMeshInstance3D.new()
			instances.multimesh = multi
			instances.material_override = material
			batch.add_child(instances)
		# One shader's variants per frame: the loading screen keeps moving
		# between compiles instead of stalling on a batch.
		await RenderingServer.frame_post_draw
		done_count = i + 1
		progressed.emit(done_count, total_count)
		batch.queue_free()
		batch = Node3D.new()
		viewport.add_child(batch)
		_progress.call(0.9 + 0.03 * float(i + 1) / paths.size())
	batch.queue_free()
	# Particle effects build their process shader on first sight (the first
	# shedding tree a walk reached stalled ~100 ms): the falling leaves.
	var leaves := Node3D.new()
	viewport.add_child(leaves)
	SurfaceFlora._falling_leaves(leaves, [{prefab = "surface/maple", pos = Vector3(0, -2, 0), scale = 1.0}])
	for node in leaves.get_children():
		if node is GPUParticles3D: (node as GPUParticles3D).visibility_range_end = 0.0
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_keep_materials(leaves)
	leaves.queue_free()
	done_count = paths.size() + 1
	progressed.emit(done_count, total_count)
	await _warm_effects(viewport, batches)
	viewport.queue_free()
	DisplayServer.window_set_vsync_mode(vsync)
	Engine.max_fps = max_fps
	progressed.emit(total_count, total_count)


## Every combat and magic effect, a batch at a time (EffectWarmup).
func _warm_effects(viewport: SubViewport, batches: Array[Dictionary]) -> void:
	GameAudio.effects_muted = true
	for i in batches.size():
		if _stop_effects: break
		var stage := Node3D.new()
		viewport.add_child(stage)
		(batches[i].run as Callable).call(stage)
		# Particles compile when they first process, meshes when first drawn.
		for k in 2: await RenderingServer.frame_post_draw
		_keep_materials(stage)
		stage.queue_free()
		done_count += int(batches[i].count)
		progressed.emit(done_count, total_count)
		_progress.call(0.93 + 0.05 * float(i + 1) / batches.size())
	await RenderingServer.frame_post_draw
	GameAudio.effects_muted = false


func _keep_materials(root: Node) -> void:
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		var g := node as GeometryInstance3D
		if g.material_override: _kept.append(g.material_override)
		if g.material_overlay: _kept.append(g.material_overlay)
		var meshes: Array[Mesh] = []
		if g is MeshInstance3D and (g as MeshInstance3D).mesh: meshes.append((g as MeshInstance3D).mesh)
		if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh and (g as MultiMeshInstance3D).multimesh.mesh:
			meshes.append((g as MultiMeshInstance3D).multimesh.mesh)
		if g is GPUParticles3D:
			var p := g as GPUParticles3D
			if p.process_material: _kept.append(p.process_material)
			for pass_index in p.draw_passes:
				var pass_mesh := p.get_draw_pass_mesh(pass_index)
				if pass_mesh: meshes.append(pass_mesh)
		for m in meshes:
			for s in m.get_surface_count():
				var surface_material := m.surface_get_material(s)
				if surface_material: _kept.append(surface_material)


func _find_shaders(dir: String, out: Array[String]) -> void:
	for entry in ResourceLoader.list_directory(dir):
		if entry.ends_with("/"):
			var sub := dir.path_join(entry.trim_suffix("/"))
			if not sub in SKIP_DIRS: _find_shaders(sub, out)
		elif entry.ends_with(".gdshader"):
			out.append(dir.path_join(entry))


## Give the arriving world real rendered frames, waiting for compilation
## activity to quiet down rather than revealing after an arbitrary 150 ms.
func settle() -> void:
	if DisplayServer.get_name() == "headless": return
	var previous := -1
	var quiet := 0
	var started := Time.get_ticks_msec()
	while quiet < 8 and Time.get_ticks_msec() - started < 2000:
		await RenderingServer.frame_post_draw
		var count := 0
		for info in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
			count += RenderingServer.get_rendering_info(info)
		quiet = quiet + 1 if count == previous else 0
		previous = count
