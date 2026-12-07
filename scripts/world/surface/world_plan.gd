class_name WorldPlan
extends RefCounted
## The hand-made part of the Surface: realm/surface/plan.json, which you can
## edit in the Godot editor (tools/world_editor/world_editor.tscn) or by hand.
##   props     things placed by hand: {type, at [x, y, z], yaw, ground, params}
##             (ground: stand on the ground under `at`, else at its y)
##   landmarks moves of baked landmarks: {"temple": {at, yaw}, "tree": {at}}
##             applied at load, no rebake needed
##   towns     {name: [x, z]}: where a town or village stands; the baker
##             (tools/surface/bake_surface.py) puts it there on the next bake
## surface.json stays the baker's; this file is yours.

const PATH := "res://realm/surface/plan.json"
const TYPES := ["lantern", "lantern_cool", "fire_pole", "archway", "orb_pedestal", "stone_post", "obelisk", "cherry_tree", "bench"]


static func load_plan() -> Dictionary:
	if not FileAccess.file_exists(PATH): return {props = [], landmarks = {}, towns = {}}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var plan: Dictionary = parsed if parsed is Dictionary else {}
	for key in ["props", "landmarks", "towns"]:
		if not plan.has(key): plan[key] = [] if key == "props" else {}
	return plan


static func save_plan(plan: Dictionary) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(plan, "\t"))


## The baked mother_tree record with the plan's landmark moves applied.
static func mother_tree(data: Dictionary) -> Dictionary:
	var info: Dictionary = data.get("mother_tree", {}).duplicate(true)
	if info.is_empty(): return info
	var moves: Dictionary = load_plan().landmarks
	if moves.has("tree"):
		info.at = moves.tree.at
	if moves.has("temple") and info.has("temple"):
		info.temple.at = moves.temple.at
		info.temple.yaw = moves.temple.yaw
		if moves.temple.has("y"): info.temple.y = moves.temple.y
	return info


## Builds every placed prop (game: under the IslandWorld; editor: PlanProp nodes instead).
static func build(world: Object) -> Node3D:
	var root := Node3D.new()
	root.name = "PlannedProps"
	for p: Dictionary in load_plan().props:
		var at: Array = p.at
		var params: Dictionary = p.get("params", {}).duplicate()
		if str(p.get("type", "")) == "bench" and not params.has("seat"):
			params.seat = "bench:plan:%d:%d" % [roundi(float(at[0])), roundi(float(at[2]))]
		var node := make(str(p.get("type", "lantern")), params)
		if node == null: continue
		var y := float(at[1])
		if p.get("ground", true) and world != null:
			y = WorldProps.ground_under(world, float(at[0]), float(at[2]), 0.6)
		node.position = Vector3(float(at[0]), y, float(at[2]))
		node.rotation.y = float(p.get("yaw", 0.0))
		if p.has("scale"): node.scale = Vector3.ONE * float(p.scale)
		root.add_child(node)
	return root


## One prop of a type (TYPES).
static func make(type: String, params := {}) -> Node3D:
	match type:
		"lantern": return WorldProps.lantern_post(float(params.get("height", 4.2)), true)
		"lantern_cool": return WorldProps.lantern_post(float(params.get("height", 4.2)), false)
		"fire_pole": return WorldProps.fire_pole(str(params.get("palette", "fire")), float(params.get("height", 2.8)))
		"archway": return WorldProps.archway(float(params.get("span", 9.0)), float(params.get("height", 7.5)))
		"orb_pedestal": return WorldProps.orb_pedestal()
		"stone_post": return WorldProps.stone_post(float(params.get("height", 1.1)))
		"obelisk": return WorldProps.obelisk(float(params.get("height", 9.0)))
		"cherry_tree": return WorldProps.cherry_tree(float(params.get("size", 1.6)))
		"bench": return WorldProps.bench(float(params.get("width", 2.2)), str(params.get("seat", "")))
	return null
