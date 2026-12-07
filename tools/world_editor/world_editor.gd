@tool
extends Node3D
## The world editor: open tools/world_editor/world_editor.tscn in the Godot
## editor to see and change the Surface.
##
##   Load world   builds it here: the whole map far away (FarTerrain), the real
##                voxel terrain streaming round the "Viewer" node (it follows the
##                editor camera while "Follow camera" is on), the Mother Tree,
##                its temple and road, and everything in realm/surface/plan.json.
##   Props        each hand-placed thing is a PlanProp under "Props": move and
##                turn it with the gizmos, set its kind and settings in the
##                Inspector, duplicate it (Ctrl+D) or delete it.
##   Add prop     puts a new one (of "New prop kind") where the Viewer is.
##   Landmarks    move or turn the "Temple" and "Tree" markers to move those.
##   Towns        move a town's marker to put the town there (needs a rebake).
##   Save plan    writes props, landmark moves and town moves to plan.json
##                (props and landmarks show in the game at once).
##   Rebake       runs tools/surface/bake_surface.py in a terminal (about 8 min);
##                Load world again when it is done.
## Nothing here is saved into this scene: plan.json is the world's file.

@export_tool_button("Load world", "Reload") var load_button := load_world
@export_tool_button("Save plan", "Save") var save_button := save_plan
@export_tool_button("Add prop at the Viewer", "Add") var add_button := add_prop
@export_tool_button("Rebake the terrain (about 8 min)", "Bake") var bake_button := rebake
@export_enum("lantern", "lantern_cool", "fire_pole", "archway", "orb_pedestal", "stone_post", "obelisk", "cherry_tree", "bench")
var new_prop_kind := "lantern"
## The terrain streams round the editor camera (off: round the Viewer node where you leave it).
@export var follow_camera := true
## Metres of real voxel terrain round the viewer.
@export var terrain_distance := 160

var generator: IslandGenerator
var _viewer: VoxelViewer
var _built: Node3D
var _plan := {}


## The stand-in for the game's world that the builders use (ground, map).
class EditorWorld:
	extends RefCounted
	var generator: IslandGenerator

	func ground_height(x: float, z: float) -> float:
		return generator.ground_y(x, z)


func _ready() -> void:
	if Engine.is_editor_hint() and get_node_or_null("Built") == null:
		load_world.call_deferred()


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint() or not follow_camera or _viewer == null: return
	var cam := EditorInterface.get_editor_viewport_3d(0).get_camera_3d()
	if cam != null: _viewer.global_position = cam.global_position


func load_world() -> void:
	for child in get_children(): child.queue_free()
	await get_tree().process_frame
	_plan = WorldPlan.load_plan()
	generator = IslandGenerator.new(preload("res://scripts/server/world_server.gd").MAP_SEED)
	var stand_in := EditorWorld.new()
	stand_in.generator = generator
	_built = Node3D.new()
	_built.name = "Built"
	add_child(_built)
	# The whole world far away, and real voxels near the viewer.
	var far := FarTerrain.build(stand_in)
	_built.add_child(far)
	far.set_near_radius(float(terrain_distance))
	var terrain := VoxelTerrain.new()
	terrain.name = "Terrain"
	terrain.generator = generator.terrain_generator()
	terrain.mesher = SurfaceBlocks.mesher()
	terrain.material_override = SurfaceBlocks.material()
	terrain.scale = Vector3.ONE / IslandGenerator.FINE
	terrain.mesh_block_size = 32
	terrain.max_view_distance = terrain_distance * IslandGenerator.FINE
	var r := SurfaceMap.HALF * IslandGenerator.FINE
	terrain.bounds = AABB(Vector3(-r, -32, -r), Vector3(r * 2, (IslandGenerator.MAX_HEIGHT + 8) * IslandGenerator.FINE, r * 2))
	var format := VoxelFormat.new()
	format.set_channel_depth(VoxelBuffer.CHANNEL_TYPE, VoxelBuffer.DEPTH_8_BIT)
	terrain.format = format
	_built.add_child(terrain)
	_viewer = VoxelViewer.new()
	_viewer.name = "Viewer"
	_viewer.view_distance = terrain_distance
	_viewer.enabled_in_editor = true
	_viewer.position = Vector3(0, 200, 120)
	add_child(_viewer)
	_viewer.owner = owner if owner else self
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	_built.add_child(sun)
	# The Mother Tree, its temple and road, as in the game.
	var mother := WorldPlan.mother_tree(generator.map.data)
	if not mother.is_empty():
		_built.add_child(MotherTree.build_from(stand_in, mother))
		_built.add_child(MountRoad.build(stand_in))
	# The editable things.
	var props := _group("Props")
	for p: Dictionary in _plan.props:
		var node := PlanProp.new()
		node.kind = str(p.get("type", "lantern"))
		node.on_ground = bool(p.get("ground", true))
		node.params = p.get("params", {})
		var at: Array = p.at
		node.position = Vector3(float(at[0]), float(at[1]), float(at[2]))
		if node.on_ground: node.position.y = stand_in.ground_height(node.position.x, node.position.z)
		node.rotation.y = float(p.get("yaw", 0.0))
		if p.has("scale"): node.scale = Vector3.ONE * float(p.scale)
		_own(props, node, "%s %d" % [node.kind, props.get_child_count() + 1])
	var marks := _group("Landmarks")
	if not mother.is_empty():
		var tree_mark := Marker3D.new()
		tree_mark.position = Vector3(float(mother.at[0]), float(mother.y), float(mother.at[1]))
		tree_mark.gizmo_extents = 12.0
		_own(marks, tree_mark, "Tree")
		if mother.has("temple"):
			var temple_mark := Marker3D.new()
			temple_mark.position = Vector3(float(mother.temple.at[0]), float(mother.temple.y), float(mother.temple.at[1]))
			temple_mark.rotation.y = float(mother.temple.yaw)
			temple_mark.gizmo_extents = 8.0
			_own(marks, temple_mark, "Temple")
	var towns := _group("Towns")
	for s: Dictionary in generator.map.data.get("settlements", []):
		var mark := Marker3D.new()
		var c: Array = s.center
		mark.position = Vector3(float(c[0]), float(s.height), float(c[1]))
		mark.gizmo_extents = 10.0
		mark.set_meta("baked", Vector2(float(c[0]), float(c[1])))
		var label := Label3D.new()
		label.text = str(s.name)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 160
		label.pixel_size = 0.05
		label.position.y = 14.0
		label.no_depth_test = true
		mark.add_child(label)
		_own(towns, mark, str(s.name))
	print("World editor: loaded (%d props, %d towns)" % [props.get_child_count(), towns.get_child_count()])


