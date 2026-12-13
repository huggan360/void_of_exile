class_name CastleWorld
extends GameWorld
## The Hollow Castle, in two forms:
##   play   CastleWorld.new(record): built from the instance seed (CastleMap):
##          two random camps in the Amberwood, walled lanes meeting at the
##          Crossing, the bridge, the gatehouse, the Guardians' Court and the
##          throne hall, in 0.25 m voxels (CastleTerrain), dressed for eyes
##          (CastleDressing), run by CastleEncounter.
##   stage  the authored scene hollow_castle.tscn (stage()), scenery for the
##          campaign's films only: no encounter, no actors.
## Walking, enemies and the server use CastleMap's grid; the player collides
## with the voxels. Coordinates are castle-local.
const Brush = preload("res://scenes/castle/castle_brush.gd")
const Prop = preload("res://props/castle/castle_prop.gd")
const THRONE_SEAT := CastleMap.THRONE_SEAT
signal king_defeated(realm: String)
var server_build := false
var cinematic_stage := false
var record := {}
var map: CastleMap
var enemy_director: EnemyDirector
var encounter: Node
var gates := preload("res://scripts/world/castle_gates.gd").new()
var _biome: BiomeDef
var _surfaces: Array[Dictionary] = []  # the stage's walk surfaces
var _solids: Array[AABB] = []
var _safe := Vector3.INF  # the local player's last spot on the grid


func _init(p_record := {}) -> void:
	record = p_record
	realm_id = str(record.get("id", "castle"))
	display_name = str(record.get("name", "The Hollow Castle"))
	half_extent = 192


func playable() -> bool:
	return not cinematic_stage and not has_node("Architecture")


func prepare_load() -> void:
	if playable():
		if map == null: map = CastleMap.new(int(record.get("seed", 0)))
		return
	# The fog heightmap needs the detached scene's walk surfaces before ready.
	for node in $Architecture.get_children():
		if node is Brush and node.walk_surface and node.mesh is BoxMesh:
			_surfaces.append({bounds=node.transform*AABB(-node.mesh.size/2.0,node.mesh.size),checker=node.checker,block=node.block})


## A private atmosphere: an amber dusk over the woods, the castle black against it.
func biome_at(_pos: Vector3) -> BiomeDef:
	if _biome == null:
		_biome = BiomeDef.new()
		_biome.biome_name = "The Hollow Castle"
		_biome.indoor = true
		_biome.sky_top_color = Color("1a1030")
		_biome.sky_horizon_color = Color("b0582a")
		_biome.sun_color = Color("ffb070")
		_biome.sun_energy = 1.1
		_biome.sun_pitch = 24.0
		_biome.sun_yaw = 152.0
		_biome.night_sky = true
		_biome.ambient_energy = 0.55
		_biome.ambient_color = Color("6a4a5a")
		_biome.fog_color = Color("3a2430")
		_biome.fog_density = 0.007
		_biome.volumetric_fog_density = 0.0
		_biome.fog_of_war_enabled = false
		_biome.torch_energy = 0.8
	return _biome


static func stage() -> Node3D:
	var instance = load("res://scenes/castle/hollow_castle.tscn").instantiate()
	instance.cinematic_stage = true
	return instance


func _ready() -> void:
	# Campaign cinematics instantiate the scene at their documented stage offset.
	if global_position.y < -200.0: cinematic_stage = true
	if not playable():
		cinematic_stage = true
		_ready_stage()
		return
	if map == null: map = CastleMap.new(int(record.get("seed", 0)))
	spawn_point = map.spawns[0]
	print("[castle] %s seed %d, camps %s" % [realm_id, int(record.get("seed", 0)), map.spawns])
	var f := CastleTerrain.FINE
	var lo := Vector3i(floori(CastleMap.MIN.x * f / 32.0) * 32, -128, floori(CastleMap.MIN.y * f / 32.0) * 32)
	var hi := Vector3i(ceili(CastleMap.MAX.x * f / 32.0) * 32, 96, ceili(CastleMap.MAX.y * f / 32.0) * 32)
	_add_terrain(CastleTerrain.new(map).terrain_generator(), AABB(Vector3(lo), Vector3(hi - lo)), "", [], SurfaceBlocks.mesher())
	terrain.scale = Vector3.ONE / f
	terrain.mesh_block_size = 32
	terrain.max_view_distance = 256  # voxels: 64 m round the player
	var format := VoxelFormat.new()
	format.set_channel_depth(VoxelBuffer.CHANNEL_TYPE, VoxelBuffer.DEPTH_8_BIT)
	terrain.format = format
	if not Net.is_server():
		terrain.material_override = SurfaceBlocks.material()
	if not server_build and not Net.is_server():
		var dressing := CastleDressing.new()
		add_child(dressing)
		dressing.build(map)
	enemy_director = EnemyDirector.new()
	enemy_director.world = self
	enemy_director.realm_id = realm_id
	enemy_director.remote = Net.is_client()
	add_child(enemy_director)
	encounter = preload("res://scripts/world/castle_encounter.gd").new()
	encounter.world = self
	add_child(encounter)
	_bind_client.call_deferred()


