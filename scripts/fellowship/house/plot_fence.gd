class_name PlotFence
extends Node3D
## Round a fellowship's plot (in its house's space, which is the plot's): a
## white picket fence, or the Plot Wall the fellowship built (stone, then
## grand), with a double gate at the front where the drive comes in. Painted
## wood takes the fellowship's fence colour (cosmetic "fence"). Fellows open
## and close the gate with interact; it closes itself once nobody is near it.
## Anyone else finds it locked. The gate is each game's own: closed, it blocks.
## Art: tools/fellowship_art/make_plot_fences.py (fence_<look>_post/section/gate).

const HALF := 24.75  # the boundary, just outside the 48 m pad
const GATE_HALF := 2.0
const PIECE := 2.0
const ART := "res://props/fellowship/"
const HEIGHT := {picket = 1.25, stone = 1.1, grand = 1.75}
const AUTO_CLOSE := 6.0

var look := "picket"
var color := Color.WHITE
var house: FellowshipHouse
var _batches := {}
var _leaves: Array[Node3D] = []
var _gate_shape: CollisionShape3D
var _target: InteractionTarget
var _open := false
var _swing := 0.0
var _alone := 0.0
static var _cache := {}


func _init(p_house: FellowshipHouse, p_look: String, p_color: Color) -> void:
	house = p_house
	look = p_look if HEIGHT.has(p_look) else "picket"
	color = p_color
	name = "PlotFence"


## The look a plot's wire asks for: its Plot Wall's level, or the pickets.
static func look_for(wire: Dictionary) -> String:
	var s: Dictionary = wire.get("slots", {}).get("wall", {})
	var lvl := int(s.get("lvl", 0))
	if str(s.get("c", "")) != "plot_wall" or lvl <= 0: return "picket"
	var levels: Array = FellowshipCatalog.construction("plot_wall").get("levels", [])
	return str(levels[mini(lvl, levels.size()) - 1].get("look", "stone")) if not levels.is_empty() else "stone"


func _ready() -> void:
	if Net.is_server(): return
	var post := "fence_%s_post" % look
	var section := "fence_%s_section" % look
	_side(Vector2(-HALF, -HALF), Vector2(HALF, -HALF), section, post)
	_side(Vector2(-HALF, -HALF), Vector2(-HALF, HALF), section, post)
	_side(Vector2(HALF, -HALF), Vector2(HALF, HALF), section, post)
	_side(Vector2(-HALF, HALF), Vector2(-GATE_HALF, HALF), section, post)
	_side(Vector2(GATE_HALF, HALF), Vector2(HALF, HALF), section, post)
	for x in [-HALF, HALF]:
		for z in [-HALF, HALF]: _batch(post, Vector3(x, 0, z), 0.0)
	for x in [-GATE_HALF, GATE_HALF]: _batch(post, Vector3(x, 0, HALF), 0.0, Vector3.ONE * 1.15)
	_flush()
	_colliders()
	_gate()


func _side(a: Vector2, b: Vector2, section: String, post: String) -> void:
	var length := a.distance_to(b)
	var count := maxi(1, roundi(length / PIECE))
	var step := (b - a) / count
	var yaw := -atan2(step.y, step.x)
	for i in count:
		var at := a + step * (i + 0.5)
		_batch(section, Vector3(at.x, 0, at.y), yaw, Vector3(step.length() / 1.8, 1, 1))
		if i > 0:
			var p := a + step * i
			_batch(post, Vector3(p.x, 0, p.y), 0.0)


func _batch(asset: String, at: Vector3, yaw: float, scale := Vector3.ONE) -> void:
	if not _batches.has(asset): _batches[asset] = []
	_batches[asset].append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(scale), at))


## {offset, meshes: {body, paint, glow}} of a piece.
static func art(asset: String) -> Dictionary:
	if _cache.has(asset): return _cache[asset]
	var folder := ART + asset
	var rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/rig.json"))
	var frame: Array = rig.frame_min
	var unit := float(rig.voxel_size)
	var meshes := {}
	for part: String in rig.parts:
		meshes[part] = VoxModel.load_mesh(folder + "/" + part + ".vox")
	_cache[asset] = {offset = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * unit), Vector3(frame[0], frame[1], frame[2]) * unit), meshes = meshes}
	return _cache[asset]


