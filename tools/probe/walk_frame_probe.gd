extends "res://tools/probe/stream_hitch_probe.gd"
## Like stream_hitch_probe, but splits every frame into its parts: the voxel
## terrain's own processing (VoxelTerrain::process: uniform blocks, viewers,
## meshing requests, applying meshes), the voxel engine's updater (finished
## worker results), physics (scripts + the Jolt step) and the rest of the frame
## (scripts, rendering). Prints the worst frames with their parts.
##   XDG_DATA_HOME=<dir> godot --headless --path . res://tools/probe/walk_frame_probe.tscn -- --seconds=25
## Headless never draws, so the renderer's per-frame update of changed instances
## never runs: changes pile up and the first instance freed (usually a terrain
## block's mesh, in "deferred mesh views") pays for seconds of them (~10 ms once,
## ~2.4 s into the walk). That frame is an artifact of headless runs.
## With a server (how the game is played), add --online=127.0.0.1:<port> --login=p2:12345.
class Mark extends Node:
	var stamps: Dictionary
	var key: String
	var physics := false
	func _process(_d: float) -> void:
		if not physics: stamps[key] = Time.get_ticks_usec()
	func _physics_process(_d: float) -> void:
		if physics:
			var now := Time.get_ticks_usec()
			if not stamps.has(key + "_first"): stamps[key + "_first"] = now
			stamps[key] = now
			# Each tick: when its scripts began and ended (the Jolt step follows them).
			if not stamps.has("ticks"): stamps["ticks"] = []
			if key == "phys_first": stamps.ticks.append([now, now])
			elif not stamps.ticks.is_empty(): stamps.ticks[-1][1] = now

var _stamps := {}
var _parts: Array = []
var _marked := false


func _parse_args() -> void:
	super._parse_args()
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--online="): _args["online"] = a.substr(9)


class Collector extends Node:
	var probe: Node
	func _process(_d: float) -> void: probe._collect()


func _mark(target: Node, priority: int, name_: String) -> void:
	target.process_priority = priority
	for side in 2:
		var m := Mark.new()
		m.stamps = _stamps
		m.key = "%s#%d" % [name_, side]
		m.process_priority = priority - 1 + side * 2
		get_tree().root.add_child(m)


func _ensure_marks() -> void:
	if _marked or not is_instance_valid(world) or world.terrain == null: return
	_marked = true
	_mark(world.terrain, 900000, "terrain")
	for ch in get_tree().root.get_children():
		if ch.get_class() == "VoxelEngineUpdater": _mark(ch, 910000, "updater")
	for p in [[-1000000, "proc_first"], [1000000, "proc_last"]]:
		var m := Mark.new()
		m.stamps = _stamps
		m.key = p[1]
		m.process_priority = p[0]
		get_tree().root.add_child(m)
	for p in [[-1000000, "phys_first"], [1000000, "phys_last"]]:
		var m := Mark.new()
		m.stamps = _stamps
		m.key = p[1]
		m.physics = true
		m.process_physics_priority = p[0]
		get_tree().root.add_child(m)


func _process(delta: float) -> void:
	super._process(delta)
	_ensure_marks()


func _span(key: String) -> float:
	return (int(_stamps.get(key + "#1", 0)) - int(_stamps.get(key + "#0", 0))) / 1000.0


var _collecting := false


## The voxel engine's deferred mesh frees last frame: [count, ms, slowest ms, still pending].
func _frees() -> Array:
	var tasks: Dictionary = VoxelEngine.get_stats().get("tasks", {})
	return [tasks.get("progressive_last_count", 0), tasks.get("progressive_last_usec", 0) / 1000.0,
		tasks.get("progressive_slowest_usec", 0) / 1000.0, tasks.get("progressive_pending", 0)]


