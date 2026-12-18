class_name PetYardPets
extends Node3D
## Account pet displays. PetFollower supplies the voxel rigs, species gaits
## and rarity effects. No AI, collisions or combat run on the server.
const MARGIN := 0.85
var _capacity := 0
var _bounds := Rect2()
var _bowl := Vector3.ZERO
var _obstacles: Array[Rect2] = []
var _pets := {}
var _rng := RandomNumberGenerator.new()
var _elapsed := 0.0
var fellowship_id := 0


func _init(level: int, size: Vector2, bowl: Vector3, obstacles: Array[Rect2]) -> void:
	_capacity = int(FellowshipCatalog.level("pet_yard", level).get("pets", 0))
	_bounds = Rect2(-size * 0.5 + Vector2.ONE * MARGIN, size - Vector2.ONE * MARGIN * 2.0)
	_bowl = bowl
	for obstacle in obstacles: _obstacles.append(obstacle.grow(0.5))
	_rng.randomize()


func _ready() -> void:
	set_process(not Net.is_server())


func set_pets(records: Array) -> void:
	if Net.is_server(): return
	var keep := {}
	for raw: Variant in records:
		if keep.size() >= _capacity: break
		if not raw is Dictionary or not PetDefs.SPECIES.has(str(raw.get("species", ""))): continue
		var pet: Dictionary = raw.duplicate(true)
		var key := "%s:%s" % [pet.get("owner_id", 0), pet.get("id", 0)]
		if keep.has(key): continue
		keep[key] = true
		if _pets.has(key):
			var old: Dictionary = _pets[key].record
			if old.get("species") == pet.get("species") and old.get("rarity") == pet.get("rarity"):
				_pets[key].record = pet
				continue
			_pets[key].root.queue_free()
		var root := Node3D.new()
		root.position = _spot(Vector3.INF)
		root.rotation.y = _rng.randf() * TAU
		add_child(root)
		var visual := PetFollower.new(pet)
		root.add_child(visual)
		visual.set_process(false)
		visual.set_physics_process(false)
		var target := YardPetTarget.new()
		target.yard = self
		target.key = key
		target.instant = true
		target.reach = 2.8
		target.position.y = 0.5
		root.add_child(target)
		var label := Label3D.new()
		label.font = UIStyle.font()
		label.font_size = 24
		label.pixel_size = 0.009
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position.y = float(PetDefs.SPECIES[pet.species].height) + 1.0
		label.no_depth_test = false
		label.visible = false
		root.add_child(label)
		_pets[key] = {record = pet, root = root, visual = visual, goal = root.position,
			label = label, target = target, happy = 0.0,
			activity = "idle", arrival = "idle", pause = _rng.randf_range(0.5, 4.0), clock = _rng.randf() * TAU}
	for key: String in _pets.keys():
		if not keep.has(key):
			_pets[key].root.queue_free()
			_pets.erase(key)
	set_process(not _pets.is_empty())


func _clear(at: Vector3) -> bool:
	var point := Vector2(at.x, at.z)
	if not _bounds.has_point(point): return false
	for obstacle in _obstacles:
		if obstacle.has_point(point): return false
	return true


func _segment_clear(a: Vector3, b: Vector3) -> bool:
	var steps := maxi(1, ceili(a.distance_to(b) / 0.25))
	for i in steps + 1:
		if not _clear(a.lerp(b, float(i) / steps)): return false
	return true


func _spot(from: Vector3) -> Vector3:
	for attempt in 32:
		var point := _bounds.position + _bounds.size * Vector2(_rng.randf(), _rng.randf())
		var at := Vector3(point.x, 0, point.y)
		if _clear(at) and (not from.is_finite() or _segment_clear(from, at)): return at
	return from if from.is_finite() else Vector3.ZERO


func _choose(pet: Dictionary) -> void:
	var root: Node3D = pet.root
	var roll := _rng.randf()
	pet.arrival = "sniff" if roll < 0.35 else "sit" if roll < 0.65 else "idle"
	var bowl_spot := _bowl + Vector3(0, 0, 1.05)
	if roll < 0.22 and _segment_clear(root.position, bowl_spot):
		# One diner at a time; the others continue exploring.
		var occupied := false
		for other: Dictionary in _pets.values():
			if other != pet and (other.goal as Vector3).distance_to(bowl_spot) < 0.8: occupied = true
		pet.goal = _spot(root.position) if occupied else bowl_spot
		pet.arrival = "sniff" if occupied else "eat"
	else:
		pet.goal = _spot(root.position)
	pet.activity = "walk"


func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	_elapsed += delta
	var camera := get_viewport().get_camera_3d()
	var distance := camera.global_position.distance_to(global_position) if camera else 0.0
	if distance > 150.0:
		_elapsed = 0.0
		return
	var interval := 0.2 if distance > 65.0 else 0.08 if distance > 35.0 else 0.0
	if _elapsed < interval: return
	var step := minf(_elapsed, 0.25)
	_elapsed = 0.0
	for pet: Dictionary in _pets.values(): _step(pet, step)
	var actor := get_tree().get_first_node_in_group("local_player") as Node3D
	for pet: Dictionary in _pets.values():
		var label: Label3D = pet.label
		label.visible = is_instance_valid(actor) and actor.global_position.distance_squared_to(pet.root.global_position) < 100.0
		if label.visible:
			label.text = "%s - Lv %d%s" % [pet.record.get("name", "Pet"), int(pet.record.get("level", 1)),
				"\nTraining" if pet.record.get("training", false) else ""]


