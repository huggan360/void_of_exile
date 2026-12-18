class_name PetYardFence
extends Node3D
## Post centres define the perimeter. Panels end at the post faces, so each
## corner has exactly one post. Repeated voxel parts use MultiMesh batches.
const ART := "res://props/fellowship/"
const PIECE := 2.0
const POST_WIDTH := 0.2
const GATE_WIDTH := 2.0

var level := 1
var full := Vector2(14, 24)
var size := Vector2.ZERO
var _pets: Array = []
var _residents: PetYardPets
var _fellowship_id := 0
var _batches := {}
static var _art_cache := {}


func _init(p_level: int, anchor: Array, pets: Array = []) -> void:
	level = clampi(p_level, 1, 5)
	if anchor.size() >= 6: full = Vector2(float(anchor[4]), float(anchor[5]))
	_pets = pets.duplicate(true)
	size = yard_size(level, full)


static func yard_size(lvl: int, footprint: Vector2) -> Vector2:
	var share := clampf(0.5 + 0.125 * (lvl - 1), 0.5, 1.0)
	# Round down so a nonstandard anchor never exceeds its reserved lawn.
	return Vector2(maxf(4.0, floorf(footprint.x * share / PIECE) * PIECE),
		maxf(4.0, floorf(footprint.y * share / PIECE) * PIECE))


static func training_post_position(index: int, yard: Vector2) -> Vector3:
	return Vector3(yard.x * 0.5 - 1.0, 0, (index - 1.5) * 1.6)


func _ready() -> void:
	if Net.is_server(): return
	var half := size * 0.5
	_edge(Vector2(-half.x, -half.y), Vector2(half.x, -half.y))
	_edge(Vector2(-half.x, -half.y), Vector2(-half.x, half.y))
	_edge(Vector2(half.x, -half.y), Vector2(half.x, half.y))
	# The centred gate includes its own two lantern posts and faces +Z.
	_edge(Vector2(-half.x, half.y), Vector2(-GATE_WIDTH * 0.5, half.y))
	_edge(Vector2(GATE_WIDTH * 0.5, half.y), Vector2(half.x, half.y))
	_batch("pet_yard_gate", Vector3(0, 0, half.y), 0.0)
	for x in [-half.x, half.x]:
		for z in [-half.y, half.y]: _batch("yard_corner", Vector3(x, 0, z), 0.0)
	_flush_batches()
	var bowl := Vector3(-half.x + 1.5, 0, -half.y + 3.1)
	_prop("res://props/pets/food_bowl", bowl)
	var obstacles: Array[Rect2] = [Rect2(Vector2(bowl.x, bowl.z) - Vector2.ONE * 0.35, Vector2.ONE * 0.7)]
	if level >= 2:
		_furnish("yard_trough", Vector3(-half.x + 1.6, 0, -half.y + 1.1), Vector2(1.6, 0.7), obstacles)
	if level >= 3:
		_furnish("yard_pet_house", Vector3(half.x - 1.6, 0, -half.y + 1.6), Vector2(1.7, 1.8), obstacles, PI)
	if level >= 4:
		_furnish("yard_scratcher", Vector3(-half.x + 1.2, 0, half.y * 0.1), Vector2(0.8, 0.8), obstacles)
	if level >= 5:
		_furnish("yard_ball", Vector3(half.x * 0.3, 0, half.y * 0.25), Vector2(0.5, 0.5), obstacles)
	for index in level - 1:
		var at := training_post_position(index, size)
		_training_post(index, at)
		obstacles.append(Rect2(Vector2(at.x, at.z) - Vector2.ONE * 0.4, Vector2.ONE * 0.8))
	_path(bowl, Vector3(0, 0, half.y - 0.5))
	_residents = PetYardPets.new(level, size, bowl, obstacles)
	add_child(_residents)
	# House.apply retains unchanged constructions. Fresh plot wires update
	# residents without rebuilding this fence or resetting their wandering.
	var ancestor := get_parent()
	while ancestor != null:
		if ancestor is FellowshipHouse:
			_fellowship_id = int(ancestor.wire.get("fellowship_id", 0))
			_pets = ancestor.wire.get("pets", _pets)
			break
		ancestor = ancestor.get_parent()
	_residents.fellowship_id = _fellowship_id
	_residents.set_pets(_pets)
	if _fellowship_id != 0: FellowshipClient.events.plot.connect(_on_plot)


func _on_plot(_realm: String, _index: int, wire: Variant) -> void:
	if wire is Dictionary and int(wire.get("fellowship_id", 0)) == _fellowship_id:
		_residents.set_pets(wire.get("pets", []))


