extends RefCounted
## Meshes a .vox part with the Surface terrain's rounded edges: every visible
## voxel face carries, in its vertex alpha, which of its four edges are convex
## (the voxel's own face across that edge shows too), the same mask the
## patched blocky mesher bakes for the terrain (engine/patches/voxel_edge_mask
## .patch). character_voxel.gdshader rounds those edges in the lighting
## (shaders/include/voxel_bevel.gdshaderinc); seams between voxels stay flat.
## Faces are not merged, so each keeps its own colour and mask. Cached per
## file and modification time.

static var _cache := {}

const DIRS := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]


static func load_mesh(path: String) -> ArrayMesh:
	var key := "%s|%d" % [path, FileAccess.get_modified_time(path)]
	if _cache.has(key): return _cache[key]
	var data := VoxModel.load_vox(path)
	if data.is_empty(): return null
	var buf: VoxelBuffer = data[0]
	var palette: VoxelColorPalette = data[1]
	var size := buf.get_size()
	var solid := {}
	for x in size.x:
		for y in size.y:
			for z in size.z:
				var value := buf.get_voxel(x, y, z, VoxelBuffer.CHANNEL_COLOR)
				if value != 0: solid[Vector3i(x, y, z)] = palette.get_color(value)
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for cell: Vector3i in solid:
		var colour: Color = solid[cell]
		for d: Vector3i in DIRS:
			if solid.has(cell + d): continue
			var axis := 0 if d.x != 0 else (1 if d.y != 0 else 2)
			var b := 1 if axis == 0 else 0
			var c := 1 if axis == 2 else 2
			var mask := 0
			for side in 4:
				var step := Vector3i.ZERO
				step[b if side < 2 else c] = -1 if side % 2 == 0 else 1
				if not solid.has(cell + step): mask |= 1 << side
			var face_colour := colour
			face_colour.a = (mask * 8 + 4) / 255.0
			_quad(cell, d, axis, b, c, face_colour, positions, normals, colors, indices)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	if not positions.is_empty(): mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_cache[key] = mesh
	return mesh


static func _quad(cell: Vector3i, d: Vector3i, axis: int, b: int, c: int, colour: Color,
		positions: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, indices: PackedInt32Array) -> void:
	var base := Vector3(cell)
	var plane := float(cell[axis] + (1 if d[axis] > 0 else 0))
	var first := positions.size()
	for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
		var p := base
		p[axis] = plane
		p[b] += corner.x
		p[c] += corner.y
		positions.append(p)
		normals.append(Vector3(d))
		colors.append(colour)
	# Clockwise seen from outside (Godot's front face): the corners' own
	# winding points along the normal when anticlockwise, so flip those.
	var turn := (positions[first + 1] - positions[first]).cross(positions[first + 2] - positions[first])
	if turn.dot(Vector3(d)) > 0.0: indices.append_array([first, first + 2, first + 1, first, first + 3, first + 2])
	else: indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
