extends "res://tools/test_realm_boss_fights.gd"
## Shield immunity, bounded movement, recovery vulnerability, reset cleanup,
## and the day clock. No asset snapshots or mirrored implementation assertions.

func _run() -> void:
	server = get_tree().root.get_node("WorldServer")
	GameAudio._disabled = true
	GameServer.debug_godmode = true
	_setup_world()
	var boss := _wake("rimeheart_prism")
	await _wait(0.5)
	boss.debug_skip_to(2)
	GameServer.cancel_boss_intro(boss.encounter_id)
	player.frozen = false
	boss.attack_lock = 0.0
	boss._cycle_events.clear()
	boss._scheduled.clear()
	boss._stream = 0.0
	boss.call("_rush_windup")
	var before := boss.hp
	_hit(boss, 100)
	expect(boss.hp == before and boss.immune, "Rush windup protects the boss")
	await _wait(1.2)
	expect(boss.is_charging(), "Rush starts after the warning")
	expect(boss._collider.shape is SphereShape3D and is_equal_approx(boss._collider.shape.radius, 2.5), "Rolling collision matches the larger ball")
	var start := boss.global_position
	await _wait(0.4)
	expect(boss.global_position.distance_to(start) > 2.0, "Rush moves across the arena")
	await _wait(4.6)
	expect(not boss.immune and not boss.is_charging(), "Guard drops after five seconds")
	expect(boss._collider.shape == boss._body_shape, "Recovery restores normal body collision")
	expect(boss.defense == 4 and boss._rush_recovery > 0.0, "Recovery exposes defence four")
	before = boss.hp
	_hit(boss, 100)
	expect(boss.hp < before, "Players can damage the boss during recovery")
	expect(Vector2(boss.position.x, boss.position.z).length() < 24.0, "Rush stays in the arena")
	await _wait(3.1)
	expect(boss.defense == int(boss.boss_def.phases[2].defense), "Defence restores after recovery")
	boss.call("_rush_windup")
	await _wait(1.1)
	boss.reset_attempt()
	expect(not boss.immune and not boss.is_charging() and boss._rush_left == 0.0, "Encounter reset cancels rush and guard")
	expect(boss._rush_passage.is_empty(), "Reset restores player collision")
	expect(DayNight.night(0.5) < 0.01 and DayNight.night(0.0) > 0.99, "Noon and midnight lighting")
	expect(is_equal_approx(DayNight.night(0.15), DayNight.night(0.85)), "Dawn and dusk share the same light curve")
	# The resin boss now uses real lob trajectories, with a landing point
	# fixed at release. Moving the target must not steer a bomb in flight.
	var pack := EnemyPack.new()
	pack.site = {id = "amber_bomb_fixture", pos = Vector3.ZERO}
	var amber := EnemyDirector._make_actor(Enemies.get_def("amber_colossus")).setup(Enemies.get_def("amber_colossus"), pack, director) as Boss
	director.add_child(amber)
	await _wait(0.5)
	amber.state = Enemy.State.ACTIVE
	amber.phase = 3
	amber._cycle_events.clear()
	amber._scheduled.clear()
	player.frozen = false
	player.global_position = Vector3(0, 0, 14)
	amber.call("_resin_lob")
	await _wait(0.8)
	var lobs: Array = bullets._shots.filter(func(shot: Dictionary) -> bool: return shot.has("lob_land"))
	expect(not lobs.is_empty(), "Amber Colossus throws an arcing resin bomb")
	if not lobs.is_empty():
		var land: Vector3 = lobs[0].lob_land
		expect(lobs[0].pos.y > 1.0, "Resin bomb rises above the ground during flight")
		player.global_position = Vector3(10, 0, 14)
		await _wait(0.2)
		expect(lobs[0].lob_land == land, "Resin bomb keeps its warned landing point when the player moves")
	world.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("BATTLE EFFECTS: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures else 0)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, true).timeout