func _step(pet: Dictionary, delta: float) -> void:
	var root: Node3D = pet.root
	var visual: PetFollower = pet.visual
	pet.clock = float(pet.clock) + delta
	var moving := 0.0
	if pet.activity == "walk":
		var goal: Vector3 = pet.goal
		var direction := goal - root.position
		if direction.length() < 0.08:
			pet.activity = pet.arrival
			pet.pause = _rng.randf_range(2.0, 6.0)
		else:
			var gait := str(PetDefs.SPECIES[pet.record.species].gait)
			var speed := 0.45 if gait == "plod" else 0.7 if gait == "stomp" else 1.15
			if gait in ["hop", "leap", "squash"]:
				speed *= 0.3 + 0.7 * absf(sin(float(pet.clock) * 5.0))
			var next := root.position.move_toward(goal, speed * delta)
			if _clear(next):
				root.position = next
				root.rotation.y = lerp_angle(root.rotation.y, atan2(-direction.x, -direction.z), minf(1, delta * 5.0))
				moving = 0.8
			else:
				pet.activity = "idle"
				pet.pause = 1.0
	else:
		pet.pause = float(pet.pause) - delta
		if pet.activity == "eat":
			var direction := _bowl - root.position
			root.rotation.y = lerp_angle(root.rotation.y, atan2(-direction.x, -direction.z), minf(1, delta * 4.0))
		if pet.pause <= 0.0: _choose(pet)
	visual.animate_gait(moving, delta)
	pet.happy = maxf(0.0, float(pet.happy) - delta)
	visual.position.y = sin((1.0 - float(pet.happy) / 0.65) * PI) * 0.65 if float(pet.happy) > 0.0 else 0.0
	var sitting: bool = pet.activity == "sit"
	visual.scale = visual.scale.lerp(Vector3(1.06, 0.82, 1.06) if sitting else Vector3.ONE, minf(1, delta * 5.0))
	var sniffing: bool = pet.activity in ["sniff", "eat"]
	visual.rotation.x = lerpf(visual.rotation.x, -0.22 + sin(float(pet.clock) * 5.0) * 0.07 if sniffing else 0.0, minf(1, delta * 5.0))


func _pet(key: String) -> void:
	if not _pets.has(key) or float(_pets[key].happy) > 0.0: return
	var pet: Dictionary = _pets[key]
	pet.happy = 0.65
	pet.activity = "idle"
	pet.pause = 1.0
	# Three tiny voxel hearts share one transient mesh, with no particles,
	# lights, shadows or server nodes.
	var hearts := MeshInstance3D.new()
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var cells := [Vector2(-1, 1), Vector2(1, 1), Vector2(-2, 0), Vector2(-1, 0),
		Vector2(0, 0), Vector2(1, 0), Vector2(2, 0), Vector2(-1, -1), Vector2(0, -1), Vector2(1, -1), Vector2(0, -2)]
	for index in 3:
		for cell: Vector2 in cells:
			var center := Vector3((index - 1) * 0.35 + cell.x * 0.045, cell.y * 0.045, 0)
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				mesh.surface_add_vertex(center + Vector3(corner.x, corner.y, 0) * 0.0225)
	mesh.surface_end()
	hearts.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("ffa7bf")
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hearts.material_override = material
	hearts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pet.root.add_child(hearts)
	hearts.position.y = float(PetDefs.SPECIES[pet.record.species].height) + 0.6
	var tween := hearts.create_tween().set_parallel(true)
	tween.tween_property(hearts, "position:y", hearts.position.y + 0.8, 0.9)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.9)
	tween.chain().tween_callback(hearts.queue_free)


class YardPetTarget:
	extends InteractionTarget
	var yard: PetYardPets
	var key := ""
	var _foods: Array[String] = []

	func refresh(player: Node3D) -> void:
		if not yard._pets.has(key): return
		var pet: Dictionary = yard._pets[key].record
		title = str(pet.get("name", "Pet"))
		action_text = "Pet"
		options = [{text = "Pet"}]
		_foods.clear()
		if not pet.get("owner_online", false):
			action_text = "Pet - owner offline"
			options[0].text = action_text
			return
		if not player is Player or int(FellowshipClient.view.get("id", 0)) != yard.fellowship_id or int(pet.get("level", 1)) >= PetDefs.MAX_LEVEL: return
		for food: String in PetDefs.YARD_FOOD:
			for item: Item in (player as Player).stats.backpack:
				if item != null and item.id == food and not item.lent_to((player as Player).stats.account_id()):
					_foods.append(food)
					options.append({text = "Feed a treat" if food == "F_pet_treat" else "Feed a feast"})
					break

	func activate(player: Node3D) -> bool:
		return choose(player, 0)

	func choose(player: Node3D, index: int) -> bool:
		if not available(player) or not yard._pets.has(key): return false
		# The prompt refreshed the menu immediately before choosing. Retain its
		# mapping so a disappearing stack never changes a treat into a feast.
		if index == 0: yard._pet(key)
		elif index > 0 and index <= _foods.size():
			var pet: Dictionary = yard._pets[key].record
			PetsClient.yard_feed(int(pet.owner_id), int(pet.id), _foods[index - 1])
		return false
