class_name PetYardFence
extends Node3D
## The fellowship Pet Yard: the plot's own white picket fence round a lawn
## (painted the Fence colour), a picket gate at the front that swings open
## as you come up, the food bowl and training posts, and the add-ons the
## fellowship bought for it (Pets page of the House screen, catalogue
## `pet_addons`), each standing in its own place. The Hatching Station is the
## yard's one thing to use: hatch an egg, or look after your pets.

const ART := "res://props/fellowship/"
const PIECE := 2.0
const GATE_WIDTH := 2.0
const HEIGHT := 1.25
## Where each add-on stands, as a share of the yard's half size (x, z), and its turn.
const SPOTS := {hatching_station = [-1.0, 1.6, 0.7, 0.0], feeding_trough = [-1.0, 1.6, -1.0, 1.1],
		toy_ball = [0.3, 0.0, 0.25, 0.0], pet_house = [1.0, -1.6, -1.0, 1.6], scratching_post = [-1.0, 1.2, 0.1, 0.0]}
const ASSETS := {hatching_station = "res://props/pets/hatching_nest", feeding_trough = ART + "yard_trough",
		toy_ball = ART + "yard_ball", pet_house = ART + "yard_pet_house", scratching_post = ART + "yard_scratcher"}
const FOOTPRINTS := {hatching_station = Vector2(1.6, 1.6), feeding_trough = Vector2(1.6, 0.7), toy_ball = Vector2(0.5, 0.5),
		pet_house = Vector2(1.7, 1.8), scratching_post = Vector2(0.8, 0.8)}

var level := 1
var full := Vector2(14, 24)
var size := Vector2.ZERO
var addons: Array = []
var _pets: Array = []
var _residents: PetYardPets
var _fellowship_id := 0
var _gate: Node3D
var _gate_shape: CollisionShape3D
var _gate_open := false
var _swing := 0.0


func _init(p_level: int, anchor: Array, pets: Array = [], p_addons: Array = []) -> void:
	level = clampi(p_level, 1, 5)
	if anchor.size() >= 6: full = Vector2(float(anchor[4]), float(anchor[5]))
	_pets = pets.duplicate(true)
	addons = p_addons.duplicate()
	size = yard_size(level, full)


static func yard_size(lvl: int, footprint: Vector2) -> Vector2:
	var share := clampf(0.5 + 0.125 * (lvl - 1), 0.5, 1.0)
	# Round down so a nonstandard anchor never exceeds its reserved lawn.
	return Vector2(maxf(4.0, floorf(footprint.x * share / PIECE) * PIECE),
		maxf(4.0, floorf(footprint.y * share / PIECE) * PIECE))


static func training_post_position(index: int, yard: Vector2) -> Vector3:
	return Vector3(yard.x * 0.5 - 1.0, 0, (index - 1.5) * 1.6)


## Where add-on `id` stands in a yard of `yard` size (the yard's own space).
static func addon_position(id: String, yard: Vector2) -> Vector3:
	var s: Array = SPOTS.get(id, [0.0, 0.0, 0.0, 0.0])
	var half := yard * 0.5
	return Vector3(half.x * float(s[0]) + float(s[1]), 0, half.y * float(s[2]) + float(s[3]))


func _ready() -> void:
	if Net.is_server(): return
	var half := size * 0.5
	_side(Vector2(-half.x, -half.y), Vector2(half.x, -half.y))
	_side(Vector2(-half.x, -half.y), Vector2(-half.x, half.y))
	_side(Vector2(half.x, -half.y), Vector2(half.x, half.y))
	_side(Vector2(-half.x, half.y), Vector2(-GATE_WIDTH * 0.5, half.y))
	_side(Vector2(GATE_WIDTH * 0.5, half.y), Vector2(half.x, half.y))
	for x in [-half.x, half.x]:
		for z in [-half.y, half.y]: _batch("fence_picket_post", Vector3(x, 0, z), 0.0)
	for x in [-GATE_WIDTH * 0.5, GATE_WIDTH * 0.5]: _batch("fence_picket_post", Vector3(x, 0, half.y), 0.0, Vector3.ONE * 1.15)
	_flush()
	_colliders(half)
	_make_gate(half)
	var bowl := Vector3(-half.x + 1.5, 0, -half.y + 3.1)
	_prop("res://props/pets/food_bowl", bowl)
	var obstacles: Array[Rect2] = [Rect2(Vector2(bowl.x, bowl.z) - Vector2.ONE * 0.35, Vector2.ONE * 0.7)]
	for id: String in SPOTS:
		if not id in addons: continue
		var at := addon_position(id, size)
		_prop(str(ASSETS[id]), at, PI if id == "pet_house" else 0.0, 0.8 if id == "hatching_station" else 1.0)
		var foot: Vector2 = FOOTPRINTS[id]
		obstacles.append(Rect2(Vector2(at.x, at.z) - foot * 0.5, foot))
		if id == "hatching_station": _hatchery(at)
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


