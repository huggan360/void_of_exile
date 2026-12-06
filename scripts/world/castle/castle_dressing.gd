class_name CastleDressing
extends Node3D
## What the Hollow Castle shows beyond its voxels (clients only): the
## Amberwood's autumn trees on the banks (the Surface's amber and ember maples,
## gold oaks and autumn bushes, batched per 48 m tile with a far copy like the
## Surface's trees), leaf piles on the lanes, fire torches down the lanes, the
## road and the bridge and round the camps, and inside the
## castle sentinels at the throne door, candelabras, the throne and
## the arrow banks on the hall's walls (the ones Morgrave's volleys fly from).

const TILE := 48.0
const TREES := {"surface/amber_maple": 5, "surface/ember_maple": 3, "surface/gold_oak": 3, "surface/maple_red": 1, "surface/maple_gold": 1}
const Prop = preload("res://props/castle/castle_prop.gd")
const TREE_NEAR := 62.0
const TREE_FAR := 150.0

var map: CastleMap


func build(p_map: CastleMap) -> void:
	map = p_map
	_woods()
	_torches()
	_camps()
	_castle()


func _woods() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7741
	var groups := {}  # "prefab|tile" -> [Transform3D]
	var pool: Array = []
	for id: String in TREES:
		for k in int(TREES[id]): pool.append(id)
	var step := 3.4
	var z := float(CastleMap.MIN.y)
	while z < CastleMap.MAX.y:
		var x := float(CastleMap.MIN.x)
		while x < CastleMap.MAX.x:
			var p := Vector2(x + rng.randf_range(-1.3, 1.3), z + rng.randf_range(-1.3, 1.3))
			x += step
			if map.kind_at(p.x, p.y) != CastleMap.WOODS: continue
			var o := map.open_at(p.x, p.y)
			if o > -1.4 or o < -24.0: continue
			var id: String
			var s := rng.randf_range(0.9, 1.35)
			if o > -3.0:
				if rng.randf() > 0.55: continue
				id = "surface/bush_autumn"
				s = rng.randf_range(0.9, 1.3)
			elif rng.randf() > (0.72 if o > -12.0 else 0.4):
				continue
			else:
				id = pool[rng.randi() % pool.size()]
			var tile := Vector2i(floori(p.x / TILE), floori(p.y / TILE))
			var key := "%s|%d|%d" % [id, tile.x, tile.y]
			if not groups.has(key): groups[key] = []
			groups[key].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(p.x, CastleMap.BANK_HEIGHT - 0.1, p.y)))
		z += step
	# Leaves fallen on the lanes and pumpkins by the camps.
	z = float(CastleMap.MIN.y)
	while z < CastleMap.MAX.y:
		var x := float(CastleMap.MIN.x)
		while x < CastleMap.MAX.x:
			var p := Vector2(x + rng.randf_range(-1.5, 1.5), z + rng.randf_range(-1.5, 1.5))
			x += 4.0
			if map.kind_at(p.x, p.y) != CastleMap.WOODS or map.open_at(p.x, p.y) < 1.2 or rng.randf() > 0.12: continue
			var key := "surface/fine_leaf_pile|0|0"
			if not groups.has(key): groups[key] = []
			groups[key].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(p.x, 0.0, p.y)))
		z += 4.0
	var biome := Biomes.get_biome(Biomes.EMBERLEAF)
	var view := GraphicsSettings.view_scale()
	for key: String in groups:
		var prefab := ObstacleLibrary.get_prefab(key.split("|")[0])
		var meshes := prefab.meshes_for(biome)
		var local := Transform3D(Basis.from_scale(Vector3.ONE * prefab.voxel_size), prefab.mesh_offset())
		var small := prefab.is_fine() or key.begins_with("surface/bush")
		var near := (36.0 if small else TREE_NEAR) * view
		for i in 2:
			if meshes[i] == null: continue
			add_child(SurfaceFlora._multi(meshes[i], groups[key], local, VoxModel.glow_material() if i == 1 else VoxModel.material(), 0.0, near, i == 0 and not small))
		if small: continue
		var far_local := Transform3D(Basis.from_scale(Vector3.ONE * prefab.voxel_size * 2.0), prefab.mesh_offset())
		var far := SurfaceFlora._multi(prefab.lod_mesh_for(biome), groups[key], far_local, VoxModel.material(), near - 6.0, TREE_FAR * view, false)
		far.visibility_range_begin_margin = 6.0
		far.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(far)


