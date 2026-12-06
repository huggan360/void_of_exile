class_name CastleWorld
extends GameWorld
## Fixed castle: all architecture and prop placements live in hollow_castle.tscn.
## Coordinates in the GameWorld query API are castle-local, as in HallWorld.
const Bake = preload("res://scenes/castle/castle_bake.gd")
const Brush = preload("res://scenes/castle/castle_brush.gd")
const Prop = preload("res://props/castle/castle_prop.gd")
const THRONE_SEAT := Vector3(0, 2, -74.1)
signal king_defeated(realm: String)
var server_build := false
var cinematic_stage := false
var enemy_director: EnemyDirector
var encounter: Node
var gates := preload("res://scripts/world/castle_gates.gd").new()
var _biome: BiomeDef
var _surfaces: Array[Dictionary] = []
var _solids: Array[AABB] = []

func _init() -> void:
	realm_id = "castle"
	display_name = "The Hollow Castle"
	half_extent = 192

func prepare_load() -> void:
	if not cinematic_stage:
		_remake_surfaces()
		return
	# The fog heightmap needs the detached scene's walk surfaces before ready.
	for node in $Architecture.get_children():
		if node is Brush and node.walk_surface and node.mesh is BoxMesh:
			_surfaces.append({bounds=node.transform*AABB(-node.mesh.size/2.0,node.mesh.size),checker=node.checker,block=node.block})

## A private atmosphere resource: never mutate the shared Tavern biome.
func biome_at(_pos: Vector3) -> BiomeDef:
	if _biome == null:
		_biome = BiomeDef.new()
		_biome.biome_name = "The Hollow Castle"
		_biome.indoor = true
		# A clear moonlit night: blue moonlight, a little haze for depth.
		_biome.sky_top_color = Color("040814")
		_biome.sky_horizon_color = Color("17213a")
		_biome.sun_color = Color("bcd0ff")
		_biome.sun_energy = 1.05
		_biome.sun_pitch = 38.0
		_biome.sun_yaw = -28.0
		_biome.night_sky = true
		_biome.ambient_energy = 0.5
		_biome.ambient_color = Color("3a4668")
		_biome.fog_color = Color("1a2236")
		_biome.fog_density = 0.006
		_biome.volumetric_fog_density = 0.0
		_biome.fog_of_war_enabled = false
		_biome.torch_energy = 0.7
	return _biome

static func stage() -> Node3D:
	var instance = load("res://scenes/castle/hollow_castle.tscn").instantiate()
	instance.cinematic_stage = true
	return instance

func _ready() -> void:
	_surfaces.clear()
	_solids.clear()
	# Campaign cinematics instantiate this scene at their documented stage offset.
	if global_position.y < -200.0: cinematic_stage = true
	var fine_brushes: Array = []
	var playable := not cinematic_stage
	if playable:
		_build_playable_remake()
		return
	if playable:
		# The Ashwood is walkable in play (CastleWoods): its floor goes under the scene.
		for brush: Dictionary in CastleWoods.floor_brushes():
			if brush.get("walk", false): _surfaces.append({bounds = brush.bounds, checker = false, block = brush.block})
			elif brush.get("solid", false): _solids.append(brush.bounds)
	for node in $Architecture.get_children():
		if not node is Brush or not node.mesh is BoxMesh:
			continue
		if playable and (node.name.begins_with("AshShelf") or node.name.begins_with("AshCrust")):
			node.hide()
			continue
		var bounds: AABB = node.transform * AABB(-node.mesh.size / 2.0, node.mesh.size)
		var pieces: Array[AABB] = [bounds]
		if not cinematic_stage and not node.walk_surface:
			for side in [-1.0, 1.0]:
				var hole := AABB(Vector3(side * 23 - 1, 0, -12), Vector3(2, 6, 6))
				var remaining: Array[AABB] = []
				for piece in pieces: remaining.append_array(_subtract(piece, hole))
				pieces = remaining
		for piece in pieces: fine_brushes.append({bounds = piece, block = node.block, checker = node.checker, walk = node.walk_surface, name = str(node.name)})
		if node.walk_surface:
			_surfaces.append({bounds = bounds, checker = node.checker, block = node.block})
		else:
			_solids.append_array(pieces)
	spawn_point = $Spawn.position
	if playable:
		spawn_point = CastleWoods.SPAWNS[3]
		_dress_woods()
	# Props supply small solid footprints without making overhead chains obstacles.
	var trees: Array = []
	for prop in $Props.get_children():
		# Overhead decorations obscure enemies from the gameplay camera.
		if not cinematic_stage and prop.get("kind") in ["chandelier", "chain"]: prop.hide()
		if playable and str(prop.name).begins_with("Forest"):
			if not CastleWoods.keeps_prop(prop):
				prop.queue_free()
				continue
			if CastleWoods.in_woods(prop.position.x, prop.position.z): prop.position.y = 0.0
		if prop.has_method("solid_bounds"):
			var bounds: AABB = prop.solid_bounds()
			if bounds.has_volume():
				_solids.append(prop.transform * bounds)
		# In play the forest is drawn in the terrain's own voxels (CastleFineGenerator).
		if playable and str(prop.name).begins_with("Forest") and not prop.is_queued_for_deletion():
			trees.append({pos = prop.position, kind = str(prop.get("kind")), yaw = prop.rotation.y,
				seed = absi(hash(Vector2i(roundi(prop.position.x * 4.0), roundi(prop.position.z * 4.0))))})
			prop.queue_free()
	_add_fine_terrain(fine_brushes, trees, playable)

	if not cinematic_stage:
		enemy_director = EnemyDirector.new()
		enemy_director.world = self
		enemy_director.realm_id = realm_id
		enemy_director.remote = Net.is_client()
		add_child(enemy_director)
		encounter = preload("res://scripts/world/castle_encounter.gd").new()
		encounter.world = self
		add_child(encounter)
		_bind_client.call_deferred()

