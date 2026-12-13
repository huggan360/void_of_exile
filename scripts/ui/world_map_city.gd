class_name WorldMapCity
extends Node3D
## The world map's towns (WorldMap3D): every house as a small 3D building
## (cream walls, a roof in its trade's or its own colour), the Mother's
## Sanctum on the summit with its floating orb, and each town's people for
## the city view: the smith, wizard, barkeep, herbalist, steward and the
## stall keepers (Surface towns, from their plans), or everyone you can talk
## to (the Tavern, read live from the scene).

const WALL := Color(0.86, 0.79, 0.67)
## Render layer of everything built (buildings, props, the Sanctum, the
## Mother Tree): the minimap's top-down city picture draws only this layer.
const CITY_LAYER := 2
const ROLE_ROOFS := {inn = Color("b5523b"), smith = Color("4a4f58"), magician = Color("6f4fb0"), herbalist = Color("5f8f3e")}
const ROOFS := [Color("b8502f"), Color("3f6496"), Color("557a32"), Color("7a3f68"), Color("b98228"), Color("8f3428")]

## [{name, center: Vector2, radius, color, kind}]
var towns: Array[Dictionary] = []
## Surface people from the town plans: [{pos: Vector3, kind, label, town}].
var people: Array[Dictionary] = []
## Places with their own pin: [{pos: Vector3, kind, label}].
var landmarks: Array[Dictionary] = []
## The whole world is one city (the Tavern): always the city view.
var always_city := false

var _world: GameWorld
var _ground: Callable  # (x, z) -> Vector3 on the map's relief
var _height_scale := 1.0
var _bodies := MultiMeshInstance3D.new()
var _roofs := MultiMeshInstance3D.new()
var _orb: MeshInstance3D
var _time := 0.0


func build(world: GameWorld, ground: Callable, height_scale: float) -> void:
	setup(ground, height_scale)
	_world = world
	always_city = world is HallWorld
	var boxes: Array = []  # [center: Vector3 (ground), size: Vector3, yaw, roof: Color]
	if world is IslandWorld:
		_surface_towns(world as IslandWorld, boxes)
	elif world is HallWorld:
		_hall_buildings(world as HallWorld, boxes)
		towns.append({name = world.display_name, center = Vector2.ZERO, radius = float(world.half_extent), color = Color(1, 0.8, 0.35), kind = "city"})
	finish(boxes)


func setup(ground: Callable, height_scale: float) -> void:
	for child in get_children(): child.queue_free()
	_ground = ground
	_height_scale = height_scale
	towns.clear()
	people.clear()
	landmarks.clear()
	_orb = null


## Every building as walls and a roof: [center (on the relief), size, yaw, roof colour] each.
func finish(boxes: Array) -> void:
	_bodies = MultiMeshInstance3D.new()
	_roofs = MultiMeshInstance3D.new()
	_bodies.multimesh = _multimesh(BoxMesh.new(), boxes.size())
	_roofs.multimesh = _multimesh(_roof_mesh(), boxes.size())
	for i in boxes.size():
		var b: Array = boxes[i]
		var center: Vector3 = b[0]
		var extent: Vector3 = b[1]
		var basis := Basis(Vector3.UP, float(b[2]))
		var wall_h := extent.y * 0.55
		var roof_h := extent.y * 0.4
		_bodies.multimesh.set_instance_transform(i, Transform3D(basis.scaled_local(Vector3(extent.x, wall_h, extent.z)), center + Vector3.UP * wall_h * 0.5))
		_bodies.multimesh.set_instance_color(i, WALL)
		# The ridge runs along the building's longer side.
		var along := basis if extent.x >= extent.z else basis * Basis(Vector3.UP, PI * 0.5)
		var long := maxf(extent.x, extent.z)
		var short := minf(extent.x, extent.z)
		_roofs.multimesh.set_instance_transform(i, Transform3D(along.scaled_local(Vector3(long * 1.08, roof_h, short * 1.18)), center + Vector3.UP * wall_h))
		_roofs.multimesh.set_instance_color(i, b[3])
	_bodies.layers = CITY_LAYER
	_roofs.layers = CITY_LAYER
	add_child(_bodies)
	add_child(_roofs)