## The local player never stays lost off the grid (a fall over a parapet's
## end, a knockback into the chasm): back to where they last stood.
func _physics_process(_delta: float) -> void:
	if map == null or Net.is_server() or not is_instance_valid(enemy_director): return
	var player := enemy_director.player
	if not is_instance_valid(player) or player.frozen: return
	var at := player.global_position
	if at.y < -3.0 and _safe.is_finite():
		player.global_position = _safe + Vector3.UP * 0.3
		player.velocity = Vector3.ZERO
	elif map.walkable(at.x, at.z) and absf(at.y) < 1.0:
		_safe = at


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
	if map:
		return 0.0 if map.walkable(x, z) else map.top_at(x, z)
	var h := -32.0
	for surface in _surfaces:
		var b: AABB = surface.bounds
		if x >= b.position.x and x < b.end.x and z >= b.position.z and z < b.end.z:
			h = maxf(h, b.end.y)
	return h


func is_walkable(pos: Vector3) -> bool:
	if map:
		if is_instance_valid(encounter) and encounter.blocks_point(pos): return false
		return map.walkable(pos.x, pos.z)
	var h := ground_height(pos.x, pos.z)
	if h < -20: return false
	for b in _solids:
		if pos.x >= b.position.x - 0.3 and pos.x < b.end.x + 0.3 and pos.z >= b.position.z - 0.3 and pos.z < b.end.z + 0.3 and b.position.y < h + 2.0 and b.end.y > h + 0.15:
			return false
	return true


## Enemies walk the flat floors without terrain collision (the grid keeps them
## out of walls): sliding capsules over 0.25 m voxels is what made it lag.
func hold_enemy(enemy: CharacterBody3D) -> void:
	if map == null: return
	if enemy.collision_mask & Player.TERRAIN_LAYER:
		enemy.collision_mask &= ~Player.TERRAIN_LAYER
	var at := enemy.global_position
	# On the floor, or up on the throne's dais (Morgrave's Iron Barrage).
	enemy.global_position.y = 0.0 if map.walkable(at.x, at.z) else clampf(map.top_at(at.x, at.z), 0.0, 1.0)
	enemy.velocity.y = 0.0


func map_color(x: int, z: int) -> Color:
	if map: return map.map_color(x, z)
	return Color("625e68") if is_walkable(Vector3(x + 0.5, 0, z + 0.5)) else Color("11131a")


func region_at(pos: Vector3) -> String:
	if map: return map.region_at(pos)
	return "The Hollow Castle"


## Bind through NetClient's public fields after its attach_world call this frame.
func _bind_client() -> void:
	if Net.is_client() and Net.client.world == self:
		Net.client.director = enemy_director
		enemy_director.setup(Net.client.player, Net.client.bullets, [], {})


# --- The film stage (hollow_castle.tscn) -----------------------------------------------

func _ready_stage() -> void:
	_surfaces.clear()
	_solids.clear()
	var fine_brushes: Array = []
	for node in $Architecture.get_children():
		if not node is Brush or not node.mesh is BoxMesh: continue
		var bounds: AABB = node.transform * AABB(-node.mesh.size / 2.0, node.mesh.size)
		fine_brushes.append({bounds = bounds, block = node.block, checker = node.checker, walk = node.walk_surface, name = str(node.name)})
		if node.walk_surface: _surfaces.append({bounds = bounds, checker = node.checker, block = node.block})
		else: _solids.append(bounds)
	spawn_point = $Spawn.position
	for prop in $Props.get_children():
		# Overhead decorations obscure the camera.
		if prop.get("kind") in ["chandelier", "chain"]: prop.hide()
	var f := CastleFineGenerator.FINE
	var r := ceili(196.0 * f / 32.0) * 32
	var cache := "" if Net.is_server() else "castle_stage"
	_add_terrain(CastleFineGenerator.new(fine_brushes, [], false),
		AABB(Vector3(-r, -192, -r), Vector3(r * 2, 448, r * 2)), cache,
		[scene_file_path, "res://scripts/world/castle_woods.gd", "res://scripts/world/castle_world.gd",
			"res://scripts/world/surface/surface_blocks.gd", "res://props/castle/castle_prop.gd"], SurfaceBlocks.mesher())
	terrain.scale = Vector3.ONE / f
	terrain.mesh_block_size = 32
	terrain.max_view_distance = 384
	var format := VoxelFormat.new()
	format.set_channel_depth(VoxelBuffer.CHANNEL_TYPE, VoxelBuffer.DEPTH_8_BIT)
	terrain.format = format
	if not Net.is_server():
		terrain.material_override = SurfaceBlocks.material()
