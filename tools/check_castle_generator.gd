extends Node
## The C++ CastleVoxelGenerator must make exactly the voxels the GDScript
## CastleTerrain makes. Generates the same blocks with both and compares every
## voxel: random blocks over the whole castle map (and past its edge), the
## bridge, the gatehouse, the court and the throne hall, for a few seeds.
## godot --headless --path . res://tools/check_castle_generator.tscn [-- --blocks=3000]
## Needs an engine built with engine/modules (tools/release/build_templates.sh).
var checked := 0
var mixed := 0
var failed := 0

func _ready() -> void:
	if not ClassDB.class_exists(&"CastleVoxelGenerator"):
		print("CHECK FAIL this engine has no CastleVoxelGenerator (build it with engine/modules)")
		get_tree().quit(1)
		return
	var count := 3000
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--blocks="): count = int(arg.get_slice("=", 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var f := CastleTerrain.FINE
	for seed_value in [0, 7, 4242]:
		var gen := CastleTerrain.new(CastleMap.new(seed_value))
		var native := gen.terrain_generator()
		if native == gen:
			print("CHECK FAIL the C++ generator would not configure")
			get_tree().quit(1)
			return
		for i in count / 3:
			var x := rng.randi_range((CastleMap.MIN.x - 8) * f, (CastleMap.MAX.x + 8) * f)
			var z := rng.randi_range((CastleMap.MIN.y - 8) * f, (CastleMap.MAX.y + 8) * f)
			# The castle itself (z < 60 m) gets most of them.
			if i % 2 == 0: z = rng.randi_range(-175 * f, 60 * f)
			_check_column(gen, native, Vector2i(x, z))
	print("CHECK %s: %d blocks compared (%d with ground and air), %d differ" % ["PASS" if failed == 0 else "FAIL", checked, mixed, failed])
	get_tree().quit(0 if failed == 0 else 1)

## Every 16-voxel block of the column holding fine column `at`, chasm floor to battlements.
func _check_column(gen: CastleTerrain, native: VoxelGenerator, at: Vector2i) -> void:
	var origin := Vector2i(floori(at.x / 16.0) * 16, floori(at.y / 16.0) * 16)
	for y in range(-144, 96, 16):
		_check(gen, native, Vector3i(origin.x, y, origin.y))

func _check(gen: CastleTerrain, native: VoxelGenerator, origin: Vector3i) -> void:
	var a := VoxelBuffer.new()
	a.create(16, 16, 16)
	var b := VoxelBuffer.new()
	b.create(16, 16, 16)
	gen._generate_block(a, origin, 0)
	native.generate_block(b, Vector3(origin), 0)
	checked += 1
	if not a.is_uniform(VoxelBuffer.CHANNEL_TYPE): mixed += 1
	for y in 16:
		for z in 16:
			for x in 16:
				var va := a.get_voxel(x, y, z, VoxelBuffer.CHANNEL_TYPE)
				var vb := b.get_voxel(x, y, z, VoxelBuffer.CHANNEL_TYPE)
				if va != vb:
					failed += 1
					if failed <= 10: print("CHECK differ at block %s voxel %s: gdscript %d, c++ %d" % [origin, Vector3i(x, y, z), va, vb])
					return