## Runs first every frame: the previous frame's process parts are complete, and
## this frame's physics ticks (if any) have just run.
func _collect() -> void:
	var now := Time.get_ticks_usec()
	if _collecting and _stamps.has("proc_last"):
		var last := int(_stamps.proc_last)
		var phys := int(_stamps.get("phys_first_first", now))
		# Physics split: scripts (first to last _physics_process) and the step after
		# them (Jolt, up to the next tick or this frame's processing).
		var scripts := 0.0
		var step := 0.0
		var ticks: Array = _stamps.get("ticks", [])
		for i in ticks.size():
			scripts += (ticks[i][1] - ticks[i][0]) / 1000.0
			step += ((ticks[i + 1][0] if i + 1 < ticks.size() else now) - ticks[i][1]) / 1000.0
		var st: Dictionary = world.terrain.get_statistics() if is_instance_valid(world) and world.terrain else {}
		_parts.append({at = _parts.size(), terrain = _span("terrain"), updater = _span("updater"),
			detect = st.get("time_detect_required_blocks", 0) / 1000.0, request = st.get("time_request_blocks_to_load", 0) / 1000.0,
			meshing = st.get("time_request_blocks_to_update", 0) / 1000.0,
			data_box = st.get("time_data_box_changes", 0) / 1000.0, mesh_box = st.get("time_mesh_box_changes", 0) / 1000.0,
			uniform = st.get("time_uniform_blocks", 0) / 1000.0,
			frees = _frees(),
			deferred = [st.get("deferred_views_done", 0), st.get("deferred_views_pending", 0),
				st.get("deferred_slowest_usec", 0) / 1000.0, st.get("deferred_slowest_was_view", 0), st.get("deferred_flush_all", 0)],
			process = (last - int(_stamps.get("proc_first", last))) / 1000.0,
			physics = (now - phys) / 1000.0, render = (phys - last) / 1000.0,
			phys_scripts = scripts, phys_step = step, ticks = ticks.size()})
	_stamps.erase("phys_first_first")
	_stamps.erase("ticks")


func _run() -> void:
	var c := Collector.new()
	c.probe = self
	c.process_priority = -2000000
	get_tree().root.add_child.call_deferred(c)
	while not is_instance_valid(world) or _traveling or player.frozen or not (world is IslandWorld):
		await get_tree().process_frame
	_ensure_marks()
	for i in 120: await get_tree().process_frame
	_collecting = true
	await super._run()


func _report() -> void:
	super._report()
	if _parts.is_empty(): return
	var sums := {terrain = 0.0, updater = 0.0, process = 0.0, physics = 0.0, phys_scripts = 0.0, phys_step = 0.0, render = 0.0}
	var worst := sums.duplicate()
	for p: Dictionary in _parts:
		for k: String in sums:
			sums[k] += p[k]
			worst[k] = maxf(worst[k], p[k])
	var n := float(_parts.size())
	var free_ms: Array = _parts.map(func(p: Dictionary) -> float: return p.frees[1])
	free_ms.sort()
	var free_count := 0
	for p: Dictionary in _parts: free_count += int(p.frees[0])
	print("PARTS mesh frees: %d, per frame p99 %.2f ms, worst %.2f ms" % [free_count, free_ms[int(n * 0.99)], free_ms[-1]])
	var slowest_view := 0.0
	for p: Dictionary in _parts: slowest_view = maxf(slowest_view, p.deferred[2])
	print("PARTS deferred mesh views: slowest single one %.2f ms" % slowest_view)
	for k: String in sums:
		var vals: Array = _parts.map(func(p: Dictionary) -> float: return p[k])
		vals.sort()
		print("PARTS %-8s mean %6.2f ms  p99 %6.2f ms  worst %6.2f ms" % [k, sums[k] / n, vals[int(n * 0.99)], worst[k]])
	var slow := _parts.duplicate()
	slow.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.process + a.physics + a.render > b.process + b.physics + b.render)
	for p: Dictionary in slow.slice(0, 8):
		print("PARTS slow frame #%d: physics %5.1f (%d ticks: scripts %5.1f, step %5.1f)  process %5.1f (terrain %5.1f [viewers %4.1f (data %4.1f, mesh %4.1f), load requests %4.1f, mesh requests %4.1f, uniform %4.1f, rest %4.1f], updater %5.1f)  render+other %5.1f ms" % [
			p.at, p.physics, p.ticks, p.phys_scripts, p.phys_step, p.process, p.terrain, p.detect, p.data_box, p.mesh_box, p.request, p.meshing, p.uniform,
			p.terrain - p.detect - p.request - p.meshing - p.uniform, p.updater, p.render])
		var f: Array = p.get("frees", [])
		if not f.is_empty() and int(f[0]) > 0:
			print("PARTS   mesh frees: %d in %.2f ms, slowest %.2f ms, %d pending" % f)
		var d: Array = p.get("deferred", [])
		if not d.is_empty() and int(d[0]) > 0:
			print("PARTS   deferred mesh views: %d applied, %d still queued, slowest %.2f ms (%s), whole queue at once %d times" % [
				d[0], d[1], d[2], "view" if int(d[3]) == 1 else "unview", d[4]])

