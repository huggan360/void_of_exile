extends Node3D

var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var atmosphere := Atmosphere.new()
	add_child(atmosphere)
	atmosphere.attach_particles(self)
	atmosphere.day_cycle = true
	DayNight.forced = 0.5
	atmosphere.snap_to(Biomes.get_biome(Biomes.WOODS))
	var sky := atmosphere.env.sky.sky_material
	var outside_top: Variant = sky.get_shader_parameter("top_color")
	var outside_haze: Variant = sky.get_shader_parameter("haze_color")
	var cave := MountainCavern.new().biome()
	check(cave.retain_day_sky and not cave.night_sky, "Cave retains the Surface sky")
	atmosphere.snap_to(cave)
	check(atmosphere.env.sky.sky_material == sky, "Entering the cave keeps the same sky material")
	check(is_zero_approx(float(sky.get_shader_parameter("night"))), "Entering the cave at noon does not make it night")
	check(sky.get_shader_parameter("top_color") == outside_top, "The cave does not recolour the visible outdoor sky")
	check(sky.get_shader_parameter("haze_color") == outside_haze, "Cave fog does not recolour the outdoor sky haze")
	check(is_zero_approx(atmosphere.sun.light_energy), "The outdoor sky does not turn on sunlight inside the cave")
	DayNight.forced = 0.0
	atmosphere.blend_to(cave, 0.3)
	check(float(sky.get_shader_parameter("night")) > 0.99, "The outdoor clock continues while underground")
	DayNight.forced = 0.5
	atmosphere.snap_to(Biomes.get_biome(Biomes.HALL))
	check(atmosphere.env.volumetric_fog_density <= 0.0002, "Tavern haze stays light")
	var forest := FarForest.new()
	add_child(forest)
	for i in 100:
		var node := Node3D.new()
		forest.add_child(node)
		forest._bands.append({node = node, center = Vector2.ZERO, begin = 1000.0, end = 2000.0})
	forest._update_bands()
	check(forest._band_cursor == 64 and not forest._bands[0].node.visible and forest._bands[99].node.visible, "Forest visibility has bounded work per frame")
	forest._update_bands()
	check(not forest._bands[99].node.visible, "Forest visibility eventually visits every batch")
	forest._bands[0].node.free()
	for i in 2: forest._update_bands()
	check(forest._bands.size() == 99, "Visibility sweep removes retired batches")
	forest.queue_free()
	var warmup := preload("res://scripts/effects/pipeline_warmup.gd").new()
	add_child(warmup)
	await warmup.prepare(func(_value: float) -> void: pass)
	await warmup.settle()
	if DisplayServer.get_name() != "headless":
		check(warmup._done and warmup._materials.size() > 50, "Spatial shader warmup finishes on a real renderer")
		var count: int = warmup._materials.size()
		await warmup.prepare(func(_value: float) -> void: pass)
		check(warmup._materials.size() == count, "Warmup only runs once per session")
		print("ARRIVAL warmed %d spatial shaders" % count)
	print("RENDER ARRIVAL: %d failures" % failures)
	warmup.queue_free()
	atmosphere.queue_free()
	for i in 3: await get_tree().process_frame
	get_tree().quit(1 if failures else 0)