func _multimesh(mesh: Mesh, count: int) -> MultiMesh:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.85
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if mesh is ArrayMesh: (mesh as ArrayMesh).surface_set_material(0, material)
	else: (mesh as PrimitiveMesh).material = material
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	return mm


## A unit gable: 1 x 1 at the base (y = 0), the ridge along x at y = 1.
func _roof_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := Vector3(-0.5, 0, -0.5)
	var b := Vector3(0.5, 0, -0.5)
	var c := Vector3(0.5, 0, 0.5)
	var d := Vector3(-0.5, 0, 0.5)
	var r0 := Vector3(-0.5, 1, 0)
	var r1 := Vector3(0.5, 1, 0)
	# Each face with its own outward normal (drawn double sided).
	var faces := [[[a, r0, r1, a, r1, b], Vector3(0, 1, -1).normalized()], [[d, c, r1, d, r1, r0], Vector3(0, 1, 1).normalized()],
		[[a, d, r0], Vector3.LEFT], [[b, r1, c], Vector3.RIGHT]]
	for face: Array in faces:
		for v: Vector3 in face[0]:
			st.set_normal(face[1])
			st.add_vertex(v)
	return st.commit()


func _surface_towns(island: IslandWorld, boxes: Array) -> void:
	var models := {}  # [folder, part] -> {mesh, material, transforms: Array[Transform3D]}
	for v: VillageFeature in island.generator.villages:
		var center := Vector2(v.center) + Vector2(0.5, 0.5)
		towns.append({name = v.display_name, center = center, radius = float(v.radius), color = v.map_color, kind = v.kind})
		for h: Dictionary in v.houses + v.props:
			if not h.has("solid_size"): continue
			if place_model(h, models): continue
			if h in v.props: continue  # a prop without a model: nothing worth a box
			var pos: Vector3 = h.pos
			var yaw := float(h.yaw)
			var offset: Vector3 = h.solid_offset
			var at := pos + Basis(Vector3.UP, yaw) * Vector3(offset.x, 0, offset.z)
			var roof: Color = ROLE_ROOFS.get(str(h.role), ROOFS[absi(int(h.get("seed", 0))) % ROOFS.size()])
			boxes.append([_ground.call(at.x, at.z), h.solid_size, yaw, roof])
		for r: Dictionary in v.residents:
			var kind := _kind(str(r.get("service", "")), str(r.get("role", "")), str(r.get("title", "")))
			if kind == "": continue
			var label := str(r.get("title", str(r.get("role", "")).capitalize()))
			people.append({pos = r.pos, kind = kind, label = label, town = v.display_name})
		for m: Dictionary in v.markets:
			var def: Dictionary = Shops.DEFS.get(str(m.shop), {})
			people.append({pos = m.pos, kind = "shop", label = str(def.get("name", str(m.shop).capitalize())), town = v.display_name})
	add_batches(models)
	var mother: Dictionary = island.generator.map.data.get("mother_tree", {}) if island.generator.map else {}
	_mother(mother)


