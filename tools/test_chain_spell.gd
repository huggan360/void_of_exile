extends "res://tools/test_realm_boss_fights.gd"

class ChainDummy:
	extends Enemy
	var damage_taken := 0
	func _ready() -> void:
		def = EnemyDef.new()
		def.body_height = 2.0
		hp = 100000
		state = State.ACTIVE
		collision_layer = Player.ENEMY_LAYER
		var shape := CollisionShape3D.new()
		var ball := SphereShape3D.new()
		ball.radius = 0.4
		shape.shape = ball
		shape.position.y = 1.0
		add_child(shape)
		set_process(false)
		set_physics_process(false)
	func receive_weapon_hit(_at: Vector3, _dir: Vector3, damage: int, _item: Item, _secondary := false, _source: Node = null) -> void:
		damage_taken += damage
		hp -= damage

func _run() -> void:
	server = get_tree().root.get_node("WorldServer")
	GameAudio._disabled = true
	_setup_world()
	player.global_position = Vector3.ZERO
	var enemies: Array[ChainDummy] = []
	for i in 5:
		var enemy := ChainDummy.new()
		enemy.position = Vector3(3.0 + i * 4.0, 0, 0)
		world.add_child(enemy)
		enemies.append(enemy)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var four := Items.make("D_spell_ofthestormeye")
	var route := SpellChain.targets(player, four)
	expect(route.size() == 4, "Chain caps at four targets even when five are available")
	for i in route.size(): expect(route[i] == enemies[i], "Chain chooses nearest unhit enemy at hop %d" % i)
	for id in ["G3_spell", "G4_spell", "D_spell_ofstorm"]:
		var item := Items.make(id)
		expect(SpellChain.targets(player, item).size() == int(SpellActions.CHAINS[id]), "Spell quality controls the number of targets: " + id)
	var points := SpellChain.cast(player, four, 1.0)
	expect(points.size() == 5, "Replicated path contains caster plus four hit points")
	for i in 4: expect(enemies[i].damage_taken == four.ring.damage, "Each target takes damage once")
	expect(enemies[4].damage_taken == 0, "Fifth enemy takes no damage")
	var wall := StaticBody3D.new()
	wall.collision_layer = Player.OBSTACLE_LAYER
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 4, 6)
	collider.shape = box
	wall.add_child(collider)
	wall.position = Vector3(5, 1, 0)
	world.add_child(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	expect(SpellChain.targets(player, four).size() == 1, "A solid wall blocks the next chain hop")
	player.stats.gear.spell = Items.make("G3_spell")
	player.stats.mp = 100.0
	var cost: float = player.stats.gear.spell.ring.cost
	expect(GameServer.request_ring(player.player_id), "Chain cast accepts payment")
	expect(is_equal_approx(player.stats.mp, 100.0 - cost), "Chain pays MP once for the whole cast")
	expect(not GameServer.request_ring(player.player_id), "Cooldown rejects a repeated cast")
	GameServer._players[player.player_id].ring_ready = 0
	player.stats.buffs.add("quiet", 2.0, 1, "test")
	expect(not GameServer.request_ring(player.player_id), "Quiet prevents a chain cast")
	world.queue_free()
	await get_tree().process_frame
	print("CHAIN SPELL: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)