func _torch(at: Vector3, palette := "fire", height := 3.0, lit := true) -> void:
	var torch := TorchPost.new()
	torch.palette = palette
	torch.height = height
	torch.lit = lit
	torch.position = at
	add_child(torch)


## Fire along every lane (alternate sides, every 22 m), both sides of the road,
## and on the bridge between its posts.
func _torches() -> void:
	for lane: PackedVector2Array in map.lanes:
		var walked := 0.0
		var next := 14.0
		var side := 1.0
		for i in lane.size() - 1:
			var a := lane[i]
			var b := lane[i + 1]
			walked += a.distance_to(b)
			if walked < next: continue
			next += 22.0
			var across := (b - a).normalized().orthogonal() * side
			side = -side
			var p := b + across * (CastleMap.LANE_HALF - 0.9)
			if map.walkable(p.x, p.y): _torch(Vector3(p.x, 0, p.y))
	for z in range(int(CastleMap.CROSSING.z) - 6, int(CastleMap.PLAZA.end.y), -12):
		for side in [-1.0, 1.0]: _torch(Vector3(side * (CastleMap.ROAD_HALF - 0.9), 0, z), "fire", 3.2)
	for z in range(int(CastleMap.BRIDGE_Z.y) - 6, int(CastleMap.BRIDGE_Z.x) + 4, -12):
		for side in [-1.0, 1.0]: _torch(Vector3(side * (CastleMap.BRIDGE_X - 1.4), 0, z), "ghost" if z < -20 else "fire", 3.0)
	for side in [-1.0, 1.0]: _torch(Vector3(side * 14.0, 0, CastleMap.PLAZA.position.y + 3.0), "fire", 3.6)


func _prop(kind: String, at: Vector3, yaw := 0.0, scale_by := 1.0) -> Node3D:
	var prop: Node3D = Prop.new()
	prop.set("kind", kind)
	prop.position = at
	prop.rotation.y = yaw
	prop.scale = Vector3.ONE * scale_by
	add_child(prop)
	return prop


func _camps() -> void:
	for spawn in map.spawns:
		var to := (CastleMap.CROSSING - spawn).normalized()
		var across := Vector3(-to.z, 0, to.x)
		for side in [-1.0, 1.0]:
			_torch(spawn + across * side * 4.5 + to * 2.0, "fire", 3.4)
			_torch(spawn + across * side * 7.0 - to * 4.0, "holy", 2.6)
	for c: Dictionary in map.clearings:
		var at: Vector3 = c.pos
		for k in 3:
			var p := at + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 3.0 + 0.4) * (float(c.radius) - 2.5)
			if map.walkable(p.x, p.z): _torch(p, "fire", 3.0)


func _castle() -> void:
	# Fire in the court's corners.
	for side in [-1.0, 1.0]:
		for z in [-55.0, -98.0]:
			_torch(Vector3(side * 26.5, 0, z), "fire", 3.4)
		# Sentinels at the throne door.
		_prop("sentinel", Vector3(side * 9.0, 0, CastleMap.DOOR.z + 4.0), PI)
		# Candelabras down the hall and the arrow banks on its walls.
		for z in [-110.0, -126.0, -142.0]:
			_prop("candelabra", Vector3(side * 21.5, 0, z))
		for z: float in CastleMap.TURRET_Z:
			_prop("wall_ballista", Vector3(side * (CastleMap.HALL_WALL_X - 0.05), 1.2, z), side * PI * 0.5, 0.85)
		_torch(Vector3(side * 6.0, 1.0, CastleMap.DAIS_Z.y - 1.5), "ghost", 3.0)
	_prop("throne", CastleMap.THRONE_SEAT + Vector3(0, 0, -1.0), PI)
	# Warm light where the floor matters (a few, no shadows but one).
	var spots := [Vector3(0, 7, -62), Vector3(-18, 6, -80), Vector3(18, 6, -80), Vector3(0, 7, -95),
		Vector3(0, 9, -112), Vector3(-15, 8, -126), Vector3(15, 8, -126), Vector3(0, 9, -140), Vector3(0, 5, -46)]
	for i in spots.size():
		var light := OmniLight3D.new()
		light.light_color = Color("ffb36a") if i < 4 or i == 8 else Color("ffa860")
		light.light_energy = 1.6
		light.omni_range = 18.0
		light.shadow_enabled = i == 5
		light.position = spots[i]
		add_child(light)
