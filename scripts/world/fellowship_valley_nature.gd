extends Node3D
## Surface trees with near/far MultiMeshes, and streamed 24 m flora chunks.
const CHUNK := 24
const REACH := 76.0
var _world: FellowshipValleyWorld
var _chunks := {}
var _pending: Array[Vector2i] = []
var _cell := Vector2i(999, 999)
var _pushers := PackedVector4Array()
var _mountain_surface: SurfaceTool


func build(world: FellowshipValleyWorld) -> void:
	_world = world
	_pushers.resize(24)
	world.queue_load_step(_trees)
	world.queue_load_step(_mountains)
	_stream(world.spawn_point)


func _trees() -> void:
	var groups := {}
	var body := StaticBody3D.new()
	body.collision_layer = Player.OBSTACLE_LAYER
	body.collision_mask = 0
	add_child(body)
	for tree: Dictionary in FellowshipValleyWorld._trees:
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.9 * tree.scale, 3, 0.9 * tree.scale)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = tree.pos + Vector3.UP * 1.5
		body.add_child(collider)
		if not groups.has(tree.kind): groups[tree.kind] = []
		groups[tree.kind].append(Transform3D(Basis(Vector3.UP, tree.yaw).scaled(Vector3.ONE * tree.scale), tree.pos))
	for kind: String in groups: _world.queue_load_step(_tree_kind.bind(kind, groups[kind]))


func _tree_kind(kind: String, transforms: Array) -> void:
	var prefab := ObstacleLibrary.get_prefab("surface/" + kind)
	var biome := Biomes.get_biome(Biomes.WOODS)
	var meshes := prefab.meshes_for(biome)
	for i in 2:
		if meshes[i] == null: continue
		var local := Transform3D(Basis.from_scale(Vector3.ONE * prefab.voxel_size), prefab.mesh_offset())
		_multi(meshes[i], transforms, local, VoxModel.glow_material() if i else VoxModel.material(), 0, 100)
	var far_local := Transform3D(Basis.from_scale(Vector3.ONE * prefab.voxel_size * 2), prefab.mesh_offset() - Vector3.ONE * prefab.voxel_size)
	_multi(prefab.lod_mesh_for(biome), transforms, far_local, VoxModel.material(), 94, 480)


func _multi(mesh: Mesh, transforms: Array, local: Transform3D, mat: Material, begin: float, end: float) -> void:
	if mesh == null: return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size(): mm.set_instance_transform(i, transforms[i] * local)
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	node.visibility_range_begin = begin
	node.visibility_range_end = end
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)


func _mountains() -> void:
	# Keep the enclosing skyline visible beyond the player's voxel streaming range.
	# Build in small load steps, then combine the ring into a single draw call.
	_mountain_surface = SurfaceTool.new()
	_mountain_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in range(-176, 176, 16):
		for x in range(-176, 176, 16):
			if maxf(absf(x + 8), absf(z + 8)) < 120: continue
			_world.queue_load_step(_mountain_tile.bind(x, z))
	_world.queue_load_step(_finish_mountains)


func _mountain_tile(x: int, z: int) -> void:
	for j in range(z, z + 16, 2):
		for i in range(x, x + 16, 2):
			for d in [Vector2i(0, 0), Vector2i(2, 2), Vector2i(2, 0), Vector2i(0, 0), Vector2i(0, 2), Vector2i(2, 2)]:
				var px: int = i + d.x
				var pz: int = j + d.y
				_mountain_surface.set_color(_world.map_color(px, pz))
				_mountain_surface.add_vertex(Vector3(px, _world.ground_height(px, pz) - 0.25, pz))


