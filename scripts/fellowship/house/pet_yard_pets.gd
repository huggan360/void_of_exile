class_name PetYardPets
extends Node3D
## Decorative account pets. PetFollower supplies the voxel rigs, species gaits
## and rarity effects. No AI, collisions or combat run on the server.
const MARGIN := 0.85
var _capacity := 0
var _bounds := Rect2()
var _bowl := Vector3.ZERO
var _obstacles: Array[Rect2] = []
var _pets := {}
var _rng := RandomNumberGenerator.new()
var _elapsed := 0.0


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
		_pets[key] = {record = pet, root = root, visual = visual, goal = root.position,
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
	var sitting: bool = pet.activity == "sit"
	visual.scale = visual.scale.lerp(Vector3(1.06, 0.82, 1.06) if sitting else Vector3.ONE, minf(1, delta * 5.0))
	var sniffing: bool = pet.activity in ["sniff", "eat"]
	visual.rotation.x = lerpf(visual.rotation.x, -0.22 + sin(float(pet.clock) * 5.0) * 0.07 if sniffing else 0.0, minf(1, delta * 5.0))
