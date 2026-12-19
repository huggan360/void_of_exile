extends Node3D
## A few pond ducks and instanced fireflies. No gameplay or pet ownership state.
var _world: FellowshipValleyWorld
var _ducks: Array = []
var _rng := RandomNumberGenerator.new()
var _motes: MultiMesh
var _time := 0.0
var _sounds: Array[Dictionary] = []


func build(world: FellowshipValleyWorld) -> void:
	_world = world
	_rng.seed = 81347
	world.queue_load_step(_populate)


func _populate() -> void:
	for i in 4:
		var duck := PetFollower.new({species = "duck", rarity = "common", name = "Valley Duck", level = 1}, null, _world)
		duck.position = _pond_spot()
		add_child(duck)
		duck.set_process(false)
		_ducks.append({node = duck, goal = duck.position, pause = _rng.randf_range(1, 4)})
	_motes = MultiMesh.new()
	_motes.transform_format = MultiMesh.TRANSFORM_3D
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 0.045
	_motes.mesh = cube
	_motes.instance_count = 28
	var glow := MultiMeshInstance3D.new()
	glow.multimesh = _motes
	glow.material_override = PetFollower.light_material(Color("dcf6a0"))
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.visibility_range_end = 65
	add_child(glow)
	_animate_motes()


func _pond_spot() -> Vector3:
	var angle := _rng.randf() * TAU
	var offset := Vector2(cos(angle), sin(angle)) * _rng.randf_range(0.1, 0.65) * FellowshipValleyWorld.POND_RADII
	var p := FellowshipValleyWorld.POND_CENTER + offset
	return Vector3(p.x, FellowshipValleyWorld.WATER_LEVEL + 0.08, p.y)


## TODO: add authored peaceful river and bird loop events to the audio manifest.
## This hook accepts GameAudio event ids when those assets are ready. Empty ids
## leave the normal world's ambience alone. Stop handles when the valley exits.
func configure_ambience(river_event := "", birds_event := "") -> void:
	for handle in _sounds: GameAudio.stop(handle, 0.3)
	_sounds.clear()
	for entry in [[river_event, Vector3(31, 0, -134)], [river_event, Vector3(-25, 0, 0)],
		[river_event, Vector3(28, 0, 38)], [birds_event, Vector3(0, 5, -3)]]:
		if str(entry[0]).is_empty(): continue
		_sounds.append(GameAudio.play(entry[0], entry[1], {loop = true, bus = "Ambience", fade = 2.0,
			max_distance = 36.0, volume_db = -15.0, priority = 0, fixed_pitch = true, cooldown = 0.0}))


func _animate_motes() -> void:
	for i in _motes.instance_count:
		var center := Vector3(-18, 1.7, -15) if i < 14 else Vector3(33, 1.5, 37)
		var phase := i * 2.399
		var p := center + Vector3(sin(phase + _time * 0.19) * (3 + i % 5),
			sin(phase * 2 + _time * 0.7) * 0.65, cos(phase + _time * 0.23) * (3 + i % 4))
		var scale := 0.45 + 0.55 * pow(sin(_time * 1.5 + phase) * 0.5 + 0.5, 2)
		_motes.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * scale), p))


func _process(delta: float) -> void:
	_time += delta
	if _motes != null: _animate_motes()
	for duck: Dictionary in _ducks:
		var node: PetFollower = duck.node
		var walking := 0.0
		if duck.pause > 0:
			duck.pause -= delta
			if duck.pause <= 0: duck.goal = _pond_spot()
		else:
			var offset: Vector3 = duck.goal - node.position
			if offset.length() < 0.15:
				duck.pause = _rng.randf_range(1.5, 5)
			else:
				node.position = node.position.move_toward(duck.goal, delta * 0.55)
				node.rotation.y = lerp_angle(node.rotation.y, atan2(-offset.x, -offset.z), minf(1, delta * 3))
				walking = 0.35
		node.animate_gait(walking, delta)


func _exit_tree() -> void:
	for handle in _sounds: GameAudio.stop(handle, 0.2)
