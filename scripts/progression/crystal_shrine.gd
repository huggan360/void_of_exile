class_name CrystalShrine
extends Node3D
## The same interaction anchors exist on headless servers and clients.
## Mage artwork streams near the camera; target/authority positions never stream away.
var magician := true
var library := false
var _library: Node3D
var mage_offset := Vector3(1.8, 0, -.8)
var mage_yaw := -.45
## Where the bookcase stands, from the magician (towns with a library).
var library_offset := Vector3(0, 0, -1.6)
var reach := 4.5
var target: InteractionTarget
var _model: CreatureModel
var _timer := 0.0
var _beat := 0
var _last_window := -1
var _existing_mage: Node3D

static func attach(parent: Node3D, at := Vector3.ZERO, with_magician := true) -> CrystalShrine:
	var shrine := CrystalShrine.new()
	shrine.position = at
	shrine.magician = with_magician
	parent.add_child(shrine)
	return shrine

func _ready() -> void:
	add_to_group("blessing_shrines")
	target = InteractionTarget.new()
	target.title = "Crystal Blessing"
	target.description = "A gift with a price. Inspect the current global blessing."
	target.action_text = "Read the crystal"
	target.large = true
	target.instant = true
	target.position.y = .8
	target.reach = reach
	target.activated.connect(func(actor: Node3D) -> void: get_tree().call_group("blessing_panels", "open_for", self, actor))
	add_child(target)
	var world: Node = get_parent()
	while world != null and not world is GameWorld: world = world.get_parent()
	if world is IslandWorld or world is HallWorld:
		var ground_y: float = world.ground_height(global_position.x, global_position.z)
		if absf(ground_y - global_position.y) < 1.2:
			var mage_pos := global_transform * mage_offset
			mage_offset.y = world.ground_height(mage_pos.x, mage_pos.z) - global_position.y
	if library:
		var body := StaticBody3D.new()
		body.collision_layer = Player.OBSTACLE_LAYER
		body.collision_mask = 0
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(2.9, 3.1, .65)
		collision.shape = shape
		collision.position = mage_offset + library_offset + Vector3(0, 1.55, 0)
		body.add_child(collision)
		add_child(body)
	_timer = randf_range(3.0, 9.0)

func _process(delta: float) -> void:
	if Net.is_server() or not FireFX.shows(): return
	var camera := get_viewport().get_camera_3d()
	var near := camera != null and camera.global_position.distance_to(global_position) < 120.0
	if magician and near and _model == null:
		_model = CreatureModel.new("npc_magician")
		_model.position = mage_offset
		_model.rotation.y = mage_yaw
		add_child(_model)
		if library:
			_library = make_library()
			_library.position = mage_offset + library_offset
			add_child(_library)
	elif not near and is_instance_valid(_model):
		_model.queue_free()
		_model = null
		if is_instance_valid(_library): _library.queue_free()
		_library = null
	if not near: return
	if _model: _model.animate(0.0, delta)
	_timer -= delta
	var window := int(Legacy.offer.get("window", -1))
	if window != _last_window and _last_window >= 0: _timer = 0.0
	if _timer > 0.0: return
	_timer = 15.0
	if camera.global_position.distance_to(global_position) > 27.0: return
	var lines := ["The crystal offers %s. Dare to take its price?" % str(Legacy.offer.get("name", "a blessing")),
		"A gift, a cost, a path of your own. Read the crystal.", "Keep a blessing for life, or return to change your fate."]
	var line: String = lines[_beat % lines.size()]
	if window != _last_window and _last_window >= 0: line = "A new blessing has arrived: %s!" % str(Legacy.offer.get("name", "a new fate"))
	_last_window = window
	_beat += 1
	SpeechBubble.say(_model if _model else _existing_mage if is_instance_valid(_existing_mage) else self, line, "shop", 3.2)