## One batch per model and part (body, glowing windows), every town at once.
func add_batches(models: Dictionary) -> void:
	for key: Array in models:
		var batch: Dictionary = models[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = batch.mesh
		mm.instance_count = batch.transforms.size()
		for i in batch.transforms.size(): mm.set_instance_transform(i, batch.transforms[i])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = mm
		instance.material_override = batch.material
		instance.layers = CITY_LAYER
		add_child(instance)


func _mother(mother: Dictionary) -> void:
	if mother.has("temple"):
		var t: Dictionary = mother.temple
		var at: Vector3 = _ground.call(float(t.at[0]), float(t.at[1]))
		sanctum(at)
		landmarks.append({pos = at, kind = "orb", label = "Mother's Sanctum"})
	if mother.has("at"):
		mother_tree(_ground.call(float(mother.at[0]), float(mother.at[1])))
		landmarks.append({pos = _ground.call(float(mother.at[0]), float(mother.at[1])), kind = "tree", label = "The Mother Tree"})


## A town building or prop with its real voxel model (as VillageHouse draws
## it), standing on the map's relief at its true size. False without a model.
func place_model(h: Dictionary, models: Dictionary) -> bool:
	var folder := str(h.get("asset", ""))
	if folder == "" or folder.ends_with("/lantern") or folder.ends_with("/lantern_post"): return false
	if not FileAccess.file_exists(folder + "/rig.json"): return false
	VillageHouse.warm_asset(folder)
	var data: Dictionary = VillageHouse._cache.get(folder, {})
	if data.is_empty() or data.meshes[0] == null: return false
	var frame: Array = data.rig.parts.body.frame_min
	var voxel: float = data.rig.voxel_size
	var pos: Vector3 = h.pos
	var ground: Vector3 = _ground.call(pos.x, pos.z)
	var house := Transform3D(Basis(Vector3.UP, float(h.yaw)).scaled(Vector3.ONE * float(h.get("scale", 1.0))), Vector3(pos.x, ground.y, pos.z))
	var part := Transform3D(Basis.from_scale(Vector3.ONE * voxel), Vector3(frame[0], frame[1], frame[2]) * voxel + Vector3.UP * float(h.get("lift", 0.0)))
	for i in 2:
		if data.meshes[i] == null: continue
		var key := [folder, i]
		if not models.has(key):
			models[key] = {mesh = data.meshes[i], material = VoxModel.material() if i == 0 else VoxModel.glow_material(), transforms = []}
		models[key].transforms.append(house * part)
	return true


## The Tavern: its real buildings (and the fountain), as copies of their
## models sharing the same meshes and materials, so the city map looks like
## the city. Falls back to collider boxes for a building without models.
func _hall_buildings(hall: HallWorld, boxes: Array) -> void:
	var sources: Array[Node] = []
	if hall.has_node("Buildings"): sources.append_array(hall.get_node("Buildings").get_children())
	if hall.has_node("Fountain"): sources.append(hall.get_node("Fountain"))
	var i := 0
	for building: Node in sources:
		if copy_models(building, hall) == 0: _collider_boxes(building, hall, boxes, i)
		i += 1


## Copies every visible model under `node` onto the map (same meshes and
## materials), placed as in `world`. Returns how many.
func copy_models(node: Node, world: Node3D) -> int:
	var to_map := Transform3D(Basis.from_scale(Vector3(1, _height_scale, 1)), Vector3.ZERO) * world.global_transform.affine_inverse()
	var meshes: Array[Node] = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D: meshes.append(node)
	var copied := 0
	for source: MeshInstance3D in meshes:
		if source.mesh == null or not source.visible: continue
		var copy := MeshInstance3D.new()
		copy.mesh = source.mesh
		copy.material_override = source.material_override
		for k in source.get_surface_override_material_count():
			copy.set_surface_override_material(k, source.get_surface_override_material(k))
		copy.transform = to_map * source.global_transform
		copy.layers = CITY_LAYER
		add_child(copy)
		copied += 1
	return copied


func _collider_boxes(building: Node, hall: HallWorld, boxes: Array, i: int) -> void:
	for collider: CollisionShape3D in building.find_children("*", "CollisionShape3D", true, false):
		if not collider.shape is BoxShape3D: continue
		var size := (collider.shape as BoxShape3D).size
		var bounds: AABB = HomeTerrain._transform_to(collider, hall) * AABB(-size / 2, size)
		if bounds.size.x < 2.5 or bounds.size.z < 2.5 or bounds.size.y < 2.0: continue
		var c := bounds.get_center()
		boxes.append([_ground.call(c.x, c.z), bounds.size, 0.0, ROOFS[i % ROOFS.size()]])


## The Sanctum: a round marble shrine with a gold dome and its glowing orb above.
func sanctum(at: Vector3) -> void:
	var marble := StandardMaterial3D.new()
	marble.albedo_color = Color(0.95, 0.94, 0.97)
	marble.roughness = 0.35
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.95, 0.75, 0.35)
	gold.metallic = 0.7
	gold.roughness = 0.3
	var base := MeshInstance3D.new()
	var steps := CylinderMesh.new()
	steps.top_radius = 10.0
	steps.bottom_radius = 13.0
	steps.height = 2.5 * _height_scale
	steps.material = marble
	base.mesh = steps
	base.position = at + Vector3.UP * steps.height * 0.5
	base.layers = CITY_LAYER
	add_child(base)
	for k in 10:
		var column := MeshInstance3D.new()
		var shaft := CylinderMesh.new()
		shaft.top_radius = 0.55
		shaft.bottom_radius = 0.65
		shaft.height = 9.0 * _height_scale
		shaft.material = marble
		column.mesh = shaft
		column.position = at + Vector3.UP * (steps.height + shaft.height * 0.5) + Vector3(cos(TAU * k / 10.0), 0, sin(TAU * k / 10.0)) * 8.6
		column.layers = CITY_LAYER
		add_child(column)
	var dome := MeshInstance3D.new()
	var cap := SphereMesh.new()
	cap.radius = 9.5
	cap.height = 9.5
	cap.is_hemisphere = true
	cap.material = gold
	dome.mesh = cap
	dome.position = at + Vector3.UP * (steps.height + 9.0 * _height_scale)
	dome.layers = CITY_LAYER
	add_child(dome)
	_orb = MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 3.2
	ball.height = 6.4
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.85, 0.8, 1.0)
	glow.emission_enabled = true
	glow.emission = Color(0.75, 0.6, 1.0)
	glow.emission_energy_multiplier = 3.0
	ball.material = glow
	_orb.mesh = ball
	_orb.position = at + Vector3.UP * (steps.height + 9.0 * _height_scale + 14.0)
	_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_orb)


