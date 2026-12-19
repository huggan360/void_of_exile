extends Node3D
## Surface trees with near/far MultiMeshes, and streamed 24 m flora chunks.
const CHUNK := 24
const REACH := 76.0
var _world: FellowshipValleyWorld
var _chunks := {}
var _pending: Array[Vector2i] = []
var _cell := Vector2i(999, 999)
var _pushers := PackedVector4Array()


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
		if not groups.has(tree.kind): groups[tree.kind] = []
		groups[tree.kind].append(Transform3D(Basis(Vector3.UP, tree.yaw).scaled(Vector3.ONE * tree.scale), tree.pos))
		if tree.get("scenery", false): continue  # the mountains' firs: out of reach
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.9 * tree.scale, 3, 0.9 * tree.scale)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = tree.pos + Vector3.UP * 1.5
		body.add_child(collider)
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


## Far off across the sea, a broken ring of mountain islands: scenery only,
## one low-detail mesh between RANGE_NEAR and RANGE_FAR (like the Surface's
## SurfaceHorizon, scaled down), with open water between the ranges, forest
## low down, rock, and snow on the peaks, veiled in the sky's haze by distance.
const RANGE_NEAR := 600.0
const RANGE_FAR := 1900.0
const SEGMENTS := 448
const RINGS := 40


func _mountains() -> void:
	var along := FastNoiseLite.new()
	along.seed = 5113
	along.frequency = 1.0
	along.fractal_octaves = 3
	var ridged := FastNoiseLite.new()
	ridged.seed = 8821
	ridged.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ridged.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridged.fractal_octaves = 4
	ridged.frequency = 1.0 / 420.0
	var sea := FellowshipValleyWorld.WATER_LEVEL
	var heights := PackedFloat32Array()
	heights.resize((SEGMENTS + 1) * (RINGS + 1))
	var points := PackedVector3Array()
	points.resize(heights.size())
	for i in SEGMENTS + 1:
		var d := Vector2.from_angle(TAU * float(i % SEGMENTS) / SEGMENTS)
		# Along the ring: where a range stands (and how tall), where the sea is open.
		var mass := smoothstep(-0.12, 0.25, along.get_noise_2d(d.x * 2.4, d.y * 2.4))
		var tall := 0.5 + 0.5 * along.get_noise_2d(d.x * 5.0 + 31.0, d.y * 5.0)
		var spine := lerpf(950.0, 1450.0, 0.5 + 0.5 * along.get_noise_2d(d.x * 3.1 - 17.0, d.y * 3.1))
		var width := 200.0 + 180.0 * (0.5 + 0.5 * along.get_noise_2d(d.x * 4.0, d.y * 4.0 + 50.0))
		for j in RINGS + 1:
			var r := lerpf(RANGE_NEAR, RANGE_FAR, float(j) / RINGS)
			var p := d * r
			var across := exp(-pow((r - spine) / width, 2.0)) * smoothstep(RANGE_NEAR, RANGE_NEAR + 120.0, r) \
				* (1.0 - smoothstep(RANGE_FAR - 150.0, RANGE_FAR, r))
			var ridge := clampf(0.5 + 0.5 * ridged.get_noise_2d(p.x, p.y), 0.0, 1.0)
			var h := mass * across * (110.0 + 230.0 * tall) * (0.5 + 0.7 * ridge) - 12.0
			var at := i * (RINGS + 1) + j
			heights[at] = h
			points[at] = Vector3(p.x, sea + h, p.y)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SEGMENTS:
		for j in RINGS:
			var q := [i * (RINGS + 1) + j, (i + 1) * (RINGS + 1) + j, (i + 1) * (RINGS + 1) + j + 1, i * (RINGS + 1) + j + 1]
			# Leave out the quads wholly under the sea.
			if heights[q[0]] < 0.0 and heights[q[1]] < 0.0 and heights[q[2]] < 0.0 and heights[q[3]] < 0.0: continue
			for at: int in [q[0], q[2], q[1], q[0], q[3], q[2]]:
				st.set_color(_range_color(heights[at], at))
				st.add_vertex(points[at])
	st.generate_normals()
	var ranges := MeshInstance3D.new()
	ranges.name = "FarRanges"
	ranges.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/horizon_range.gdshader")
	mat.set_shader_parameter("haze_near", 600.0)
	mat.set_shader_parameter("haze_far", 2000.0)
	mat.set_shader_parameter("haze_min", 0.3)
	mat.set_shader_parameter("haze_max", 0.65)
	ranges.material_override = mat
	ranges.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ranges)


## Forest low down, bare rock higher, snow on the tops, a beach at the water.
static func _range_color(h: float, at: int) -> Color:
	var jitter := SurfaceMap.hash01(at, 0, 611) * 0.08
	var forest := Color(0.22, 0.33, 0.2)
	var rock := Color(0.42, 0.41, 0.43)
	var snow := Color(0.88, 0.9, 0.94)
	var c := forest.lerp(rock, smoothstep(40.0, 130.0, h + jitter * 120.0))
	c = c.lerp(snow, smoothstep(170.0, 215.0, h + jitter * 150.0))
	if h < 3.0: c = Color(0.66, 0.62, 0.5)
	return c.lightened(jitter)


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
			if c.y in [SurfaceBlocks.SAND_FINE, SurfaceBlocks.SEAFLOOR_FINE] or c.x * 0.25 < FellowshipValleyWorld.WATER_LEVEL + 0.4: continue
			var pick := SurfaceMap.hash01(gx, gz, 503)
			var h := SurfaceMap.hash01(gx, gz, 504)
			var kind := "tuft_%d" % (int(h * 3) % 3)
			if pick < 0.22: kind = ["flower_yellow", "flower_white", "flower_pink", "flower_blue", "flower_red", "flower_purple"][int(h * 6) % 6]
			elif pick < 0.3: kind = "fern" if c.y == SurfaceBlocks.FOREST_FLOOR else "clover"
			elif pick < 0.34: kind = "vox:surface/bush_flower"
			elif pick < 0.38: kind = "vox:surface/bush_green"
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
