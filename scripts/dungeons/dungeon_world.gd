class_name DungeonWorld
extends GameWorld
var record: Dictionary
var definition: Dictionary
var layout: DungeonLayout
## Layouts generated ahead of opening (instance id -> DungeonLayout).
static var prepared := {}
var enemy_director := EnemyDirector.new()
var server_build := false
var _biome: BiomeDef
var theme: Dictionary
var _prepared_scenery: DungeonScenery
## Client only: blinking and rippling light in fine themes (GlowRipples).
var glow: GlowRipples
## Winged dungeons (the Hollow Heart): this run's wing, and its gate into the boss.
var wing := {}
var gate_open := false
var _gate: StaticBody3D

func _init(p_record: Dictionary) -> void:
	record = p_record
	realm_id = record.id
	definition = Dungeons.definition(record.dungeon)
	display_name = definition.name
	# Made ahead on a worker thread by the server (DungeonServer), or right here.
	layout = prepared.get(str(record.id)) if prepared.has(str(record.id)) else DungeonLayout.new(definition, int(record.seed))
	prepared.erase(str(record.id))
	half_extent = layout.extent
	spawn_point = layout.spawn
	theme = Dungeons.theme(definition)
	wing = Dungeons.wing(definition, layout)
	if not wing.is_empty(): display_name = "%s - %s" % [definition.name, str(wing.name).capitalize()]
	_biome = Biomes.get_biome(theme.base).duplicate()
	_biome.biome_name = theme.name
	_biome.indoor = true
	# Dungeon discovery is independent of the outdoor biome used for its palette.
	# Both the world fog and minimap read this flag.
	_biome.fog_of_war_enabled = true
	_biome.fog_of_war_opacity = 1.0
	_biome.sky_top_color = theme.sky
	_biome.sky_horizon_color = theme.horizon
	_biome.sun_color = theme.sun
	_biome.sun_energy = theme.sun_energy
	_biome.ambient_energy = theme.ambient
	_biome.volumetric_fog_density = 0.006
	_biome.reveal_radius = theme.reveal
	_biome.fog_of_war_color = theme.fog_of_war
	_biome.fog_color = theme.fog
	_biome.fog_density = 0.004
	_biome.torch_energy = theme.torch
	if theme.has("saturation"): _biome.saturation = float(theme.saturation)

func prepare_load() -> void:
	if definition.get("raid", false): return
	_prepared_scenery = DungeonScenery.new()
	_prepared_scenery.prepare(layout, dress())
	# Own the detached data node immediately, including cancellation paths.
	add_child(_prepared_scenery)

func _ready() -> void:
	var fine: bool = definition.get("fine", false)
	if fine:
		_add_fine_terrain()
	else:
		_add_terrain(DungeonGenerator.new(layout, theme), AABB(Vector3(-half_extent, -8, -half_extent), Vector3(half_extent * 2, 24, half_extent * 2)))
	enemy_director.world = self
	enemy_director.realm_id = realm_id
	enemy_director.remote = Net.is_client()
	add_child(enemy_director)
	if not server_build and not Net.is_server():
		if definition.get("raid", false):
			pass  # RaidInterior supplies the complete authored dressing.
		elif is_instance_valid(_prepared_scenery):
			_prepared_scenery.publish()
		else:
			var scenery := DungeonScenery.new()
			scenery.build(layout, dress())
			add_child(scenery)
		if fine: _add_glow()
		if definition.get("theme", "moss_cave") == "moss_cave":
			var fireflies := DungeonFireflies.new()
			fireflies.build(layout)
			add_child(fireflies)
	_populate()
	if not layout.gate_cells.is_empty(): _build_gate()
	print("[dungeon] %s seed=%d rooms=%d branches=%d treasure=%d miniboss=%d boss=%s" % [realm_id, record.seed, layout.rooms.size(), layout.edges.size(), layout.treasure, layout.miniboss, layout.boss])

## The dressing set (DungeonScenery / FineScenery): a theme's own `dress`, or its id.
func dress() -> String:
	return str(theme.get("dress", definition.get("theme", "moss_cave")))