func _group(group_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = group_name
	add_child(n)
	n.owner = owner if owner else self
	return n


## Adds `node` so it shows in the Scene dock and can be selected and moved.
func _own(parent: Node, node: Node3D, node_name: String) -> void:
	node.name = node_name.validate_node_name()
	parent.add_child(node)
	node.owner = owner if owner else self


func add_prop() -> void:
	var props := get_node_or_null("Props")
	if props == null or _viewer == null: return
	var node := PlanProp.new()
	node.kind = new_prop_kind
	var at := _viewer.global_position
	at.y = generator.ground_y(at.x, at.z)
	node.position = at
	_own(props, node, "%s %d" % [new_prop_kind, props.get_child_count() + 1])
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(node)


func save_plan() -> void:
	if generator == null: return
	var plan := WorldPlan.load_plan()
	plan.props = []
	for n in get_node("Props").get_children():
		if n is PlanProp: plan.props.append((n as PlanProp).to_record())
	var marks := get_node_or_null("Landmarks")
	var baked: Dictionary = generator.map.data.get("mother_tree", {})
	plan.landmarks = {}
	if marks and not baked.is_empty():
		var tree := marks.get_node_or_null("Tree") as Marker3D
		if tree and Vector2(tree.position.x - float(baked.at[0]), tree.position.z - float(baked.at[1])).length() > 0.5:
			plan.landmarks.tree = {at = [snappedf(tree.position.x, 0.01), snappedf(tree.position.z, 0.01)]}
		var temple := marks.get_node_or_null("Temple") as Marker3D
		if temple and baked.has("temple"):
			var moved := Vector2(temple.position.x - float(baked.temple.at[0]), temple.position.z - float(baked.temple.at[1])).length() > 0.3
			if moved or absf(temple.rotation.y - float(baked.temple.yaw)) > 0.01:
				plan.landmarks.temple = {at = [snappedf(temple.position.x, 0.01), snappedf(temple.position.z, 0.01)],
					y = snappedf(generator.ground_y(temple.position.x, temple.position.z), 0.01), yaw = snappedf(temple.rotation.y, 0.001)}
	var towns: Dictionary = plan.get("towns", {})
	for mark in get_node("Towns").get_children():
		var was: Vector2 = mark.get_meta("baked", Vector2.INF)
		var now := Vector2(mark.position.x, mark.position.z)
		if was.is_finite() and now.distance_to(was) > 1.0:
			towns[str(mark.name)] = [snappedf(now.x, 0.1), snappedf(now.y, 0.1)]
	plan.towns = towns
	WorldPlan.save_plan(plan)
	print("World editor: saved %d props to %s%s" % [plan.props.size(), WorldPlan.PATH,
		"" if towns.is_empty() else " (town moves need Rebake)"])


func rebake() -> void:
	var baker := ProjectSettings.globalize_path("res://tools/surface/bake_surface.py")
	var shell := "cd '%s' && python3 bake_surface.py; echo; echo 'Bake done: press Load world in the editor.'" % baker.get_base_dir()
	var pid := OS.create_process("konsole", ["--hold", "-e", "bash", "-lc", shell])
	if pid <= 0:
		OS.create_process("xterm", ["-hold", "-e", "bash", "-lc", shell])
	print("World editor: baking in a terminal window...")