## The castle and the Ashwood in the Surface's 0.25 m voxels (CastleFineGenerator).
func _add_fine_terrain(brushes: Array, trees: Array, with_woods: bool) -> void:
	var f := CastleFineGenerator.FINE
	var r := ceili(196.0 * f / 32.0) * 32
	# The castle is the same every time: after the first visit its voxels load
	# from disk (TerrainCache) instead of being generated again.
	var cache := "" if Net.is_server() else ("castle_remake_v2" if with_woods else "castle_stage")
	_add_terrain(CastleFineGenerator.new(brushes, trees if not Net.is_server() else [], with_woods),
		AABB(Vector3(-r, -192, -r), Vector3(r * 2, 448, r * 2)), cache,
		[scene_file_path, "res://scripts/world/castle_woods.gd", "res://scripts/world/castle_layout.gd", "res://scripts/world/castle_world.gd",
			"res://scripts/world/surface/surface_blocks.gd", "res://props/castle/castle_prop.gd"], SurfaceBlocks.mesher())
	terrain.scale = Vector3.ONE / f
	terrain.mesh_block_size = 32
	terrain.max_view_distance = 384  # voxels: 96 m round the player
	var format := VoxelFormat.new()
	format.set_channel_depth(VoxelBuffer.CHANNEL_TYPE, VoxelBuffer.DEPTH_8_BIT)
	terrain.format = format
	if not Net.is_server():
		terrain.material_override = SurfaceBlocks.material()


## Braziers at the players' camps, war banners and braziers at the warbands' camps.
func _dress_woods() -> void:
	var make := func(kind: String, at: Vector3, yaw := 0.0) -> void:
		var prop: Node3D = Prop.new()
		prop.set("kind", kind)
		prop.position = at
		prop.rotation.y = yaw
		$Props.add_child(prop)
	for spawn: Vector3 in CastleWoods.SPAWNS:
		make.call("brazier", spawn + Vector3(3.5, 0, 0))
		make.call("brazier", spawn + Vector3(-3.5, 0, 0))
	for band: Dictionary in CastleWoods.BANDS:
		var at: Vector3 = band.at
		make.call("banner", at + Vector3(0, 0, -4), 0.0)
		for k in 3:
			make.call("brazier", at + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 3.0) * 6.0)


func castle_event(ev: Array) -> void:
	if is_instance_valid(encounter): encounter.apply_event(ev)

func update_streaming_multi(_positions: Array, _force := false) -> void:
	pass

func cleared_packs() -> Array:
	return []

func pack_survivors() -> Dictionary:
	return {}

func obstacles_near(_pos: Vector3, _radius: float) -> Array[String]:
	return []

func remove_obstacle(_id: String) -> void:
	pass

func ground_height(x: float, z: float) -> float:
	var h := -32.0
	for surface in _surfaces:
		var b: AABB = surface.bounds
		if x >= b.position.x and x < b.end.x and z >= b.position.z and z < b.end.z:
			h = maxf(h, b.end.y)
	return h

func is_walkable(pos: Vector3) -> bool:
	if is_instance_valid(encounter) and encounter.blocks_point(pos): return false
	var h := ground_height(pos.x, pos.z)
	if h < -20:
		return false
	for b in _solids:
		if pos.x >= b.position.x - 0.3 and pos.x < b.end.x + 0.3 and pos.z >= b.position.z - 0.3 and pos.z < b.end.z + 0.3 and b.position.y < h + 2.0 and b.end.y > h + 0.15:
			return false
	return true