## Room lights and lamps, the way out and each room's enemies.
func _populate() -> void:
	var fine: bool = definition.get("fine", false)
	for i in layout.rooms.size():
		var room: Dictionary = layout.rooms[i]
		var at := layout.point(i)
		if not server_build and not Net.is_server():
			for side in [-1.0, 1.0]:
				var pos := at + Vector3(side * (room.radius - 2), 0, 0)
				# Fine themes draw their own lamps (DungeonScenery.lamp_spots); only the light is here.
				if fine: _add_light(pos + Vector3.UP * 2.4, theme.light, 2.0, 18.0)
				elif definition.get("theme", "moss_cave") == "moss_cave": _mushroom(pos)
				else: _brazier(pos)
		match room.kind:
			"spawn":
				if not Net.is_server(): DungeonPortal.place(self, {id = "spawn_exit", pos = at + Vector3(0, 0, 4), exit = true, dungeon = record.dungeon, destination = record.get("origin", "hall")})
			"boss": _site(i, [definition.boss])
			"miniboss":
				var lows: Array = wing.get("low_enemies", definition.low_enemies)
				_site(i, [wing.get("miniboss", definition.miniboss), lows[0], lows[0]])
			"treasure": _site(i, [str(definition.get("treasure", "goblin_treasure"))])
			_:
				var rng := RandomNumberGenerator.new()
				rng.seed = int(record.seed) + i * 977
				var members: Array = []
				var lows: Array = wing.get("low_enemies", definition.low_enemies)
				var mids: Array = wing.get("mid_enemies", definition.mid_enemies)
				for k in rng.randi_range(2, 4): members.append(lows[rng.randi_range(0, lows.size() - 1)])
				if rng.randf() < 0.65: members.append(mids[rng.randi_range(0, mids.size() - 1)])
				_site(i, members)


## The Surface's 0.25 m voxels and blocks (FineDungeonGenerator).
func _add_fine_terrain() -> void:
	var f := FineDungeonGenerator.FINE
	# Bounds on whole 32-voxel mesh blocks, or the voxel module can't mesh the edges.
	var r := ceili((half_extent + 2) * f / 32.0) * 32
	_add_terrain(FineDungeonGenerator.new(layout, theme), AABB(Vector3(-r, -32, -r), Vector3(r * 2, 96, r * 2)), "", [],
		SurfaceBlocks.mesher())
	terrain.scale = Vector3.ONE / f
	terrain.mesh_block_size = 32
	terrain.max_view_distance = 320
	var format := VoxelFormat.new()
	format.set_channel_depth(VoxelBuffer.CHANNEL_TYPE, VoxelBuffer.DEPTH_8_BIT)
	terrain.format = format
	if not Net.is_server():
		# Its own copy: the ripples written into it never reach the Surface's.
		terrain.material_override = SurfaceBlocks.material().duplicate()
		(terrain.material_override as ShaderMaterial).set_shader_parameter("roof_cut_enabled", roofed)


func _add_glow() -> void:
	glow = GlowRipples.new()
	var look: Dictionary = theme.get("glow", {})
	for c: Color in look.get("colors", []): glow.chatter_colors.append(c)
	glow.chatter_every = look.get("every", glow.chatter_every)
	add_child(glow)
	if terrain.material_override is ShaderMaterial: glow.watch(terrain.material_override)
	var scenery: DungeonScenery = _prepared_scenery if is_instance_valid(_prepared_scenery) else null
	for child in get_children():
		if child is DungeonScenery: scenery = child
	if scenery:
		glow.chatter_points = scenery.glow_points
		if scenery.glow_material: glow.watch(scenery.glow_material)


func _site(index: int, members: Array) -> void:
	var key := "%s_room_%d" % [realm_id, index]
	var specs: Array = []
	for member in members: specs.append({enemy = member, min = 1, max = 1})
	# A boss or miniboss wakes when you enter its room, not from the room next door.
	var reach := room_reach(layout.point(index))
	Enemies.pack_overrides[key] = {members = specs, respawn_time = -1.0, activate_radius = reach if is_finite(reach) else 42.0}
	enemy_director.add_quest_site({id = key, pack = key, pos = layout.point(index), seed = int(record.seed) + index * 97})

## How near a player must be to wake the boss or miniboss whose room holds
## `pos`: the room itself (its clear core and the doorway). INF elsewhere.
func room_reach(pos: Vector3) -> float:
	for i in layout.rooms.size():
		var room: Dictionary = layout.rooms[i]
		if not str(room.kind) in ["boss", "miniboss"]: continue
		var center := layout.point(i)
		if Vector2(pos.x - center.x, pos.z - center.z).length() <= float(room.radius) + 4.0:
			return float(room.radius) + 3.0
	return INF

## A stone bowl of fire lighting a room (halls, volcanoes, the burning forest).
func _brazier(at: Vector3) -> void:
	_add_light(at + Vector3.UP * 2.2, theme.light, 2.2, 20.0)
	for spec: Array in [[Vector3(0, 0.45, 0), Vector3(0.35, 0.9, 0.35), Color("3a3330"), false],
			[Vector3(0, 1.0, 0), Vector3(0.8, 0.25, 0.8), Color("4a403a"), false], [Vector3(0, 1.25, 0), Vector3(0.5, 0.35, 0.5), theme.light, true]]:
		var part := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = spec[1]
		part.mesh = box
		var material := StandardMaterial3D.new()
		material.albedo_color = spec[2]
		if spec[3]:
			material.emission_enabled = true
			material.emission = spec[2]
			material.emission_energy_multiplier = 2.0
		part.material_override = material
		part.position = at + spec[0]
		add_child(part)


