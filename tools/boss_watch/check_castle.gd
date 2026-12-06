extends Node3D
## Small offline integration check: real waves, key validation and replicated event shape.
const Encounter = preload("res://scripts/world/castle_encounter.gd")
var world: CastleWorld
var player := Player.new()
var bullets := EnemyBullets.new()
var gui := CanvasLayer.new()
func _ready() -> void:
	add_child(gui)
	# Exercise the exact server world factory, in an isolated physics viewport.
	var realm := RealmInstance.new({id = "cst_factory_check", castle = true, name = "Factory Check"})
	add_child(realm)
	assert(realm.world is CastleWorld)
	assert(realm.world.realm_id == "cst_factory_check")
	assert(realm.world.server_build)
	assert(realm.world.gates.states().is_empty())
	realm.queue_free()
	GameServer.debug_godmode = true
	world = CastleWorld.new({id = "cst_check_king", seed = 7})
	add_child(world)
	add_child(bullets)
	player.player_id = GameServer.join(false)
	player.stats = GameServer.character(player.player_id)
	GameServer.enter_realm(player.player_id, world.realm_id)
	add_child(player)
	add_child(player.aim_marker)
	player.set_physics_process(false)
	player.frozen = false
	player.position = Vector3(0, 0, CastleMap.FRONT_Z.x - 6.0)
	bullets.players = [player]
	world.enemy_director.setup(player, bullets, [], {})
	# Skip the Ashwood March and the bridge: this checks the castle's own waves.
	world.encounter._march_started = true
	world.encounter._placed[player.player_id] = 0
	world.encounter._open_ash()
	await get_tree().create_timer(4.5).timeout
	assert(world.encounter.stage == Encounter.KNIGHTS)
	assert(world.encounter._living.size() == 2)
	await _kill(world.encounter._living.duplicate())
	await get_tree().create_timer(4.5).timeout
	assert(world.encounter.stage == Encounter.CHAMPIONS)
	assert(world.encounter._living.size() == 2)
	await _kill(world.encounter._living.duplicate())
	await get_tree().create_timer(2.5).timeout  # their fall (death_time)
	assert(world.encounter.stage == Encounter.KEY)
	var bags := GameServer.bags_in(world.realm_id, player.player_id)
	assert(bags.any(func(b: Dictionary) -> bool: return b.type == "story"))
	var peer := {player_id = player.player_id, realm = world.realm_id, pos = CastleMap.DOOR + Vector3(0, 0, 4)}
	world.encounter.on_action(peer, ["door"])
	assert(world.encounter.stage == Encounter.KEY, "Door opened without key")
	player.stats.give([Items.make("story_throne_key")])
	peer.pos = Vector3.ZERO
	world.encounter.on_action(peer, ["door"])
	assert(world.encounter.stage == Encounter.KEY, "Door opened at a distance")
	peer.pos = CastleMap.DOOR + Vector3(0, 0, 4)
	world.encounter.on_action(peer, ["door"])
	assert(world.encounter.stage == Encounter.THRONE)
	assert(not gui.visible, "Throne boss intro hides the game GUI")
	assert(player.stats.buffs.has_effect("invincible") and GameServer.interacting(player.player_id), "Door interaction keeps the player protected through its cinematic")
	assert(world.encounter._cut_audio.get("event", "") == "boss_intro", "Throne reveal plays the cinematic impact")
	assert(player.stats.find_item("story_throne_key").is_empty())
	world.castle_event([0.0, "castle", "state", Encounter.THRONE])
	await get_tree().create_timer(9.5).timeout
	assert(world.encounter.stage == Encounter.KING)
	assert(gui.visible, "Throne intro restores the GUI when it ends")
	assert(not GameServer.interacting(player.player_id), "Door cinematic releases its interaction protection")
	assert(is_instance_valid(world.encounter.king))
	var rng := RandomNumberGenerator.new()
	rng.seed = 2701
	var found7 := false
	var found8 := false
	for roll in 30:
		for bag in Loot.roll(Enemies.get_def("hollow_king"), {player.player_id:72000}, rng):
			for item in bag.items:
				if item.tier == 7: found7 = true
				if item.tier == 8: found8 = true
	assert(found7 and found8, "King grade loot was capped")
	var arrows := Arrows.new()
	add_child(arrows)
	for id in Items.DIVINE_SETS.Iron:
		var item := Items.make(id)
		if item.is_weapon():
			assert(not item.charge.is_empty())
			assert(arrows._meshes_for(item, item.projectile.style).size() == 2)
	print("[castle-check] Guardians, champions, story chest, key/range checks, key consumption, timestamp events, king spawn and G7/G8/Iron loot passed")
	get_tree().quit()


## Guardians are bosses: their phase thresholds hold a blow, so hit until they fall.
func _kill(guards: Array) -> void:
	for k in 40:
		var alive := false
		for guard in guards:
			if is_instance_valid(guard) and guard.is_alive() and guard.state != Enemy.State.DYING:
				alive = true  # still rising counts: wait for it
				if guard.state == Enemy.State.ACTIVE: guard.take_hit(guard.global_position, Vector3.ZERO, 999999, player)
		if not alive: return
		await get_tree().create_timer(0.3).timeout
