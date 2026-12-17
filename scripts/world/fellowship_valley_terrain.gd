class_name FellowshipValleyTerrain
extends VoxelGeneratorScript
## Pet Yard's column generator pattern, including an open riverbed below decks.

func _get_used_channels_mask() -> int:
	return 1 << VoxelBuffer.CHANNEL_TYPE


func _generate_block(buf: VoxelBuffer, origin: Vector3i, lod: int) -> void:
	if lod != 0: return
	var size := buf.get_size()
	for z in size.z:
		for x in size.x:
			var c := FellowshipValleyWorld.column((origin.x + x + 0.5) * 0.25, (origin.z + z + 0.5) * 0.25)
			if c.y == SurfaceBlocks.PLANKS:
				_fill(buf, origin, x, z, -48, -9, SurfaceBlocks.STRATA_GREY)
				_fill(buf, origin, x, z, -9, -8, SurfaceBlocks.RIVERBED)
				_fill(buf, origin, x, z, c.x - 1, c.x, c.y)
			else:
				_fill(buf, origin, x, z, -48, c.x - 5, SurfaceBlocks.STRATA_GREY)
				_fill(buf, origin, x, z, c.x - 5, c.x - 1, SurfaceBlocks.SOIL)
				_fill(buf, origin, x, z, c.x - 1, c.x, c.y)


func _fill(buf: VoxelBuffer, origin: Vector3i, x: int, z: int, low: int, high: int, block: int) -> void:
	var a := clampi(low - origin.y, 0, buf.get_size().y)
	var b := clampi(high - origin.y, 0, buf.get_size().y)
	if a < b: buf.fill_area(block, Vector3i(x, a, z), Vector3i(x + 1, b, z + 1), VoxelBuffer.CHANNEL_TYPE)