# --- The fence and its gate ------------------------------------------------------------

var _batches := {}


func _side(a: Vector2, b: Vector2) -> void:
	var length := a.distance_to(b)
	var count := maxi(1, roundi(length / PIECE))
	var step := (b - a) / count
	var yaw := -atan2(step.y, step.x)
	for i in count:
		var at := a + step * (i + 0.5)
		_batch("fence_picket_section", Vector3(at.x, 0, at.y), yaw, Vector3(step.length() / 1.8, 1, 1))
		if i > 0:
			var p := a + step * i
			_batch("fence_picket_post", Vector3(p.x, 0, p.y), 0.0)


func _batch(asset: String, at: Vector3, yaw: float, scale := Vector3.ONE) -> void:
	if not _batches.has(asset): _batches[asset] = []
	_batches[asset].append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(scale), at))


func _flush() -> void:
	var color := _fence_color()
	for asset: String in _batches:
		var piece := PlotFence.art(asset)
		for part: String in piece.meshes:
			var mesh: Mesh = piece.meshes[part]
			if mesh == null or mesh.get_surface_count() == 0: continue
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = mesh
			multi.instance_count = _batches[asset].size()
			for i in multi.instance_count: multi.set_instance_transform(i, _batches[asset][i] * piece.offset)
			var node := MultiMeshInstance3D.new()
			node.multimesh = multi
			node.material_override = VoxModel.glow_material() if part == "glow" else VoxModel.material()
			if part == "paint": node.set_instance_shader_parameter("tint", color)
			node.visibility_range_end = 160.0
			add_child(node)
	_batches.clear()


func _colliders(half: Vector2) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Player.OBSTACLE_LAYER
	body.collision_mask = 0
	add_child(body)
	for seg: Array in [[Vector2(-half.x, -half.y), Vector2(half.x, -half.y)], [Vector2(-half.x, -half.y), Vector2(-half.x, half.y)],
			[Vector2(half.x, -half.y), Vector2(half.x, half.y)], [Vector2(-half.x, half.y), Vector2(-GATE_WIDTH * 0.5, half.y)],
			[Vector2(GATE_WIDTH * 0.5, half.y), Vector2(half.x, half.y)]]:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(absf(b.x - a.x) + 0.3, HEIGHT, absf(b.y - a.y) + 0.3)
		shape.shape = box
		shape.position = Vector3((a.x + b.x) * 0.5, HEIGHT * 0.5, (a.y + b.y) * 0.5)
		body.add_child(shape)
	_gate_shape = CollisionShape3D.new()
	var gate_box := BoxShape3D.new()
	gate_box.size = Vector3(GATE_WIDTH, HEIGHT, 0.3)
	_gate_shape.shape = gate_box
	_gate_shape.position = Vector3(0, HEIGHT * 0.5, half.y)
	body.add_child(_gate_shape)


## One picket leaf hung on the left post; it opens by itself as you come up.
func _make_gate(half: Vector2) -> void:
	var piece := PlotFence.art("fence_picket_gate")
	_gate = Node3D.new()
	_gate.position = Vector3(-GATE_WIDTH * 0.5, 0, half.y)
	add_child(_gate)
	var color := _fence_color()
	for part: String in piece.meshes:
		var mesh: Mesh = piece.meshes[part]
		if mesh == null or mesh.get_surface_count() == 0: continue
		var leaf := MeshInstance3D.new()
		leaf.mesh = mesh
		leaf.transform = piece.offset
		leaf.material_override = VoxModel.glow_material() if part == "glow" else VoxModel.material()
		if part == "paint": leaf.set_instance_shader_parameter("tint", color)
		_gate.add_child(leaf)


