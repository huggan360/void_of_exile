extends "res://scripts/main.gd"
## What each part of the Surface costs while walking, on the real GPU (run it
## in an invisible display: kwin_wayland --virtual). Vsync off, no fps cap.
## Every phase walks the real player for a few seconds with one thing changed
## from the player's settings and prints frame/GPU times and draw calls.
const PHASE_SECONDS := 8.0
var _base := {}
class Mark extends Node:
	var stamps: Dictionary
	var key: String
	var physics := false
	func _process(_d: float) -> void:
		if not physics: stamps[key] = Time.get_ticks_usec()
	func _physics_process(_d: float) -> void:
		if physics: stamps[key] = Time.get_ticks_usec(); stamps[key + "_n"] = int(stamps.get(key + "_n", 0)) + 1

var _stamps := {}
var _groups: Array = []  # [name, physics]


## Every processing node gets its group's own slot in the order, between two
## markers, so each group's time per frame can be read off.
func _slot_nodes() -> void:
	var by := {}
	var stack: Array[Node] = [get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children(): stack.append(ch)
		if n is Mark or n == self: continue
		var script: Script = n.get_script()
		var key := script.resource_path.get_file() if script and script.resource_path != "" else n.get_class()
		for physics: bool in [false, true]:
			if (n.is_physics_processing() if physics else n.is_processing()):
				var k := key + (" [physics]" if physics else "")
				if not by.has(k): by[k] = []
				by[k].append(n)
	var i := 0
	for k: String in by:
		var physics := k.ends_with("[physics]")
		var base := 2000 + i * 10
		i += 1
		for n: Node in by[k]:
			if physics: n.process_physics_priority = base
			else: n.process_priority = base
		for side in 2:
			var m := Mark.new()
			m.stamps = _stamps
			m.key = "%s#%d" % [k, side]
			m.physics = physics
			if physics: m.process_physics_priority = base - 1 + side * 2
			else: m.process_priority = base - 1 + side * 2
			get_tree().root.add_child(m)
		_groups.append(k)
var _physics_us := 0
var _added := 0
var _removed := 0
var _added_kinds := {}
var _start := Vector3.ZERO
var _yaw := 0.0


func _parse_args() -> void:
	super._parse_args()
	_args.erase("online")
	_args["shot"] = ""
	_args["world"] = "realm"
	GameServer.debug_godmode = true


func _take_screenshot() -> void: pass


func _ready() -> void:
	super._ready()
	_run.call_deferred()


func _run() -> void:
	while not is_instance_valid(world) or _traveling or player.frozen:
		await get_tree().process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_base = AppSettings.graphics.duplicate()
	# Frame markers: the first and last to process, a pair round the voxel
	# terrain, and the first and last in each physics tick.
	(world as IslandWorld).terrain.process_priority = 500
	for spec: Array in [["p0", -100000, false], ["t0", 499, false], ["t1", 501, false], ["p1", 100000, false], ["f0", -100000, true], ["f1", 100000, true]]:
		var m := Mark.new()
		m.stamps = _stamps
		m.key = spec[0]
		m.physics = spec[2]
		if m.physics: m.process_physics_priority = spec[1]
		else: m.process_priority = spec[1]
		get_tree().root.add_child.call_deferred(m)
	FrameTrace.enabled = true
	get_tree().node_added.connect(func(n: Node) -> void:
		_added += 1
		var k := n.get_class() + ("/" + n.get_parent().name if n.get_parent() else "")
		_added_kinds[k] = int(_added_kinds.get(k, 0)) + 1)
	get_tree().node_removed.connect(func(_n: Node) -> void: _removed += 1)
	print("GPU settings ", _base)
	var island := world as IslandWorld
	_start = player.global_position
	_yaw = player.camera_yaw
	await _walk(8.0, false)  # warm up: the whole route streams in once
	var phases := [
		["base", {}, Callable()],
		["gi off", {gi = "off"}, Callable()],
		["ssil off", {indirect_light = "off"}, Callable()],
		["ssao off", {ambient_occlusion = "off"}, Callable()],
		["volumetric off", {volumetric_fog = "off"}, Callable()],
		["dof off", {depth_of_field = "off"}, Callable()],
		["msaa off", {msaa = "off"}, Callable()],
		["shadows low", {shadows = "low"}, Callable()],
		["glow off", {glow = "off"}, Callable()],
		["view medium", {view_distance = "medium"}, Callable()],
		["no far terrain", {}, func(on: bool) -> void: island.far_terrain.visible = not on; island.mid_terrain.visible = not on],
		["no horizon", {}, func(on: bool) -> void: island.get_node("Horizon").visible = not on],
		["no plants", {}, func(on: bool) -> void: _plants(island, not on)],
		["medium preset", GraphicsSettings.defaults("medium"), Callable()],
		["low preset", GraphicsSettings.defaults("low"), Callable()],
		["base again", {}, Callable()],
		["lights low", {lights = "low"}, Callable()],
		["pause mid", {}, func(on: bool) -> void: _toggle_mid(island, on)],
		["pause forest", {}, func(on: bool) -> void: island.far_terrain.set_process(not on)],
		["pause chunks", {}, func(on: bool) -> void: island.debug_pause_chunks = on],
		["pause voxels", {}, func(on: bool) -> void: island.terrain.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT],
		["pause all", {}, func(on: bool) -> void:
			_toggle_mid(island, on)
			island.far_terrain.set_process(not on)
			island.debug_pause_chunks = on
			island.terrain.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT],
		["particles low", {particles = "low"}, Callable()],
		["view short", {view_distance = "short"}, Callable()],
		["shadows off", {shadows = "off"}, Callable()],
		# IslandWorld sets far_terrain.visible every frame: hide the forest itself.
		["no far forest", {}, func(on: bool) -> void: island.far_terrain._forest.visible = not on],
		["no voxel terrain", {}, func(on: bool) -> void: island.terrain.visible = not on],
		["no chunks", {}, func(on: bool) -> void: _chunk_roots(island, not on)],
		["no chunk meshes", {}, func(on: bool) -> void: _chunk_kind(island, not on, false)],
		["no chunk multimeshes", {}, func(on: bool) -> void: _chunk_kind(island, not on, true)],
	]
	if _args.has("phases"):
		var wanted: PackedStringArray = str(_args.phases).replace("+", " ").split(",")
		phases = phases.filter(func(p: Array) -> bool: return p[0] in wanted)
	if _args.has("triangles"):
		_triangle_census(island)
	if _args.has("census"):
		var counts := {}
		var stack: Array[Node] = [get_tree().root]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			for ch in n.get_children(): stack.append(ch)
			if not (n.is_processing() or n.is_physics_processing()): continue
			var script: Script = n.get_script()
			var key := (script.resource_path.get_file() if script and script.resource_path != "" else n.get_class()) + (" P" if n.is_physics_processing() else "") + (" p" if n.is_processing() else "")
			counts[key] = int(counts.get(key, 0)) + 1
		var keys := counts.keys()
		keys.sort_custom(func(a: String, b: String) -> bool: return counts[a] > counts[b])
		for k: String in keys.slice(0, 40): print("GPU census %-50s %d" % [k, counts[k]])
	_slot_nodes()
	for phase: Array in phases:
		var values := _base.duplicate()
		values.merge(phase[1], true)
		AppSettings.set_graphics(values)
		var toggle: Callable = phase[2]
		if toggle.is_valid(): toggle.call(true)
		# Every phase walks the same route from the same spot.
		player.global_position = _start
		player.velocity = Vector3.ZERO
		player.camera_yaw = _yaw
		for i in 90: await get_tree().process_frame
		FrameTrace.sections.clear()
		FrameTrace.slow.clear()
		var stats := await _walk(PHASE_SECONDS, true)
		var by := {}
		for s: Dictionary in FrameTrace.slow:
			var row: Array = by.get(s.section, [0, 0.0, 0.0])
			row[0] += 1
			row[1] += s.duration_us / 1000.0
			row[2] = maxf(row[2], s.duration_us / 1000.0)
			by[s.section] = row
		for name: String in by:
			print("GPU slow>2ms %-16s %-30s count %4d total %7.1f ms worst %5.1f ms" % [phase[0], name, by[name][0], by[name][1], by[name][2]])
		if toggle.is_valid(): toggle.call(false)
		print("GPU spikes %-16s %d frames over 25 ms; in them gpu %.1f ms, cpu-render %.1f ms, process %.1f ms, physics %.1f ms" % [phase[0], stats.spikes, stats.spike_gpu, stats.spike_cpu, stats.spike_process, stats.spike_physics])
		print("GPU phase %-16s fps %5.1f  frame median %5.1f p99 %5.1f worst %5.1f ms  gpu %5.1f ms  cpu-render %5.1f ms  draws %5d  prims %7dk  objects %5d  compiles %d" % [phase[0],
			stats.fps, stats.median, stats.p95, stats.worst, stats.gpu, stats.cpu, stats.draws, stats.prims / 1000, stats.objects, stats.compiles])
	AppSettings.set_graphics(_base)
	get_tree().quit()


var _mid: MidTerrain


func _toggle_mid(island: IslandWorld, on: bool) -> void:
	if on:
		_mid = island.mid_terrain
		island.mid_terrain = null
	elif _mid != null:
		island.mid_terrain = _mid


## Triangles held by each part of the world (visible meshes and batches; a
## batch counts every instance), so the biggest sources show. It is what is
## loaded, not what one frame draws (culling and distance ranges cut that).
func _triangle_census(island: IslandWorld) -> void:
	var parts := {}
	for child: Node in island.get_children():
		var key := child.name as String
		if child is Node3D and child.name.begins_with("Chunk_"): key = "chunks"
		var count := 0
		var batches := 0
		var stack: Array[Node] = [child]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is Node3D and not (n as Node3D).visible: continue
			stack.append_array(n.get_children())
			if n is MeshInstance3D and (n as MeshInstance3D).mesh:
				count += _mesh_triangles((n as MeshInstance3D).mesh)
			elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh and (n as MultiMeshInstance3D).multimesh.mesh:
				var mm := (n as MultiMeshInstance3D).multimesh
				var shown := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
				count += _mesh_triangles(mm.mesh) * shown
				batches += 1
		var row: Array = parts.get(key, [0, 0])
		parts[key] = [row[0] + count, row[1] + batches]
	var keys := parts.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return parts[a][0] > parts[b][0])
	for k: String in keys.slice(0, 20):
		print("GPU triangles %-28s %9d k  (%d batches)" % [k, parts[k][0] / 1000, parts[k][1]])