## The Mother Tree in its ring: a broad trunk under a layered round crown.
func mother_tree(at: Vector3) -> void:
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.42, 0.3, 0.22)
	bark.roughness = 0.9
	var leaves := StandardMaterial3D.new()
	leaves.albedo_color = Color(0.36, 0.7, 0.3)
	leaves.roughness = 0.85
	var trunk := MeshInstance3D.new()
	var stem := CylinderMesh.new()
	stem.top_radius = 3.5
	stem.bottom_radius = 6.0
	stem.height = 34.0
	stem.material = bark
	trunk.mesh = stem
	trunk.position = at + Vector3.UP * 17.0
	trunk.layers = CITY_LAYER
	add_child(trunk)
	for c: Array in [[Vector3(0, 40, 0), 22.0], [Vector3(14, 34, 6), 14.0], [Vector3(-13, 35, -8), 15.0],
			[Vector3(4, 33, -15), 13.0], [Vector3(-6, 50, 3), 14.0], [Vector3(-10, 33, 13), 12.0]]:
		var crown := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = c[1]
		ball.height = float(c[1]) * 1.6
		ball.material = leaves
		crown.mesh = ball
		crown.position = at + (c[0] as Vector3)
		crown.layers = CITY_LAYER
		add_child(crown)


func _process(delta: float) -> void:
	_time += delta
	if is_instance_valid(_orb): _orb.position.y += sin(_time * 1.6) * 0.03


## The badge for someone: anvil, wizard, mug, leaf, book, shop, portal, talk ("" = not on the map).
static func _kind(service: String, role: String, title: String) -> String:
	var t := title.to_lower()
	if service == "smith" or role == "smith": return "anvil"
	if service == "magician" or role == "magician": return "wizard"
	if service == "inn" or role in ["inn", "bartender", "barkeep"] or t.contains("bar"): return "mug"
	if service == "herbalist" or role == "herbalist": return "leaf"
	if role == "steward" or t.contains("steward"): return "book"
	if t.contains("gate") or t.contains("portal"): return "portal"
	if service != "" or title != "": return "talk"
	return ""


## Everyone to talk to in a world without town plans (the Tavern), where they stand now.
func live_people() -> Array:
	var out := []
	if not is_instance_valid(_world): return out
	for target: InteractionTarget in _world.get_tree().get_nodes_in_group("interaction_targets"):
		if not _world.is_ancestor_of(target) or not target.enabled or target.follows_player: continue
		var holder := target.get_parent()
		var kind := ""
		if holder is ShopKeeper: kind = "shop"
		elif holder is TownNPC:
			var spec: Dictionary = (holder as TownNPC).spec
			kind = _kind(str(spec.get("service", "")), str(spec.get("role", "")), target.title)
		else: kind = _kind("", "", target.title)
		if kind == "": continue
		out.append({pos = target.global_position, kind = kind, label = target.title, town = _world.display_name})
	return out


## The town around a point (or {} in the open).
func town_at(at: Vector2, margin := 40.0) -> Dictionary:
	if always_city and not towns.is_empty(): return towns[0]
	var best := {}
	var best_d := INF
	for t: Dictionary in towns:
		var d := at.distance_to(t.center)
		if d < float(t.radius) + margin and d < best_d:
			best_d = d
			best = t
	return best