func _process(delta: float) -> void:
	if not is_instance_valid(_gate): return
	var player := get_tree().get_first_node_in_group("local_player") as Node3D
	var near := player != null and player.global_position.distance_to(to_global(Vector3(0, 0, size.y * 0.5))) < 2.6
	if near != _gate_open:
		_gate_open = near
		_gate_shape.disabled = near
		GameAudio.play("fellowship.gate_open" if near else "fellowship.gate_close", _gate.global_position, {cooldown = 0.3})
	_swing = move_toward(_swing, 1.0 if _gate_open else 0.0, delta * 2.2)
	# It swings into the yard.
	_gate.rotation.y = deg_to_rad(95.0) * smoothstep(0.0, 1.0, _swing)


# --- The Hatching Station ----------------------------------------------------------------

func _hatchery(at: Vector3) -> void:
	var target := HatchTarget.new()
	target.yard = self
	target.position = at + Vector3.UP * 0.6
	target.title = "Hatching Station"
	target.reach = 3.0
	target.instant = true
	target.options = [{text = "Hatch an egg"}, {text = "Your pets"}]
	add_child(target)


class HatchTarget:
	extends InteractionTarget
	var yard: PetYardFence
	var _known := {}
	var _waiting := 0.0

	func available(player: Node3D) -> bool:
		return super.available(player) and yard._fellowship_id > 0 \
			and int(FellowshipClient.view.get("id", 0)) == yard._fellowship_id

	func refresh(_player: Node3D) -> void:
		var stats: PlayerStats = _player.get("stats") if _player else null
		var eggs := FellowshipServer.count_of(stats, "pet_egg") if stats else 0
		description = "%d Pet Egg%s in your bags" % [eggs, "" if eggs == 1 else "s"] if eggs > 0 else "No Pet Eggs in your bags"

	func choose(player: Node3D, index: int) -> bool:
		if not available(player): return false
		if index == 1:
			PetPanel.open_for(player.get_tree().root.get_node_or_null("Main"))
			return false
		var stats: PlayerStats = player.get("stats")
		if stats == null or FellowshipServer.count_of(stats, "pet_egg") <= 0:
			_toast(player, "You need a Pet Egg. The Pet Store in the Pet Yard sells them.")
			GameAudio.play("ui.error", Vector3.INF, {cooldown = 0.3})
			return false
		_known.clear()
		for pet: Dictionary in PetsClient.state.get("pets", []): _known[int(pet.id)] = true
		_waiting = 6.0
		set_process(true)
		PetsClient.hatch()
		return false

	func _ready() -> void:
		super._ready()
		set_process(false)

	func _process(delta: float) -> void:
		_waiting -= delta
		for pet: Dictionary in PetsClient.state.get("pets", []):
			if _known.has(int(pet.id)): continue
			set_process(false)
			GameAudio.play("fellowship.hatch", global_position, {cooldown = 0.5})
			var name := str(pet.get("name", PetDefs.SPECIES.get(str(pet.get("species", "")), {}).get("name", "A pet")))
			FellowshipCelebration.play(get_tree().root, "HATCHED", "%s has joined you." % name, Color("8fe39a"))
			return
		if _waiting <= 0.0: set_process(false)

	func _toast(player: Node3D, text: String) -> void:
		var main := player.get_tree().root.get_node_or_null("Main")
		if main and "hud" in main and main.hud: main.hud.toasts.push(text, UIStyle.TEXT, 3.0)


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


func _fence_color() -> Color:
	var ancestor := get_parent()
	while ancestor != null:
		if ancestor is FellowshipHouse: return FellowshipCatalog.cosmetic_color({cosmetics = ancestor.wire.get("cosmetics", {})}, "fence")
		ancestor = ancestor.get_parent()
	return Color.WHITE


func _prop(asset: String, at: Vector3, yaw := 0.0, scale := 1.0) -> void:
	add_child(VillageHouse.new().setup({asset = asset, pos = at, yaw = yaw, solid_size = Vector3.ZERO, scale = scale}))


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
