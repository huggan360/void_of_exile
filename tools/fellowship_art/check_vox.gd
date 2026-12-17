extends SceneTree
## Native loader/mesher verification independent of gameplay classes.
var checked := 0
var triangles := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	for folder in ["res://props/fellowship", "res://props/vesperis/fellowship_hall_house", "res://props/vesperis/fellowship_hall_roof", "res://creatures/npc_registrar", "res://creatures/npc_market_clerk"]:
		_walk(folder)
	print("FELLOWSHIP_VOX_CHECK files=", checked, " triangles=", triangles, " failures=", failures.size())
	for failure in failures:
		push_error(failure)
	quit(0 if failures.is_empty() else 1)

func _walk(folder: String) -> void:
	for file in DirAccess.get_files_at(folder):
		if not file.ends_with(".vox"):
			continue
		var path := folder + "/" + file
		var buffer := VoxelBuffer.new()
		var palette := VoxelColorPalette.new()
		var error := VoxelVoxLoader.load_from_file(path, buffer, palette, VoxelBuffer.CHANNEL_COLOR)
		if error != OK:
			failures.append(path + " loader error " + str(error))
			continue
		var padded := VoxelBuffer.new()
		var size := buffer.get_size()
		padded.create(size.x + 2, size.y + 2, size.z + 2)
		padded.copy_channel_from_area(buffer, Vector3i.ZERO, size, Vector3i.ONE, VoxelBuffer.CHANNEL_COLOR)
		var mesher := VoxelMesherCubes.new()
		mesher.color_mode = VoxelMesherCubes.COLOR_MESHER_PALETTE
		mesher.palette = palette
		var mesh := mesher.build_mesh(padded, [], {})
		if mesh == null or mesh.get_surface_count() == 0:
			failures.append(path + " empty mesh")
		else:
			for surface in mesh.get_surface_count():
				triangles += mesh.surface_get_array_index_len(surface) / 3
		checked += 1
	for child in DirAccess.get_directories_at(folder):
		_walk(folder + "/" + child)