func _flush() -> void:
	for asset: String in _batches:
		var piece := art(asset)
		for part: String in piece.meshes:
			var mesh: Mesh = piece.meshes[part]
			if mesh == null or mesh.get_surface_count() == 0: continue
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = mesh
			multi.instance_count = _batches[asset].size()
			for i in multi.instance_count: multi.set_instance_transform(i, _batches[asset][i] * piece.offset)
			var node := MultiMeshInstance3D.new()
			node.name = "%s_%s" % [asset, part]
			node.multimesh = multi
			node.material_override = VoxModel.glow_material() if part == "glow" else VoxModel.material()
			if part == "paint": node.set_instance_shader_parameter("tint", color)
			node.visibility_range_end = 220.0
			add_child(node)
	_batches.clear()


func _colliders() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Player.OBSTACLE_LAYER
	body.collision_mask = 0
	add_child(body)
	var height: float = HEIGHT[look]
	for seg: Array in [[Vector2(-HALF, -HALF), Vector2(HALF, -HALF)], [Vector2(-HALF, -HALF), Vector2(-HALF, HALF)],
			[Vector2(HALF, -HALF), Vector2(HALF, HALF)], [Vector2(-HALF, HALF), Vector2(-GATE_HALF, HALF)],
			[Vector2(GATE_HALF, HALF), Vector2(HALF, HALF)]]:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(absf(b.x - a.x) + 0.35, height, absf(b.y - a.y) + 0.35)
		shape.shape = box
		shape.position = Vector3((a.x + b.x) * 0.5, height * 0.5, (a.y + b.y) * 0.5)
		body.add_child(shape)
	# The gate's own collider, off while it stands open.
	_gate_shape = CollisionShape3D.new()
	var gate_box := BoxShape3D.new()
	gate_box.size = Vector3(GATE_HALF * 2.0, height, 0.35)
	_gate_shape.shape = gate_box
	_gate_shape.position = Vector3(0, height * 0.5, HALF)
	body.add_child(_gate_shape)


func _gate() -> void:
	var piece := art("fence_%s_gate" % look)
	for side in [-1, 1]:
		var hinge := Node3D.new()
		hinge.position = Vector3(side * GATE_HALF, 0, HALF)
		hinge.rotation.y = 0.0 if side < 0 else PI
		add_child(hinge)
		for part: String in piece.meshes:
			var mesh: Mesh = piece.meshes[part]
			if mesh == null or mesh.get_surface_count() == 0: continue
			var leaf := MeshInstance3D.new()
			leaf.mesh = mesh
			leaf.transform = piece.offset
			leaf.material_override = VoxModel.glow_material() if part == "glow" else VoxModel.material()
			if part == "paint": leaf.set_instance_shader_parameter("tint", color)
			hinge.add_child(leaf)
		_leaves.append(hinge)
	_target = InteractionTarget.new()
	_target.position = Vector3(0, 1.0, HALF)
	_target.reach = 3.2
	_target.instant = true
	_target.activated.connect(func(_p: Node3D) -> void: _use())
	add_child(_target)
	_label()


func _label() -> void:
	if not is_instance_valid(_target): return
	var mine := is_instance_valid(house) and house.mine
	_target.title = "[%s]'s gate" % str(house.wire.get("name", "")) if is_instance_valid(house) else "Gate"
	_target.description = "" if mine else "Only its fellows open it."
	_target.action_text = ("Close gate" if _open else "Open gate") if mine else "Locked"


func _use() -> void:
	if not (is_instance_valid(house) and house.mine):
		GameAudio.play("ui.error", Vector3.INF, {cooldown = 0.3})
		house._say("The gate is locked. Only [%s]'s fellows open it." % str(house.wire.get("name", "")))
		return
	set_open(not _open)


func set_open(open: bool) -> void:
	if open == _open: return
	_open = open
	_alone = 0.0
	_gate_shape.disabled = open
	GameAudio.play("fellowship.gate_open" if open else "fellowship.gate_close", to_global(Vector3(0, 1.0, HALF)), {cooldown = 0.2})
	_label()


func _process(delta: float) -> void:
	_swing = move_toward(_swing, 1.0 if _open else 0.0, delta * 1.6)
	var angle := deg_to_rad(100.0) * smoothstep(0.0, 1.0, _swing)
	# Both leaves swing in, towards the house.
	if _leaves.size() == 2:
		_leaves[0].rotation.y = angle
		_leaves[1].rotation.y = PI - angle
	if _open:
		var player := get_tree().get_first_node_in_group("local_player") as Node3D
		var near := player != null and player.global_position.distance_to(to_global(Vector3(0, 0, HALF))) < 7.0
		_alone = 0.0 if near else _alone + delta
		if _alone > AUTO_CLOSE: set_open(false)
