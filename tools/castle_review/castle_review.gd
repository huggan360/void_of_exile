extends Node3D
## Stills of the playable Hollow Castle (CastleMap): both camps, a lane, a
## clearing, the Crossing, the bridgehead, the bridge, the court and the hall.
## `-- --seed=N --out=<dir>` (defaults: seed 1, /tmp/castle_review).
var world: CastleWorld
var player := Player.new()
var bullets := EnemyBullets.new()

func _ready() -> void:
	var seed_value := 1
	var out := "/tmp/castle_review"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="): seed_value = int(arg.get_slice("=", 1))
		if arg.begins_with("--out="): out = arg.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(out)
	GameServer.debug_godmode = true
	var t0 := Time.get_ticks_msec()
	world = CastleWorld.new({id = "cst_review", seed = seed_value})
	world.prepare_load()
	print("[castle-review] map built in %d ms; camps %s" % [Time.get_ticks_msec() - t0, world.map.spawns])
	add_child(world)
	add_child(bullets)
	player.player_id = GameServer.join(false)
	player.stats = GameServer.character(player.player_id)
	GameServer.enter_realm(player.player_id, world.realm_id)
	player.ground_height = world.ground_height
	add_child(player)
	player.set_physics_process(false)
	player.input_locked = true
	world.enemy_director.setup(player, bullets, [], {})
	world.encounter.set_physics_process(false)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 150, 0)
	sun.light_color = Color("ffc890")
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("2a1a2a")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("8a7080")
	env.environment.ambient_light_energy = 0.8
	add_child(env)
	var map := world.map
	var lane: PackedVector2Array = map.lanes[0]
	var mid := lane[lane.size() / 2]
	var spots := {
		camp = map.spawns[0], lane = Vector3(mid.x, 0, mid.y), clearing = map.clearings[0].pos,
		crossing = CastleMap.CROSSING, bridgehead = CastleMap.BRIDGEHEAD + Vector3(0, 0, 6),
		bridge = Vector3(0, 0, -10), court = CastleMap.COURT_CENTER, hall = CastleMap.ARENA,
	}
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): only = arg.get_slice("=", 1)
	if only == "enemies":
		spots = {enemies = map.clearings[0].pos}
		var pack := EnemyPack.new()
		pack.site = {id = "review", pack = "", pos = spots.enemies, seed = 1}
		var ids := ["ash_footman", "ember_archer", "cinder_hound", "march_standard", "ash_footman"]
		for k in ids.size():
			var def := Enemies.get_def(ids[k])
			var actor := Enemy.new().setup(def, pack, world.enemy_director)
			actor.position = spots.enemies + Vector3((k - 2) * 3.0, 0, -3.0)
			world.enemy_director.add_child(actor)
			actor.set_physics_process(false)
			actor.hp = roundi(actor.max_hp * [1.0, 0.8, 0.45, 0.2, 0.65][k])
	elif only != "":
		spots = {only: spots[only]}
	for name: String in spots:
		var at: Vector3 = spots[name]
		player.global_position = at
		var t := Time.get_ticks_msec()
		await get_tree().create_timer(1.0).timeout
		while not world.terrain.is_area_meshed(world.terrain.global_transform.affine_inverse() * AABB(at - Vector3(20, 4, 20), Vector3(40, 8, 40))):
			await get_tree().process_frame
			if Time.get_ticks_msec() - t > 30000: break
		var wait := Time.get_ticks_msec() - t
		player.camera.global_position = at + (Vector3(0, 12, 9) if name == "enemies" else Vector3(0, 30, 22))
		player.camera.look_at(at)
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
		print("[castle-review] %s meshed in %d ms" % [name, wait])
	get_tree().quit()
