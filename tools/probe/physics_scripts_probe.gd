extends "res://tools/probe/walk_frame_probe.gd"
## Like walk_frame_probe, but times the physics scripts by script: every node
## that runs _physics_process is ordered by its script (process_physics_priority)
## with a timing mark before and after each group. Reports each script's time per
## tick and the slowest ticks. The reordering is for measuring only.
##   XDG_DATA_HOME=<dir> godot --headless --path . res://tools/probe/physics_scripts_probe.tscn -- --seconds=25
class GroupMark extends Node:
	var probe: Node
	var key: String
	var end := false
	func _physics_process(_d: float) -> void:
		if end: probe._group_done(key)
		else: probe._group_start = Time.get_ticks_usec()

var _group_index := {}
var _group_start := 0
var _tick_parts := {}
var _totals := {}
var _counts := {}
var _worst_ticks: Array = []
var _regroup_in := 0


func _group_done(key: String) -> void:
	_tick_parts[key] = (Time.get_ticks_usec() - _group_start) / 1000.0


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not _collecting or _tick_parts.is_empty(): return
	var total := 0.0
	for k: String in _tick_parts:
		total += _tick_parts[k]
		_totals[k] = _totals.get(k, 0.0) + _tick_parts[k]
		_counts[k] = maxi(int(_counts.get(k, 0)), _nodes_of(k))
	_worst_ticks.append([total, _tick_parts.duplicate()])
	_tick_parts.clear()


var _node_counts := {}
func _nodes_of(key: String) -> int: return int(_node_counts.get(key, 0))


func _process(delta: float) -> void:
	super._process(delta)
	_regroup_in -= 1
	if _regroup_in > 0: return
	_regroup_in = 120  # streaming adds nodes: regroup every couple of seconds
	_node_counts.clear()
	for n: Node in get_tree().root.find_children("*", "", true, false):
		if not n.is_physics_processing() or n is GroupMark or n == self or n.get_class() == "Node" and n.get_script() == null: continue
		if n.get_script() != null and str(n.get_script().resource_path).begins_with("res://tools/"): continue
		var script: Script = n.get_script()
		var key: String = script.resource_path.get_file() if script and script.resource_path != "" else n.get_class()
		if not _group_index.has(key):
			var idx := _group_index.size()
			_group_index[key] = idx
			for side in 2:
				var m := GroupMark.new()
				m.probe = self
				m.key = key
				m.end = side == 1
				m.process_physics_priority = -500000 + idx * 4 + (1 if side == 1 else -1)
				get_tree().root.add_child(m)
		n.process_physics_priority = -500000 + int(_group_index[key]) * 4
		_node_counts[key] = int(_node_counts.get(key, 0)) + 1


func _report() -> void:
	super._report()
	var ticks := maxf(1.0, _worst_ticks.size())
	var rows: Array = []
	for k: String in _totals: rows.append([k, _totals[k] / ticks, _counts.get(k, 0)])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	for r: Array in rows.slice(0, 15):
		print("PHYS script %-34s mean %6.3f ms/tick  nodes %d" % r)
	_worst_ticks.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for t: Array in _worst_ticks.slice(0, 6):
		var parts: Array = []
		for k: String in t[1]:
			if t[1][k] >= 0.5: parts.append("%s %.1f" % [k, t[1][k]])
		print("PHYS slow tick %.1f ms: %s" % [t[0], ", ".join(parts)])
