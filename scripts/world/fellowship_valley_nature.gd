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


## The mountain ring round the valley: scenery only, one smooth mesh on the
## valley's own heights (FellowshipValleyWorld.surface_height), 4 m apart near
## the rim and 12 m far out, coloured by height and steepness: meadow,
## forest, rock and snow. It starts just under the voxel ground's edge.
const MOUNTAIN_NEAR := 330.0
const MOUNTAIN_FAR := 900.0
var _mountain_rows: Array = []


func _mountains() -> void:
	_mountain_rows.clear()
	_world.queue_load_step(_mountain_band.bind(4.0, 0.0, MOUNTAIN_NEAR))
	_world.queue_load_step(_mountain_band.bind(12.0, MOUNTAIN_NEAR - 24.0, MOUNTAIN_FAR))


func _mountain_band(step: float, inner: float, outer: float) -> void:
	var n := int(outer * 2.0 / step) + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var index := PackedInt32Array()
	var ids := PackedInt32Array()
	ids.resize(n * n)
	ids.fill(-1)
	var start := FellowshipValleyWorld.VOXEL_EDGE - 8.0
	for j in n:
		for i in n:
			var x := -outer + i * step
			var z := -outer + j * step
			var edge := pow(pow(absf(x), 8) + pow(absf(z), 8), 0.125)
			if edge < start - step or edge < inner - step * 2.0: continue
			var y := FellowshipValleyWorld.surface_height(x, z)
			if edge < FellowshipValleyWorld.VOXEL_EDGE + 2.0: y -= 0.4  # tucked under the voxel ground
			var dx := FellowshipValleyWorld.surface_height(x + 1.5, z) - FellowshipValleyWorld.surface_height(x - 1.5, z)
			var dz := FellowshipValleyWorld.surface_height(x, z + 1.5) - FellowshipValleyWorld.surface_height(x, z - 1.5)
			var normal := Vector3(-dx / 3.0, 1.0, -dz / 3.0).normalized()
			ids[j * n + i] = verts.size()
			verts.append(Vector3(x, y, z))
			normals.append(normal)
			colors.append(_mountain_color(x, z, y, normal.y))
	for j in n - 1:
		for i in n - 1:
			var a := ids[j * n + i]
			var b := ids[j * n + i + 1]
			var c := ids[(j + 1) * n + i]
			var d := ids[(j + 1) * n + i + 1]
			if a < 0 or b < 0 or c < 0 or d < 0: continue
			# Clockwise seen from above: Godot's front faces.
			index.append_array(PackedInt32Array([a, b, d, a, d, c]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance3D.new()
	node.name = "Mountains%d" % int(step)
	node.mesh = mesh
	node.material_override = _mountain_material()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if step > 4.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	node.extra_cull_margin = 64.0
	add_child(node)


static func _mountain_color(x: float, z: float, y: float, up: float) -> Color:
	var rise := y - 3.5
	var n := SurfaceMap.hash01(floori(x * 0.25), floori(z * 0.25), 77)
	var meadow := Color("7fae52").lerp(Color("6c9a45"), n)
	var forest := Color("3f6b36").lerp(Color("4a7a3c"), n)
	var rock := Color("8a8478").lerp(Color("9b958a"), n)
	var snow := Color("eef2f4")
	var c := meadow.lerp(forest, smoothstep(10.0, 30.0, rise))
	c = c.lerp(rock, smoothstep(55.0, 85.0, rise))
	c = c.lerp(rock.darkened(0.08), 1.0 - smoothstep(0.55, 0.8, up))  # steep faces are bare rock
	var line := 108.0 + sin(x * 0.05) * 6.0 + cos(z * 0.043) * 6.0
	return c.lerp(snow, smoothstep(line - 4.0, line + 4.0, rise) * smoothstep(0.45, 0.7, up))


static var _mountain_mat: ShaderMaterial
static func _mountain_material() -> ShaderMaterial:
	if _mountain_mat == null:
		_mountain_mat = ShaderMaterial.new()
		_mountain_mat.shader = Shader.new()
		_mountain_mat.shader.code = """shader_type spatial;
render_mode cull_back;
// The valley's mountain ring (FellowshipValleyNature): vertex colours, with a
// fine grain so near slopes are not flat paint.
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void fragment() {
	float grain = hash(floor(world.xz * 0.5)) * 0.08 - 0.04;
	ALBEDO = COLOR.rgb * (1.0 + grain);
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}"""
	return _mountain_mat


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