var _mesh_tris := {}  # Mesh -> its triangle count (batches share meshes)


func _mesh_triangles(mesh: Mesh) -> int:
	if _mesh_tris.has(mesh): return _mesh_tris[mesh]
	var t := 0
	for i in mesh.get_surface_count():
		if mesh is ArrayMesh:
			var indices := (mesh as ArrayMesh).surface_get_array_index_len(i)
			t += (indices if indices > 0 else (mesh as ArrayMesh).surface_get_array_len(i)) / 3
		else:  # primitive meshes (quads, boxes): read their arrays
			var arrays := mesh.surface_get_arrays(i)
			var index: Variant = arrays[Mesh.ARRAY_INDEX]
			t += (index.size() if index != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	_mesh_tris[mesh] = t
	return t


## Every streamed chunk's content (houses, props, trees, plants, water).
func _chunk_roots(island: IslandWorld, show: bool) -> void:
	for c: Vector2i in island._chunks:
		var root := island._chunks[c] as Node3D
		if is_instance_valid(root): root.visible = show


## Every MeshInstance3D (`multi` false: houses, props, tree trunks, water) or
## MultiMeshInstance3D (true: batched trees and plants) inside the chunks.
func _chunk_kind(island: IslandWorld, show: bool, multi: bool) -> void:
	for c: Vector2i in island._chunks:
		var root := island._chunks[c] as Node3D
		if not is_instance_valid(root): continue
		for n: Node in root.find_children("*", "MultiMeshInstance3D" if multi else "MeshInstance3D", true, false):
			(n as Node3D).visible = show


func _plants(island: IslandWorld, show: bool) -> void:
	for c: Vector2i in island._chunks:
		var root := island._chunks[c] as Node3D
		if not is_instance_valid(root): continue
		for child in root.get_children():
			if child is MultiMeshInstance3D: child.visible = show


func _walk(seconds: float, measure: bool) -> Dictionary:
	var times: Array = []
	var gpu := 0.0
	var cpu := 0.0
	var draws := 0
	var prims := 0
	var objects := 0
	var compiles0 := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW) \
		+ RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION)
	var started := Time.get_ticks_usec()
	var last := started
	var vp := get_viewport().get_viewport_rid()
	var spikes := 0
	var spike_gpu := 0.0
	var spike_cpu := 0.0
	var spike_process := 0.0
	var spike_physics := 0.0
	while Time.get_ticks_usec() - started < seconds * 1000000.0:
		# Round and round a wide circle, so ground keeps streaming in.
		player.camera_yaw += get_process_delta_time() * 0.25
		player.debug_input = Vector2(0, -1)
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		times.append(ms)
		last = now
		var g := RenderingServer.viewport_get_measured_render_time_gpu(vp)
		var c := RenderingServer.viewport_get_measured_render_time_cpu(vp)
		gpu += g
		cpu += c
		var proc_ms := (int(_stamps.get("p1", 0)) - int(_stamps.get("p0", 0))) / 1000.0
		var voxel_ms := (int(_stamps.get("t1", 0)) - int(_stamps.get("t0", 0))) / 1000.0
		var phys_ms := (int(_stamps.get("f1", 0)) - int(_stamps.get("f0", 0))) / 1000.0 * int(_stamps.get("f1_n", 1))
		_stamps["f1_n"] = 0
		if ms > 25.0 and measure:
			var spans: Array = []
			for k: String in _groups:
				var d := (int(_stamps.get(k + "#1", 0)) - int(_stamps.get(k + "#0", 0))) / 1000.0
				if d > 0.5: spans.append([k, d])
			spans.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
			print("GPU who %.1f ms: %s" % [ms, ", ".join(spans.slice(0, 6).map(func(r: Array) -> String: return "%s %.1f" % r))])
			print("GPU split %.1f ms: scripts+nodes %.1f (voxel terrain %.1f), physics ~%.1f, rest (render sync, waits) %.1f" % [ms, proc_ms, voxel_ms, phys_ms, ms - proc_ms - phys_ms])
			var kinds := _added_kinds.keys()
			kinds.sort_custom(func(a: String, b: String) -> bool: return _added_kinds[a] > _added_kinds[b])
			var top := PackedStringArray()
			for k: String in kinds.slice(0, 4): top.append("%s x%d" % [k, _added_kinds[k]])
			var vox: Dictionary = Engine.get_singleton("VoxelEngine").get_stats() if Engine.has_singleton("VoxelEngine") else {}
			print("GPU spike %.1f ms: process %.1f physics %.1f gpu %.1f; nodes +%d -%d [%s]; voxel %s" % [ms,
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
				g, _added, _removed, ", ".join(top), str(vox.get("tasks", {})).replace(" ", "")])
		_added = 0
		_removed = 0
		_added_kinds.clear()
		if ms > 25.0:
			spikes += 1
			spike_gpu += g
			spike_cpu += c
			spike_process += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			spike_physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		objects += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	player.debug_input = Vector2.ZERO
	if not measure: return {}
	var n := maxi(1, times.size())
	var sorted := times.duplicate()
	sorted.sort()
	var compiles := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW) \
		+ RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION) - compiles0
	return {fps = n / seconds, median = sorted[n / 2], p95 = sorted[int(n * 0.99)], worst = sorted[-1], gpu = gpu / n, cpu = cpu / n,
		draws = draws / n, prims = prims / n, objects = objects / n, compiles = compiles, spikes = spikes,
		spike_gpu = spike_gpu / maxi(1, spikes), spike_cpu = spike_cpu / maxi(1, spikes),
		spike_process = spike_process / maxi(1, spikes), spike_physics = spike_physics / maxi(1, spikes)}