func _mushroom(at: Vector3) -> void:
	_add_light(at + Vector3.UP * 2.5, Color("9cdb77"), 2.0, 22.0)
	for offset: Vector3 in [Vector3.ZERO, Vector3(0.6, 0, 0.4), Vector3(-0.4, 0, 0.5)]:
		var stem := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.18, 0.65, 0.18)
		stem.mesh = box
		stem.position = at + offset + Vector3.UP * 0.3
		add_child(stem)
		var cap := MeshInstance3D.new()
		var cap_mesh := BoxMesh.new()
		cap_mesh.size = Vector3(0.65, 0.22, 0.65)
		cap.mesh = cap_mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("77ad52")
		material.emission_enabled = true
		material.emission = Color("588f39")
		cap.material_override = material
		cap.position = at + offset + Vector3.UP * 0.7
		add_child(cap)

func biome_at(_pos: Vector3) -> BiomeDef:
	return _biome

func ground_height(_x: float, _z: float) -> float:
	return 1.0

func is_walkable(pos: Vector3) -> bool:
	if not gate_open and layout.gate_cells.has(Vector2i(floori(pos.x), floori(pos.z))): return false
	return layout.open(floori(pos.x), floori(pos.z))


## The gate between the wing and the Heart: iron bars in a gold frame, sealed
## until the wing's courtier falls (DungeonServer opens it for everyone).
func _build_gate() -> void:
	_gate = StaticBody3D.new()
	_gate.collision_layer = Player.TERRAIN_LAYER
	_gate.collision_mask = 0
	add_child(_gate)
	_gate.position = layout.gate_center
	var d := Vector3(layout.gate_center.x, 0, layout.gate_center.z).normalized()
	_gate.look_at_from_position(layout.gate_center, layout.gate_center + d, Vector3.UP)
	var width := float(definition.params.get("corridor_radius", 2.5)) * 2.0 + 3.0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, 8.0, 0.8)
	shape.shape = box
	shape.position.y = 4.0
	_gate.add_child(shape)
	if Net.is_server(): return
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("141826")
	iron.metallic = 0.7
	iron.roughness = 0.4
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("ffc84a")
	gold.emission_enabled = true
	gold.emission = Color("ffc84a")
	gold.emission_energy_multiplier = 0.6
	for i in int(width / 0.55) + 1:
		_gate_bar(Vector3(-width * 0.5 + i * 0.55, 3.5, 0), Vector3(0.16, 7.0, 0.16), iron)
	for y in [1.2, 3.8, 6.6]:
		_gate_bar(Vector3(0, y, 0), Vector3(width, 0.22, 0.24), gold)
	var sigil := OmniLight3D.new()
	sigil.light_color = Color("ffd060")
	sigil.light_energy = 1.4
	sigil.omni_range = 8.0
	sigil.position = Vector3(0, 4.0, 0.6)
	_gate.add_child(sigil)


func _gate_bar(at: Vector3, size: Vector3, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = at
	_gate.add_child(mesh)


func open_gate(animated := true) -> void:
	if gate_open: return
	gate_open = true
	if not is_instance_valid(_gate): return
	_gate.collision_layer = 0
	if animated and not Net.is_server():
		create_tween().tween_property(_gate, "position:y", layout.gate_center.y + 8.5, 2.4).set_trans(Tween.TRANS_SINE)
	else:
		_gate.position.y = layout.gate_center.y + 8.5


## World events from NetClient's "castle" route (shared with the Hollow Castle).
func castle_event(ev: Array) -> void:
	if ev.size() > 2 and ev[1] == "castle": ev = ev.slice(1)
	if ev.size() < 2 or ev[0] != "castle": return
	match str(ev[1]):
		"gate_open":  # [animated, who fell]
			var animated := ev.size() > 2 and bool(ev[2])
			open_gate(animated)
			if animated and EventBanner.instance:
				EventBanner.instance.show_event("heart_gate", "THE HEART IS OPEN",
					"%s has fallen - Veyl is waiting" % str(ev[3] if ev.size() > 3 else "The courtier"), UIStyle.GOLD, -1.0, 6.0)

## Enemies walk the flat floor without terrain collision (the layout grid in
## is_walkable already keeps them out of the walls): sliding a capsule over the
## fine 0.25 m voxels cost most of a frame with a room or two awake.
func hold_enemy(enemy: CharacterBody3D) -> void:
	if enemy.collision_mask & Player.TERRAIN_LAYER:
		enemy.collision_mask &= ~Player.TERRAIN_LAYER
	enemy.global_position.y = 1.0
	enemy.velocity.y = 0.0

## Lava cracks apply Burning through the authoritative environment update.
func is_hazard(pos: Vector3) -> bool:
	return layout.is_crack(floori(pos.x), floori(pos.z))

func map_color(x: int, z: int) -> Color:
	if layout.is_crack(x, z):
		return Color("ff6a1a")
	return theme.map if layout.open(x, z) else Color("22232b")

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


func _exit_tree() -> void:
	for index in layout.rooms.size():
		Enemies.pack_overrides.erase("%s_room_%d" % [realm_id, index])
