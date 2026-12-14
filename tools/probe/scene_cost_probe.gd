extends "res://scripts/main.gd"
## What each rendering feature and kind of object costs on the GPU in one
## place, standing still with the overhead camera (the Tavern by default;
## --world=realm for the Surface). Run it in an invisible display
## (tools: /home/hugo/godot/tmp/run_hidden.sh). Uses the player's own
## settings as the base; each phase changes one thing for PHASE_SECONDS.
## godot --path . res://tools/probe/scene_cost_probe.tscn -- [--world=realm] [--phases=base,dof+off]
const PHASE_SECONDS := 3.0
var _base := {}
var _hidden: Array[Node3D] = []


func _parse_args() -> void:
	super._parse_args()
	_args.erase("online")
	_args["shot"] = ""
	GameServer.debug_godmode = true


func _take_screenshot() -> void: pass


func _ready() -> void:
	super._ready()
	_run.call_deferred()


func _run() -> void:
	while not is_instance_valid(world) or _traveling or player.frozen:
		await get_tree().process_frame
	_base = AppSettings.graphics.duplicate()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	for i in 240: await get_tree().process_frame  # settle: streaming, shader compiles
	print("COST settings ", _base)
	var phases := [
		["base", {}, Callable()],
		["gi off", {gi = "off"}, Callable()],
		["volumetric off", {volumetric_fog = "off"}, Callable()],
		["dof off", {depth_of_field = "off"}, Callable()],
		["dof full", {depth_of_field = "on"}, Callable()],
		["view short", {view_distance = "short"}, Callable()],
		["ssao off", {ambient_occlusion = "off"}, Callable()],
		["glow off", {glow = "off"}, Callable()],
		["aa off", {antialiasing = "off"}, Callable()],
		["shadows off", {shadows = "off"}, Callable()],
		["particles off", {particles = "off"}, Callable()],
		["scale 67", {render_scale = 67}, Callable()],
		["low preset", GraphicsSettings.defaults("low"), Callable()],
		["base again", {}, Callable()],
		["no omni lights", {}, func(on: bool) -> void: _hide_kind("OmniLight3D", on)],
		["no gpu particles", {}, func(on: bool) -> void: _hide_kind("GPUParticles3D", on)],
		["no multimeshes", {}, func(on: bool) -> void: _hide_kind("MultiMeshInstance3D", on)],
		["no meshes", {}, func(on: bool) -> void: _hide_kind("MeshInstance3D", on)],
		["no voxel terrain", {}, func(on: bool) -> void: world.terrain.visible = not on],
		["no npcs", {}, func(on: bool) -> void: _hide_group_scripts(on)],
		# Surface flora: ground cover batches carry "flora_far"; the rest are trees.
		["no ground cover", {}, func(on: bool) -> void: _hide_multi(on, true)],
		["no trees", {}, func(on: bool) -> void: _hide_multi(on, false)],
		["no batch shadows", {}, func(on: bool) -> void: _batch_shadows(on)],
	]
	if _args.has("phases"):  # --phases=base,dof+off (a + stands for a space)
		var wanted: PackedStringArray = str(_args.phases).replace("+", " ").split(",")
		phases = phases.filter(func(p: Array) -> bool: return p[0] in wanted)
	for phase: Array in phases:
		var values := _base.duplicate()
		values.merge(phase[1], true)
		AppSettings.set_graphics(values)
		var toggle: Callable = phase[2]
		if toggle.is_valid(): toggle.call(true)
		for i in 30: await get_tree().process_frame
		var r := await _measure(PHASE_SECONDS)
		if toggle.is_valid(): toggle.call(false)
		print("COST %-18s fps %5.1f  gpu %5.1f ms  cpu-render %4.1f ms  process %5.1f ms  physics %5.1f ms  frame %5.1f ms  draws %5d  prims %6dk  objects %5d" % [phase[0],
			r.fps, r.gpu, r.cpu, r.process, r.physics, r.frame, r.draws, r.prims / 1000, r.objects])
	AppSettings.set_graphics(_base)
	get_tree().quit()


## Hides every node of a class inside the world (lights, particles, meshes).
func _hide_kind(cls: String, on: bool) -> void:
	if on:
		_hidden.clear()
		for n: Node in world.find_children("*", cls, true, false):
			var n3 := n as Node3D
			if n3.visible and not player.is_ancestor_of(n3):
				n3.visible = false
				_hidden.append(n3)
	else:
		for n3 in _hidden:
			if is_instance_valid(n3): n3.visible = true
		_hidden.clear()


## Ground cover (`cover`) or tree batches (the rest) of the Surface.
func _hide_multi(on: bool, cover: bool) -> void:
	if not on:
		_hide_kind("", false)
		return
	_hidden.clear()
	for n: Node in world.find_children("*", "MultiMeshInstance3D", true, false):
		var m := n as MultiMeshInstance3D
		if m.visible and m.has_meta("flora_far") == cover:
			m.visible = false
			_hidden.append(m)


var _shadowed: Array[GeometryInstance3D] = []


## Every batch (trees, bushes, rocks) stops casting shadows.
func _batch_shadows(on: bool) -> void:
	if on:
		for n: Node in world.find_children("*", "MultiMeshInstance3D", true, false):
			var m := n as MultiMeshInstance3D
			if m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_shadowed.append(m)
	else:
		for m in _shadowed:
			if is_instance_valid(m): m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_shadowed.clear()


## Townspeople and other characters (CharacterBody3D) in the world.
func _hide_group_scripts(on: bool) -> void:
	_hide_kind("CharacterBody3D", on)


func _measure(seconds: float) -> Dictionary:
	var vp := get_viewport().get_viewport_rid()
	var n := 0
	var gpu := 0.0
	var cpu := 0.0
	var draws := 0
	var prims := 0
	var objects := 0
	var process := 0.0
	var physics := 0.0
	var started := Time.get_ticks_usec()
	while Time.get_ticks_usec() - started < seconds * 1000000.0:
		await get_tree().process_frame
		n += 1
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		objects += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
		process += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var ms := (Time.get_ticks_usec() - started) / 1000.0
	n = maxi(n, 1)
	return {fps = n * 1000.0 / ms, frame = ms / n, gpu = gpu / n, cpu = cpu / n, draws = draws / n, prims = prims / n, objects = objects / n,
		process = process / n, physics = physics / n}