func _training_post(index: int, at: Vector3) -> void:
	var root := Node3D.new()
	root.position = at
	add_child(root)
	# A small faceted voxel prop: one shared wood material, three boxes.
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("87704e")
	wood.roughness = 1.0
	for part in [[Vector3(0, 0.5, 0), Vector3(0.25, 1, 0.25)],
		[Vector3(0, 0.85, 0), Vector3(0.9, 0.2, 0.2)],
		[Vector3(0, 0.1, 0), Vector3(0.65, 0.2, 0.6)]]:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[1]
		mesh.mesh = box
		mesh.position = part[0]
		mesh.material_override = wood
		mesh.visibility_range_end = 100.0
		root.add_child(mesh)
	var target := TrainingTarget.new()
	target.yard = self
	target.post = index
	target.title = "Training post"
	target.action_text = "Train pets"
	target.instant = true
	target.position.y = 0.7
	target.reach = 3.5
	root.add_child(target)


class TrainingTarget:
	extends InteractionTarget
	var yard: PetYardFence
	var post := 0

	func available(player: Node3D) -> bool:
		return super.available(player) and yard._fellowship_id > 0 \
			and int(FellowshipClient.view.get("id", 0)) == yard._fellowship_id

	func activate(player: Node3D) -> bool:
		if available(player) and player is Player:
			PetTrainingDialog.open_for(player as Player, self, post, yard.level)
		return false


func _edge(a: Vector2, b: Vector2) -> void:
	var length := a.distance_to(b)
	var count := ceili(length / PIECE)
	var step := (b - a) / count
	var yaw := -atan2(step.y, step.x)
	for i in count:
		var at := a + step * (i + 0.5)
		var variant := "pet_fence" if i % 2 == 0 else "yard_rail_b"
		_batch(variant, Vector3(at.x, 0, at.y), yaw, (step.length() - POST_WIDTH) / (PIECE - POST_WIDTH))
		if i > 0:
			var post := a + step * i
			_batch("yard_post", Vector3(post.x, 0, post.y), 0.0)


func _batch(asset: String, at: Vector3, yaw: float, width := 1.0) -> void:
	if not _batches.has(asset): _batches[asset] = []
	_batches[asset].append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(width, 1, 1)), at))


func _flush_batches() -> void:
	for asset: String in _batches:
		var folder := ART + asset
		if not _art_cache.has(asset):
			var rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/rig.json"))
			var frame: Array = rig.parts.body.frame_min
			var unit := float(rig.voxel_size)
			_art_cache[asset] = {offset = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * unit),
				Vector3(frame[0], frame[1], frame[2]) * unit), meshes = [
				VoxModel.load_mesh(folder + "/body.vox"),
				VoxModel.load_mesh(folder + "/body_glow.vox") if FileAccess.file_exists(folder + "/body_glow.vox") or ResourceLoader.exists(folder + "/body_glow.vox") else null]}
		var art: Dictionary = _art_cache[asset]
		for part in 2:
			if art.meshes[part] == null or art.meshes[part].get_surface_count() == 0: continue
			var batch := MultiMeshInstance3D.new()
			batch.name = asset + ("Glow" if part == 1 else "")
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = art.meshes[part]
			multi.instance_count = _batches[asset].size()
			for i in multi.instance_count: multi.set_instance_transform(i, _batches[asset][i] * art.offset)
			batch.multimesh = multi
			batch.material_override = VoxModel.material() if part == 0 else VoxModel.glow_material()
			batch.visibility_range_end = 160.0
			# White pickets painted the fellowship's fence colour, like its plot fence.
			if part == 0: batch.set_instance_shader_parameter("tint", _fence_color())
			add_child(batch)
	_batches.clear()


func _fence_color() -> Color:
	var ancestor := get_parent()
	while ancestor != null:
		if ancestor is FellowshipHouse: return FellowshipCatalog.cosmetic_color({cosmetics = ancestor.wire.get("cosmetics", {})}, "fence")
		ancestor = ancestor.get_parent()
	return Color.WHITE


func _prop(asset: String, at: Vector3, yaw := 0.0) -> void:
	add_child(VillageHouse.new().setup({asset = asset, pos = at, yaw = yaw, solid_size = Vector3.ZERO}))


func _furnish(asset: String, at: Vector3, footprint: Vector2, obstacles: Array[Rect2], yaw := 0.0) -> void:
	_prop(ART + asset, at, yaw)
	obstacles.append(Rect2(Vector2(at.x, at.z) - footprint * 0.5, footprint))


func _path(bowl: Vector3, gate: Vector3) -> void:
	# One flat ribbon with feathered edges, no lights, textures or shadow draw.
	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.7, bowl.distance_to(gate) + 1.1)
	mesh.mesh = plane
	mesh.position = (bowl + gate) * 0.5 + Vector3.UP * 0.02
	mesh.rotation.y = atan2(gate.x - bowl.x, gate.z - bowl.z)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.visibility_range_end = 100.0
	var material := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = "shader_type spatial; render_mode blend_mix, depth_draw_never, cull_disabled; void fragment() { vec2 p = abs(UV * 2.0 - 1.0); float edge = (1.0 - smoothstep(0.35, 1.0, p.x)) * (1.0 - smoothstep(0.7, 1.0, p.y)); ALBEDO = vec3(0.27, 0.21, 0.12); ROUGHNESS = 1.0; ALPHA = edge * 0.32; }"
	material.shader = shader
	mesh.material_override = material
	add_child(mesh)
