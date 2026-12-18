class_name TavernWalkIns
extends RefCounted
## Walk-in buildings in the Tavern placed at scene markers (tavern.tscn):
## the Fellowship Hall (the town hall, with the Fellowship Registrar behind
## its counter) and the Pet Store (moved here from the Pet Yard). Both are
## baked Vesperis models (scenes/vesperis/catalog.json) with their roof as a
## second model; their walls collide, their floors are walkable and inside them
## the camera goes first person (HallWorld.first_person_at).

const LIFT := 0.05
const RANGES := [Vector2(0, 90), Vector2(90, 220), Vector2(220, 520)]
const BUILDINGS := {
	FellowshipHall = ["fellowship_hall_house", "fellowship_hall_roof"],
	PetStore = ["pet_store_house", "pet_store_roof"],
}

## Indoor floor rects in world space: [Rect2, floor y].
var rooms: Array = []


func build(hall: HallWorld) -> void:
	for marker_name: String in BUILDINGS:
		var marker := hall.get_node_or_null(marker_name) as Node3D
		if marker == null: continue
		var models: Array = BUILDINGS[marker_name]
		var info := CityHouses.info(str(models[0]))
		if info.is_empty(): continue
		# A little above the Tavern's ground, so the floor never shares its plane.
		var xform := marker.transform.translated(Vector3(0, LIFT, 0))
		for m: String in models: _model(hall, m, xform)
		var body := StaticBody3D.new()
		body.collision_layer = Player.OBSTACLE_LAYER
		body.collision_mask = 0
		hall.add_child(body)
		for c: Dictionary in info.get("colliders", []):
			var size := Vector3(c.size[0], c.size[1], c.size[2])
			_box(body, xform * Vector3(c.offset[0], c.offset[1], c.offset[2]), size, xform.basis)
		var fp: Array = info.get("footprint", [12, 10])
		var center: Array = info.get("center", [0, 0])
		var mid := Vector3(float(center[0]), 0, float(center[1]))
		_box(body, xform * (mid + Vector3(0, -0.12, 0)), Vector3(float(fp[0]) - 0.6, 0.24, float(fp[1]) - 0.6), xform.basis)
		var world_mid := xform * mid
		var turned := absf(xform.basis.z.x) > 0.7
		var w := float(fp[1]) if turned else float(fp[0])
		var d := float(fp[0]) if turned else float(fp[1])
		rooms.append([Rect2(world_mid.x - w * 0.5 + 0.4, world_mid.z - d * 0.5 + 0.4, w - 0.8, d - 0.8), xform.origin.y])
		if hall.navigation: hall.navigation._block_rect(Vector2(world_mid.x, world_mid.z), Vector2(w, d) * 0.5 + Vector2.ONE * 0.6)
		for at: Vector3 in [Vector3(-3, 2.8, -1.5), Vector3(3, 2.8, -1.5), Vector3(0, 2.8, 2.5)]:
			_light(hall, xform * at)
		if marker_name == "FellowshipHall": _registrar(hall, xform, info)
		else: _pet_keeper(hall, xform)


func inside(pos: Vector3) -> bool:
	for r: Array in rooms:
		if (r[0] as Rect2).has_point(Vector2(pos.x, pos.z)) and pos.y > float(r[1]) - 0.5 and pos.y < float(r[1]) + 4.0: return true
	return false


func _registrar(hall: HallWorld, xform: Transform3D, info: Dictionary) -> void:
	var spot: Array = info.get("registrar", [0, 0, 4.875])
	var at := xform * Vector3(float(spot[0]), float(spot[1]), float(spot[2]))
	var npc := TownNPC.new().setup({role = "registrar", pos = at, stationary = true, seed = 4711, route = [at],
			yaw = xform.basis.get_euler().y, indoors = true, title = "Fellowship Registrar"}, null)
	npc.name = "FellowshipRegistrar"
	hall.add_child(npc)
	var target := InteractionTarget.new()
	target.title = "The Fellowship Registrar"
	target.description = "Found a fellowship"
	target.action_text = "Talk"
	target.reach = 4.0
	target.instant = true
	if ResourceLoader.exists("res://creatures/npc_registrar/portrait.png"):
		target.portrait = load("res://creatures/npc_registrar/portrait.png")
	target.activated.connect(func(_player: Node3D) -> void:
		var main := hall.get_tree().root.get_node_or_null("Main")
		RegistrarDialog.open(main.hud if main and "hud" in main and main.hud else hall.get_tree().root))
	npc.add_child(target)


func _pet_keeper(hall: HallWorld, xform: Transform3D) -> void:
	# The storekeeper behind the counter, facing the door (as in the Pet Yard).
	ShopKeeper.place(hall, "pets", xform * Transform3D(Basis(), Vector3(0, 0, 3.9)), "pet_storekeeper" if FileAccess.file_exists("res://creatures/pet_storekeeper/rig.json") else "")


func _model(hall: HallWorld, name: String, xform: Transform3D) -> void:
	var lods: Array = CityHouses.info(name).get("lods", [])
	for k in lods.size():
		var lod: Dictionary = lods[k]
		var at := xform * Transform3D(Basis.from_scale(Vector3.ONE * float(lod.scale)), Vector3(lod.offset[0], lod.offset[1], lod.offset[2]))
		var meshes: Array = [[str(lod.mesh), false]]
		if lod.has("glow"): meshes.append([str(lod.glow), true])
		for entry: Array in meshes:
			var node := MeshInstance3D.new()
			node.mesh = load(str(entry[0]))
			node.transform = at
			node.material_override = VoxModel.glow_material() if entry[1] else VoxModel.material()
			node.visibility_range_begin = RANGES[mini(k, 2)].x
			node.visibility_range_end = RANGES[mini(k, 2)].y
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if k == 0 and not entry[1] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hall.add_child(node)


static func _box(body: StaticBody3D, center: Vector3, size: Vector3, basis: Basis) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = Transform3D(basis.orthonormalized(), center)
	body.add_child(shape)


static func _light(hall: HallWorld, at: Vector3) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = Color("ffd49a")
	light.light_energy = 1.1
	light.omni_range = 8.0
	light.distance_fade_enabled = true
	light.distance_fade_begin = 50.0
	light.distance_fade_length = 15.0
	hall.add_child(light)
