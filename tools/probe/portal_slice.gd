extends Node
## Prints which fine columns are solid across a Rootwell mouth (headless).
func _ready() -> void:
	var gen := IslandGenerator.new(WorldServer.MAP_SEED, {})
	var cave := gen.mountain_cavern
	var e: Dictionary = cave.entrances[0]
	var dir: Vector2 = e.direction
	var nrm := Vector2(-dir.y, dir.x)
	var portal := float(e.portal)
	var floor_y := float(e.floor)
	print("portal ", portal, " floor ", floor_y)
	var native := gen.terrain_generator()
	for along in [portal + 3.0, portal + 1.0, portal, portal - 1.0, portal - 2.0, portal - 3.0, portal - 5.0, portal - 8.0]:
		var row := ""
		for k in range(-40, 41):
			var p: Vector2 = dir * along + nrm * (k * 0.25)
			# Solid at head height (floor + 2 m)?
			var fx := floori(p.x * 4.0)
			var fz := floori(p.y * 4.0)
			var fy := roundi((floor_y + 2.0) * 4.0)
			var origin := Vector3i(fx & ~15, fy & ~15, fz & ~15)
			var buf := VoxelBuffer.new()
			buf.create(16, 16, 16)
			native.generate_block(buf, Vector3(origin), 0)
			var v := buf.get_voxel(fx - origin.x, fy - origin.y, fz - origin.z, VoxelBuffer.CHANNEL_TYPE)
			row += "#" if v != 0 else "."
		var mid: Vector2 = dir * along
		print("%6.1f %s  ground %.1f in %s ceil %.1f" % [along, row, gen.map.ground_y(mid.x, mid.y), cave.inside(mid), cave.ceiling_at(mid)])
	get_tree().quit()