func map_color(x: int, z: int) -> Color:
	if not is_walkable(Vector3(x + 0.5, 0, z + 0.5)):
		return Color("11131a")
	if not cinematic_stage and CastleWoods.in_woods(x + 0.5, z + 0.5):
		return Color("7a7068") if CastleWoods.road_distance(x + 0.5, z + 0.5) <= CastleWoods.ROAD_HALF else Color("3e3836")
	if absf(x + 0.5) < 1.75 and z > -73 and z < 12: return Color("8e1f24")
	return Color("625e68")

func region_at(pos: Vector3) -> String:
	if not cinematic_stage and CastleWoods.in_woods(pos.x, pos.z): return "The Ashwood"
	if pos.z < -29: return "The Hollow Throne"
	if pos.z < 14: return "Hall of the Forsaken"
	if pos.z < 45: return "Ashen Courtyard"
	return "The Last Bridge"


## Split masonry around the two authored champion passages before workers see it.
static func _subtract(bounds: AABB, hole: AABB) -> Array[AABB]:
	if not bounds.intersects(hole): return [bounds]
	var cut := bounds.intersection(hole)
	var pieces: Array[AABB] = []
	var core := bounds
	for axis in 3:
		if cut.position[axis] > core.position[axis]:
			var low := core
			low.size[axis] = cut.position[axis] - core.position[axis]
			pieces.append(low)
			core.size[axis] -= low.size[axis]
			core.position[axis] = cut.position[axis]
		if cut.end[axis] < core.end[axis]:
			var high := core
			high.position[axis] = cut.end[axis]
			high.size[axis] = core.end[axis] - cut.end[axis]
			pieces.append(high)
			core.size[axis] -= high.size[axis]
	return pieces


## Bind through NetClient's public fields after its attach_world call this frame.
## This also supports callers that instantiate the scene directly.
func _bind_client() -> void:
	if Net.is_client() and Net.client.world == self:
		Net.client.director = enemy_director
		enemy_director.setup(Net.client.player, Net.client.bullets, [], {})


func _remake_surfaces() -> void:
	_surfaces.clear()
	_solids.clear()
	for brush: Dictionary in CastleWoods.floor_brushes() + CastleLayout.brushes():
		if brush.get("walk", false): _surfaces.append({bounds=brush.bounds,checker=brush.get("checker",false),block=brush.block})
		elif brush.get("solid", false) or not str(brush.get("name", "")).is_empty(): _solids.append(brush.bounds)


func _build_playable_remake() -> void:
	_remake_surfaces()
	for prop in $Props.get_children(): prop.queue_free()
	spawn_point = CastleWoods.SPAWNS[0]
	_add_fine_terrain(CastleLayout.brushes(), CastleLayout.trees(), true)
	# Gameplay collision is the same fixed layout as navigation. Streaming
	# decorative quarter-metre voxels must never open holes under a player.
	terrain.generate_collisions = false
	_build_stable_shell()
	terrain.set_meta("static_collision_ready",true)
	_dress_woods()
	# Warm pools of fire mark the playable approach, without hiding its route.
	for side: float in [-1.0,1.0]:
		for z in [104.0,74.0,48.0,25.0,3.0,-24.0,-45.0,-70.0]:
			var torch := TorchPost.new()
			torch.height = 3.2
			add_child(torch)
			torch.position = Vector3(side * (4.8 if z > 45 else 10.0),0,z)
	enemy_director = EnemyDirector.new()
	enemy_director.world = self
	enemy_director.realm_id = realm_id
	enemy_director.remote = Net.is_client()
	add_child(enemy_director)
	encounter = preload("res://scripts/world/castle_encounter.gd").new()
	encounter.world = self
	add_child(encounter)
	_bind_client.call_deferred()


func _build_stable_shell() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Player.TERRAIN_LAYER
	body.collision_mask = 0
	add_child(body)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("343441")
	stone.roughness = 0.95
	var ash := StandardMaterial3D.new()
	ash.albedo_color = Color("302a29")
	ash.roughness = 1.0
	var boxes: Array = []
	for brush: Dictionary in CastleLayout.brushes(): boxes.append(brush.bounds)
	for brush: Dictionary in CastleWoods.floor_brushes():
		if brush.get("walk",false) or brush.get("solid",false): boxes.append(brush.bounds)
	for bounds: AABB in boxes:
		var shape := CollisionShape3D.new()
		var solid := BoxShape3D.new()
		solid.size = bounds.size
		shape.shape = solid
		shape.position = bounds.get_center()
		body.add_child(shape)
		if Net.is_server(): continue
		# An inset low-detail shell keeps distant architecture and ground
		# continuous while the decorative terrain loads around the player.
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = (bounds.size - Vector3.ONE * 0.05).max(Vector3.ONE * 0.02)
		mesh.mesh = box
		mesh.position = bounds.get_center()
		mesh.material_override = ash if absf(bounds.position.x)>90 or bounds.position.z>96 else stone
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mesh)