static func near_player(tree: SceneTree, realm: String, at: Vector3) -> bool:
	for shrine: Node3D in tree.get_nodes_in_group("blessing_shrines"):
		if Net.realm_of(shrine) == realm and shrine.global_position.distance_to(at) <= 5.0: return true
	return false

## Town layout: the crystal faces the plaza; its magician stands just behind
## it and to one side, facing the plaza too, and a town library stands at his back.
const TOWN_MAGE := Vector3(1.0, 0, 1.2)
const TOWN_LIBRARY := Vector3(0, 0, 1.5)

## A spot on the plaza's edge, between the streets that leave it, with the
## crystal facing the middle and room behind for its magician (and library):
## a stall at the side of the square instead of a figure in the middle of it.
## Clear of houses, props, trees and residents; the same on clients and servers.
static func town_site(world: IslandWorld, town: Dictionary) -> Transform3D:
	var center := Vector2(float(town.center[0]), float(town.center[1]))
	var plaza := float(town.get("plaza_radius", 6.0))
	var exits: Array = town.get("exits", [])
	var keep: Array = []
	for h: Dictionary in town.get("houses", []) + town.get("props", []):
		var s: Array = h.get("solid", [2.0, 2.0, 2.0])
		keep.append([Vector2(float(h.pos[0]), float(h.pos[2])), maxf(float(s[0]), float(s[2])) * .5 + 3.7])
	var village: VillageFeature = world._village_plans.get(str(town.name))
	if village:
		for stall: Dictionary in village.props:
			if not str(stall.asset).ends_with("/market"): continue
			var pos: Vector3 = stall.pos
			keep.append([Vector2(pos.x, pos.z), 3.6])
		for tree: Dictionary in village.trees:
			var pos: Vector3 = tree.pos
			keep.append([Vector2(pos.x, pos.z), 4.0])
		for npc: Dictionary in village.residents:
			var pos: Vector3 = npc.pos
			keep.append([Vector2(pos.x, pos.z), 3.2])
	# The plaza's rim first (just inside, then just outside it), the old open rings
	# last; then the same without the room behind or the streets kept clear.
	for strict: bool in [true, false]:
		for radius: float in [plaza - 1.6, plaza + 1.2, plaza + 3.0, plaza - 3.4, plaza + 5.0, 9.0, 12.0, 16.0, 21.0]:
			if radius < 4.0: continue
			for i in 48:
				var a := PI * .7 + TAU * float(i) / 48.0
				# Not on a street leaving the plaza.
				if strict and exits.any(func(e: Variant) -> bool: return absf(angle_difference(a, float(e))) < 0.32 + 2.4 / radius): continue
				var at := center + Vector2.from_angle(a) * radius
				if keep.any(func(k: Array) -> bool: return at.distance_to(k[0]) < float(k[1])): continue
				var out := Vector2.from_angle(a)  # behind the crystal: where the magician and library stand
				var back := at + out * (TOWN_MAGE.z + TOWN_LIBRARY.z)
				if strict and keep.any(func(k: Array) -> bool: return back.distance_to(k[0]) < float(k[1]) - 1.0): continue
				var y := world.ground_height(at.x, at.y)
				var good := true
				var probes: Array[Vector2] = [Vector2.ZERO, Vector2(2.0, 0), Vector2(-2.0, 0), Vector2(0, 2.0), Vector2(0, -2.0)]
				if strict: probes.append_array([out * 2.7, out * 2.7 + out.orthogonal() * 1.4])
				for offset: Vector2 in probes:
					var p := at + offset
					if absf(world.ground_height(p.x, p.y) - y) > .65 or not world.is_walkable(Vector3(p.x, y, p.y)): good = false
				if not good: continue
				return Transform3D(Basis(Vector3.UP, atan2(at.x - center.x, at.y - center.y)), Vector3(at.x, y, at.y))
	return Transform3D(Basis.IDENTITY, Vector3.INF)

