class_name VillageHouse
extends Node3D
## Fine-grained native VOX buildings. Closed ones get one solid collision
## envelope; open ones (record.colliders, from their building.json) only their
## walls, so you walk in through the door. A town's bar gets its counter,
## taps and stools (record.bar).
static var _cache := {}
var spec: Dictionary

func setup(record: Dictionary) -> VillageHouse:
	spec = record
	position = record.pos
	rotation.y = float(record.yaw) if record.has("yaw") else -float(record.get("turn", 0)) * PI * 0.5
	scale = Vector3.ONE * float(record.get("scale", 1.0))
	return self

static func warm_asset(folder: String) -> void:
	if not _cache.has(folder):
		var rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/rig.json"))
		var meshes: Array = []
		for suffix in ["", "_glow"]:
			# Meshing is for eyes: the dedicated server only needs the rig (collision).
			var path: String = folder + "/body" + str(suffix) + ".vox"
			meshes.append(VoxModel.load_mesh(path) if FileAccess.file_exists(path) and not Net.is_server() else null)
		_cache[folder] = {rig = rig, meshes = meshes}

func _ready() -> void:
	var folder: String = spec.asset
	warm_asset(folder)
	var data: Dictionary = _cache[folder]
	# Street lanterns burn as fire torches now (TorchPost); the town's own
	# light spot already lights them, so the torch brings only its flame.
	var torch_post := folder.ends_with("/lantern") or folder.ends_with("/lantern_post")
	if torch_post and not Net.is_server():
		# Street lights: mostly iron lanterns, now and then a fire pole (stable per spot);
		# the town's own light spot lights them, so they bring no light of their own.
		var at := Vector3(spec.pos)
		if absi(hash(Vector2i(roundi(at.x * 3.0), roundi(at.z * 3.0)))) % 3 == 0:
			var torch := TorchPost.new()
			torch.height = 3.2
			torch.lit = false
			torch.palette = TorchPost.for_spot(at)
			add_child(torch)
		else:
			add_child(WorldProps.lantern_post(3.6, true, false, false))
	var frame: Array = data.rig.parts.body.frame_min
	var voxel_size: float = data.rig.voxel_size
	for i in 2:
		# The dedicated server never draws: the house is only its collision there.
		if data.meshes[i] == null or Net.is_server() or torch_post:
			continue
		var mesh := MeshInstance3D.new()
		mesh.mesh = data.meshes[i]
		# A small lift keeps an open building's own floor just over the flattened ground.
		mesh.position = Vector3(frame[0], frame[1], frame[2]) * voxel_size + Vector3.UP * float(spec.get("lift", 0.0))
		mesh.scale = Vector3.ONE * voxel_size
		mesh.material_override = VoxModel.material() if i == 0 else VoxModel.glow_material()
		mesh.visibility_range_end = 320.0
		add_child(mesh)
	if folder.ends_with("/bench"):
		LeisureFurniture.bench_targets(self, "bench:town:"+str(spec.pos), Transform3D.IDENTITY, 0.8, 2.7, true)
	if spec.has("bar"):
		_bar_service()
		if not Net.is_server(): _furnish_bar()
	if spec.has("colliders"):
		var walls := StaticBody3D.new()
		walls.collision_layer = Player.OBSTACLE_LAYER
		walls.collision_mask = 0
		for c: Dictionary in spec.colliders:
			var wall := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(float(c.size[0]), float(c.size[1]), float(c.size[2]))
			wall.shape = box
			wall.position = Vector3(float(c.offset[0]), float(c.offset[1]), float(c.offset[2]))
			wall.rotation.y = float(c.get("yaw", 0.0))
			walls.add_child(wall)
		add_child(walls)
		return
	if spec.solid_size == Vector3.ZERO: return  # floors (pads, plazas) bring their own
	var body := StaticBody3D.new()
	body.collision_layer = Player.OBSTACLE_LAYER
	body.collision_mask = 0
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = spec.solid_size
	collider.shape = shape
	collider.position = spec.get("solid_offset", Vector3(0, shape.size.y * 0.5, 0))
	body.add_child(collider)
	add_child(body)


