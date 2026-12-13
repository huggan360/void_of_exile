extends Node
## Runs every EffectWarmup batch (as PipelineWarmup does on arrival) and
## reports how many there were; script errors show in the log. Headless runs
## the code paths, not the shader compiles:
##   godot --headless --path . res://tools/test_effect_warmup.tscn
func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		# With a GPU: the real arrival warmup, timed, with the compiles it caused.
		var warmup: Node = preload("res://scripts/effects/pipeline_warmup.gd").new()
		add_child(warmup)
		var t0 := Time.get_ticks_msec()
		await warmup.prepare(func(_p: float) -> void: pass)
		var compiles := 0
		for info in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
				RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
			compiles += RenderingServer.get_rendering_info(info)
		print("WARMUP gpu: %.1f s, %d pipeline compilations, %d materials kept" % [(Time.get_ticks_msec() - t0) / 1000.0, compiles, warmup._kept.size()])
		get_tree().quit()
		return
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(32, 32)
	add_child(viewport)
	var camera := Camera3D.new()
	camera.position.z = 3.0
	viewport.add_child(camera)
	var started := Time.get_ticks_msec()
	var batches := EffectWarmup.batches()
	var nodes := 0
	for b: Dictionary in batches:
		var stage := Node3D.new()
		viewport.add_child(stage)
		(b.run as Callable).call(stage)
		for k in 3: await get_tree().process_frame
		nodes += stage.find_children("*", "", true, false).size()
		stage.queue_free()
	await get_tree().process_frame
	print("WARMUP %d batches, %d nodes, %.1f s" % [batches.size(), nodes, (Time.get_ticks_msec() - started) / 1000.0])
	get_tree().quit()