static func build_surface(world: IslandWorld) -> void:
	var root := Node3D.new()
	root.name = "BlessingSites"
	world.add_child(root)
	for town: Dictionary in world.generator.map.data.get("settlements", []):
		if float(town.get("plaza_radius", 0.0)) <= 0.0: continue
		var frame := town_site(world, town)
		if not frame.origin.is_finite():
			push_error("No clear crystal/magician footprint at " + str(town.name))
			continue
		var orb := WorldProps.orb_pedestal()
		orb.name = "Crystal_" + str(town.name).replace(" ", "_")
		orb.transform = frame
		for child in orb.get_children():
			if child is CrystalShrine:
				child.library = str(town.name) in ["Willowmere", "Fernhollow", "Elderglen"]
				child.mage_offset = TOWN_MAGE
				child.mage_yaw = 0.25
				child.library_offset = TOWN_LIBRARY
		root.add_child(orb)
	# Client artwork already contains the hand-placed and summit orbs.
	# Their server anchors must exist even when decorative geometry is omitted.
	if world.server_build or Net.is_server():
		for prop: Dictionary in WorldPlan.load_plan().props:
			if str(prop.get("type", "")) != "orb_pedestal": continue
			var at: Array = prop.at
			var y := WorldProps.ground_under(world, float(at[0]), float(at[2]), .6) if prop.get("ground", true) else float(at[1])
			attach(root, Vector3(float(at[0]), y, float(at[2])))
		var mother := WorldPlan.mother_tree(world.generator.map.data)
		var temple: Dictionary = mother.get("temple", {})
		if not temple.is_empty(): attach(root, Vector3(float(temple.at[0]), float(temple.y) + MotherTemple.FLOOR, float(temple.at[1])))
		if world.generator.mountain_cavern != null: attach(root, Vector3(0, MountainCavern.DECK, 0))

static func space_frames() -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	for p: Dictionary in SpaceLayout.PLANETS:
		if not SpaceLayout.TOWNS.has(p.id) or str(p.id) == CityLayout.ID: continue
		var dir := SpaceLayout.place_frame_raw(p, SpaceLayout.town_offset(p) + Vector2(10.0, 8.0))
		var frame := SpaceLayout.ground_frame(p, dir, 0.0, 2.4)
		frame.origin += p.center
		result.append(frame)
	for district: Dictionary in CityLayout.DISTRICTS:
		for item: Dictionary in CityLayout.district_cells(district):
			if str(item.role) != "plaza": continue
			var c: Dictionary = item.cell
			var blocks := CityRoads.blocks(int(c.face), int(c.i), int(c.j))
			if blocks.is_empty(): continue
			var b: Dictionary = blocks[0]
			var seed: Vector2 = b.seed
			var frame: Transform3D = b.frame
			frame.origin = frame * Vector3(seed.x + 8.0, CityRoads.drop(seed) + .25, seed.y + 8.0) + (CityLayout.planet().center as Vector3)
			result.append(frame)
			break
	return result

static func build_space(world: SpaceWorld) -> void:
	if world is SurfaceShipWorld: return
	var root := Node3D.new()
	root.name = "BlessingSites"
	world.add_child(root)
	for frame: Transform3D in space_frames():
		var orb := WorldProps.orb_pedestal()
		orb.transform = frame
		root.add_child(orb)


static func make_library() -> Node3D:
	var root := Node3D.new()
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://props/legacy/library/library.json"))
	var lo: Array = info.lo
	var voxel := float(info.voxel)
	for glow in [false, true]:
		var mesh := VoxModel.load_mesh("res://props/legacy/library/library%s.vox" % ("_glow" if glow else ""))
		if mesh == null: continue
		var part := MeshInstance3D.new()
		part.mesh = mesh
		part.material_override = VoxModel.glow_material() if glow else VoxModel.material()
		part.scale = Vector3.ONE * voxel
		part.position = Vector3(float(lo[0]), float(lo[1]), float(lo[2])) - Vector3.ONE * voxel
		part.visibility_range_end = 120.0
		root.add_child(part)
	return root