## What you can use at a town bar, on every peer: the beer taps, a stool in
## front of each, and a spot on the counter beside it for your mug. Portable
## keys, so the server finds them even where only clients draw the bar.
func _bar_service() -> void:
	var bar: Dictionary = spec.bar
	var x: float = bar.counter_x
	var length: float = maxf(1.6, float(bar.length))
	var id := "townbar:%d:%d" % [roundi(float(spec.pos.x)), roundi(float(spec.pos.z))]
	var service := Node3D.new()
	service.name = "BarService"
	add_child(service)
	for k in 3:
		var z := -0.3 - length * 0.3 + k * length * 0.3
		var portable := {portable = true}
		LeisureFurniture.target(service, "%s:tap%d" % [id, k], "tap", Transform3D(Basis.IDENTITY, Vector3(x + 0.2, 1.3, z)), "beer", portable)
		LeisureFurniture.target(service, "%s:mug%d" % [id, k], "table", Transform3D(Basis.IDENTITY, Vector3(x + 0.3, 1.16, z + length * 0.12)), "beer", portable)
		# The stool faces the counter (-X); you stand up behind it.
		LeisureFurniture.target(service, "%s:stool%d" % [id, k], "seat", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x + 0.85, 0, z)), "beer",
			{portable = true, seat_height = 0.76, stand = Vector3(0, 0.05, 0.95)})


## A town bar inside a walk-in house: a counter along the left wall with beer
## taps and bottles, the keeper behind it (a TownNPC), stools in front, a
## warm lamp. House space; the counter is solid.
func _furnish_bar() -> void:
	var bar: Dictionary = spec.bar
	var holder := Node3D.new()
	holder.name = "Bar"
	add_child(holder)
	var art := NexusStation.Brush.new(holder, false, 120.0)
	var x: float = bar.counter_x
	var length: float = maxf(1.6, float(bar.length))
	var wood := Color("5a3420")
	art.box(Vector3(x, 0.55, -0.3), Vector3(0.7, 1.1, length), wood, true)
	art.box(Vector3(x, 1.12, -0.3), Vector3(0.85, 0.06, length + 0.15), Color("7a4a2a"))
	# Taps and a row of bottles on the counter.
	for k in 3:
		var z := -0.3 - length * 0.3 + k * length * 0.3
		art.box(Vector3(x, 1.32, z), Vector3(0.08, 0.34, 0.08), Color("c8a050"), false, 0.4)
		art.box(Vector3(x + 0.12, 1.45, z), Vector3(0.2, 0.05, 0.05), Color("c8a050"))
	var bottles := [Color("3a7a3a"), Color("8a3a2a"), Color("d0a040"), Color("3a5a8a")]
	for k in 6:
		art.box(Vector3(x - 0.15, 1.27, -0.3 - length * 0.42 + k * length * 0.12), Vector3(0.09, 0.24, 0.09), bottles[k % 4], false, 0.15)
	# Stools along the front of the counter.
	for k in 3:
		var z := -0.3 - length * 0.3 + k * length * 0.3
		art.round_part(Vector3(x + 0.85, 0.35, z), 0.06, 0.7, Color("3a2418"))
		art.round_part(Vector3(x + 0.85, 0.72, z), 0.24, 0.08, Color("8a3a2a"))
	# A barrel by the door and the lamp over the counter.
	art.round_part(Vector3(x, 0.45, -0.3 - length * 0.5 - 0.6), 0.4, 0.9, Color("6a4428"), true)
	art.box(Vector3(x + 0.3, 2.6, -0.3), Vector3(0.25, 0.12, length * 0.7), Color("ffc27a"), false, 1.6)
	art.finish()
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("ffb36a")
	lamp.light_energy = 1.4
	lamp.omni_range = 7.0
	lamp.position = Vector3(x + 0.6, 2.4, -0.3)
	holder.add_child(lamp)
