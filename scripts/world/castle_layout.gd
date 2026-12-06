class_name CastleLayout
## Playable castle rebuilt around clear sight lines and one continuous floor.
## Cinematic stages retain the authored scene. The gameplay and voxel generator
## consume these same boxes, so walkability cannot disagree with the masonry.
static func brushes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var box := func(label: String, at: Vector3, size: Vector3, block: int, walk := false) -> void:
		out.append({name = label, bounds = AABB(at, size), block = block, checker = walk, walk = walk})
	box.call("KeepFoundation", Vector3(-62,-4,-94), Vector3(124,4,140), Blocks.CASTLE_STONE, true)
	box.call("Bridge", Vector3(-6,-3,44), Vector3(12,3,61), Blocks.PAVING, true)
	box.call("BridgeApron", Vector3(-12,-2,99), Vector3(24,2,12), Blocks.PAVING, true)
	box.call("ThroneCarpet", Vector3(-2,-0.25,-83), Vector3(4,0.25,124), Blocks.PAVING, true)
	for side: float in [-1.0,1.0]:
		var x := -50.0 if side < 0 else 47.0
		box.call("OuterWall", Vector3(x,0,-89), Vector3(3,7,133), Blocks.CASTLE_STONE)
		# Lower hall walls stay out of the overhead camera's line of sight.
		for ends: Vector2 in [Vector2(-28,-12),Vector2(-6,13)]:
			box.call("HallWall", Vector3(side*23-1,0,ends.x), Vector3(2,3,ends.y-ends.x), Blocks.CASTLE_STONE)
		box.call("ThroneWall", Vector3(side*34-1,0,-87), Vector3(2,5,57), Blocks.CASTLE_STONE)
		box.call("ThroneDoorWing", Vector3(-34 if side<0 else 8,0,-30), Vector3(26,5,1), Blocks.CASTLE_STONE)
		box.call("Gatehouse", Vector3(-48 if side<0 else 8,0,43), Vector3(40,7,3), Blocks.CASTLE_STONE)
		box.call("BridgeRail", Vector3(side*6.5-0.5,0,47), Vector3(1,1.25,52), Blocks.CASTLE_STONE)
		for z in [-87.0, 35.0]:
			box.call("Tower", Vector3(side*48-5,0,z-5), Vector3(10,12,10), Blocks.CASTLE_STONE)
			for dx in range(0,10,3):
				box.call("TowerMerlon", Vector3(side*48-5+dx,12,z-5), Vector3(1.5,1.5,1.5), Blocks.CASTLE_STONE)
		for z in [-74.0,-54.0,-34.0,1.0,27.0]:
			box.call("Buttress", Vector3(side*44-1.5,0,z), Vector3(3,4,2), Blocks.CASTLE_STONE)
	box.call("RearWall", Vector3(-50,0,-90), Vector3(100,7,3), Blocks.CASTLE_STONE)
	return out

static func trees() -> Array:
	var out: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 87111
	for i in 150:
		var at := Vector3(rng.randf_range(-174,174),0,rng.randf_range(-174,174))
		if not CastleWoods.in_woods(at.x,at.z) or CastleWoods.keep_clear(at.x,at.z): continue
		out.append({pos=at,kind="burnt_tree",yaw=rng.randf()*TAU,seed=i*71+9})
	return out
