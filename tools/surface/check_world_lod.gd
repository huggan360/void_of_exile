extends Node
## Regression checks for terrain scale, material streams and tile replacement.
## godot --headless --path . res://tools/surface/check_world_lod.tscn

class TestWorld:
	extends RefCounted
	var generator: IslandGenerator

var failures := 0


func _ready() -> void:
	var world := TestWorld.new()
	world.generator = IslandGenerator.new(WorldServer.MAP_SEED)
	var mid := MidTerrain.create(world)
	var map := world.generator.map
	for step in [1, 2]:
		var key := Vector3i(SurfaceMap.HALF / MidTerrain.TILE, SurfaceMap.HALF / MidTerrain.TILE, step)
		mid._build(key)
		var arrays: Array = mid._results[key][0]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		_check(not vertices.is_empty(), "tile contains geometry")
		_check(vertices.size() == normals.size() and vertices.size() == uv.size() and vertices.size() == colors.size(), "all vertex streams match")
		if vertices.is_empty(): continue
		var expected := world.generator.ground_y(step / 2, step / 2)
		_check(absf(vertices[0].y - expected) < 0.01, "summit height is metres, expected %.2f got %.2f" % [expected, vertices[0].y])
		_check(vertices[0].x == -MidTerrain.TILE / 2 and vertices[0].z == -MidTerrain.TILE / 2, "tile vertices are local to their own origin")
		for i in range(0, vertices.size(), 3):
			var cross := (vertices[i + 1] - vertices[i]).cross(vertices[i + 2] - vertices[i])
			if cross.dot(normals[i]) >= 0.0:
				_check(false, "triangles wind clockwise around outward normals")
				break
	# A short curved road must retain both ends when stored in the plan.
	var road := PlanRoad.new()
	road.curve = Curve3D.new()
	road.curve.add_point(Vector3(2, 15, 3))
	road.curve.add_point(Vector3(19, 20, 7))
	add_child(road)
	var record := road.to_record()
	_check(record.points[0] == [2.0, 3.0] and record.points[-1] == [19.0, 7.0], "editable road saves both endpoints")
	road.free()
	_check_cavern(world.generator)
	mid.free()
	print("WORLD LOD %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	get_tree().quit(0 if failures == 0 else 1)


func _check_cavern(gen: IslandGenerator) -> void:
	var cave := gen.mountain_cavern
	_check(cave != null, "the mountain contains the natural Rootwell chamber")
	if cave == null: return
	var native := gen.terrain_generator()
	var samples: Array[Vector3] = [Vector3(0, 46, 0), Vector3(80, 46, 40), Vector3(-90, 50, -20)]
	for route: Array in cave.routes:
		samples.append(route[route.size() / 2])
	for sample: Vector3 in samples:
		var floor_y := cave.floor_at(Vector2(sample.x, sample.z))
		_check(cave.ceiling_at(Vector2(sample.x, sample.z)) > sample.y + 8.0, "cavern has generous headroom")
		var voxel := Vector3i(floori(sample.x * 4.0), floori((sample.y + 2.0) * 4.0), floori(sample.z * 4.0))
		var origin := Vector3i(voxel.x & ~15, voxel.y & ~15, voxel.z & ~15)
		var a := VoxelBuffer.new()
		a.create(16, 16, 16)
		gen._generate_block(a, origin, 0)
		var b := VoxelBuffer.new()
		b.create(16, 16, 16)
		native.generate_block(b, Vector3(origin), 0)
		var local := voxel - origin
		_check(a.get_voxel(local.x, local.y, local.z, VoxelBuffer.CHANNEL_TYPE) == 0, "natural cavern interior is open")
		_check(VoxelBlockSerializer.serialize_to_byte_array(a, VoxelBlockSerializer.COMPRESSION_NONE) == VoxelBlockSerializer.serialize_to_byte_array(b, VoxelBlockSerializer.COMPRESSION_NONE), "native and script cavern blocks agree")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