func _finish_mountains() -> void:
	_mountain_surface.generate_normals()
	var node := MeshInstance3D.new()
	node.name = "DistantMountains"
	node.mesh = _mountain_surface.commit()
	_mountain_surface = null
	# Same camera-distance clipping pattern as shaders/far_terrain.gdshader.
	var shader := Shader.new()
	shader.code = "shader_type spatial; varying vec2 world_xz; void vertex() { world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; } void fragment() { if (distance(world_xz, CAMERA_POSITION_WORLD.xz) < 100.0) { discard; } ALBEDO = COLOR.rgb; ROUGHNESS = 0.95; SPECULAR = 0.2; }"
	var mat := ShaderMaterial.new()
	mat.shader = shader
	node.material_override = mat
	node.visibility_range_end = 700
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _stream(at: Vector3) -> void:
	var cell := Vector2i(floori(at.x / CHUNK), floori(at.z / CHUNK))
	if cell == _cell: return
	_cell = cell
	_pending.clear()
	for z in range(cell.y - 4, cell.y + 5):
		for x in range(cell.x - 4, cell.x + 5):
			var key := Vector2i(x, z)
			if x * CHUNK >= 176 or z * CHUNK >= 176 or (x + 1) * CHUNK <= -176 or (z + 1) * CHUNK <= -176: continue
			if Vector2((x + 0.5) * CHUNK - at.x, (z + 0.5) * CHUNK - at.z).length() > REACH + 16: continue
			if not _chunks.has(key): _pending.append(key)
	_pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - cell).length_squared() < (b - cell).length_squared())
	for key: Vector2i in _chunks.keys():
		if (key - cell).length() > 5.5:
			_chunks[key].queue_free()
			_chunks.erase(key)


func _flora(key: Vector2i) -> void:
	var groups := {}
	# Density and sample count stay below the Pet Yard's 0.7 m sampling.
	for j in 28:
		for i in 28:
			var gx := key.x * 28 + i
			var gz := key.y * 28 + j
			var x := key.x * CHUNK + (i + SurfaceMap.hash01(gx, gz, 501)) * CHUNK / 28.0
			var z := key.y * CHUNK + (j + SurfaceMap.hash01(gx, gz, 502)) * CHUNK / 28.0
			if maxf(absf(x), absf(z)) >= 158: continue
			if not FellowshipValleyWorld.scenery_open(x, z, 0.5): continue
			var c := FellowshipValleyWorld.column(x, z)
			if c.x > 150 or c.y in [SurfaceBlocks.MOSS_ROCK, SurfaceBlocks.SNOW_FINE]: continue
			var pick := SurfaceMap.hash01(gx, gz, 503)
			var h := SurfaceMap.hash01(gx, gz, 504)
			var kind := "tuft_%d" % (int(h * 3) % 3)
			if pick < 0.22: kind = ["flower_yellow", "flower_white", "flower_pink", "flower_blue", "flower_red", "flower_purple"][int(h * 6) % 6]
			elif pick < 0.3: kind = "fern" if c.y == SurfaceBlocks.FOREST_FLOOR else "clover"
			elif pick < 0.34: kind = "vox:surface/bush_flower"
			elif pick < 0.37: kind = "vox:surface/bush_green"
			elif pick < 0.38: kind = "vox:surface/rock_mossy"
			elif pick > 0.8: continue
			if not groups.has(kind): groups[kind] = []
			groups[kind].append([Vector3(x, c.x * 0.25, z), h * TAU, 0.8 + h * 0.35, Color.WHITE])
	# Four compact flower beds on the Green, explicitly outside the plot pads.
	for p in [Vector3(-12, 0.85, -1), Vector3(12, 0.85, 0), Vector3(-5, 0.85, -13), Vector3(5, 0.85, -13)]:
		if Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK)) != key: continue
		for j in 4:
			for i in 4:
				var kind: String = ["flower_pink", "flower_white", "flower_blue"][(i + j) % 3]
				if not groups.has(kind): groups[kind] = []
				groups[kind].append([p + Vector3(i * 0.55 - 0.8, 0, j * 0.55 - 0.8), 0.0, 1.1, Color.WHITE])
	var root := Node3D.new()
	root.name = "Flora_%d_%d" % [key.x, key.y]
	add_child(root)
	SurfaceFlora.build(root, groups)
	_chunks[key] = root


func is_stream_ready() -> bool:
	return _pending.is_empty()


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null: return
	_stream(camera.global_position)
	var deadline := Time.get_ticks_usec() + 1800
	while not _pending.is_empty() and Time.get_ticks_usec() < deadline: _flora(_pending.pop_front())
	var found: Array = []
	for group in ["local_player", "remote_players", "pet_visuals"]:
		for actor in get_tree().get_nodes_in_group(group):
			if actor is Node3D and actor.is_visible_in_tree() and actor.global_position.distance_squared_to(camera.global_position) < 3600:
				found.append(actor.global_position)
	for i in _pushers.size():
		var p: Vector3 = found[i] if i < found.size() else Vector3.ZERO
		_pushers[i] = Vector4(p.x, p.y, p.z, 0.65) if i < found.size() else Vector4.ZERO
	SurfaceFlora.set_pushers(_pushers)


func _exit_tree() -> void:
	SurfaceFlora.set_pushers(PackedVector4Array())
