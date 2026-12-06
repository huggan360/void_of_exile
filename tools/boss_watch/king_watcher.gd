extends Node3D
## Standalone offline Hollow Castle fights; no account/login or live service calls.
## Default: Morgrave in the throne hall. `--guardians`: the two Oathsworn
## Knights in the court, then the two Ashen Champions (both bars side by side).
## `--fast` big damage, `--shots` phase stills (/tmp/hollow_king_phase_N.png),
## `--seconds=N` quit after N s. Keys: P pause, D auto damage, R replay, Escape.
var world: CastleWorld
var player := Player.new()
var bullets := EnemyBullets.new()
var boss: Boss
var _clock := 0.0
var _pulse := 0.0
var _auto := true
var _phase := -2
var _label: Label
var _bars := BossBars.new()
var _limit := 0.0
var _fast := false
var _shots := false
var _guardians := false
var _center := CastleMap.ARENA
var _shot_index := 0


func _ready() -> void:
	GameServer.debug_godmode = true
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="): _limit = float(arg.get_slice("=", 1))
		if arg == "--fast": _fast = true
		if arg == "--shots": _shots = true
		if arg == "--guardians": _guardians = true
	world = CastleWorld.new({id = "cst_watch_king", seed = 1})
	add_child(world)
	add_child(bullets)
	player.player_id = GameServer.join(false)
	player.stats = GameServer.character(player.player_id)
	GameServer.enter_realm(player.player_id, world.realm_id)
	player.ground_height = world.ground_height
	player.hazard = world.is_hazard
	add_child(player)
	player.set_physics_process(false)
	player.input_locked = true
	player.frozen = false
	_center = CastleMap.COURT_CENTER if _guardians else CastleMap.ARENA
	player.position = _center + Vector3(0, 0, 12)
	bullets.players = [player]
	world.enemy_director.setup(player, bullets, [], {})
	world.encounter.set_physics_process(false)
	var environment := WorldEnvironment.new()
	environment.environment = preload("res://scenes/castle/castle_environment.tres")
	add_child(environment)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-56, -28, 0)
	moon.light_energy = 0.8
	add_child(moon)
	player.camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	player.camera.size = 46
	player.camera.far = 300
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(22, 140)
	layer.add_child(_label)
	layer.add_child(_bars)
	_bars.position.y = 16
	if _guardians:
		world.encounter.stage = world.encounter.KNIGHTS
		world.encounter._spawn_pair("castle_knight", [Vector3(-8, 0, -80), Vector3(8, 0, -80)], 1.5)
		print("[king-watch] The Oathsworn Knights. P pause, D auto damage, R replay, Escape close.")
	else:
		boss = world.encounter.start_king()
		boss.died.connect(func(_enemy: Enemy) -> void:
			print("[king-watch] king defeated; completion signal delivered")
			if _fast: get_tree().create_timer(1.0).timeout.connect(func() -> void: get_tree().quit()))
		print("[king-watch] Castle throne fight loaded. P pause, D auto damage, R replay, Escape close.")


func _fighters() -> Array:
	if not _guardians: return [boss] if is_instance_valid(boss) else []
	return world.encounter._living.filter(func(e: Enemy) -> bool: return is_instance_valid(e))


func _process(delta: float) -> void:
	_clock += delta
	if _limit > 0 and _clock > _limit: get_tree().quit()
	if not is_instance_valid(world): return
	player.camera.global_position = _center + Vector3(0, 54, 36)
	player.camera.look_at(_center + Vector3(0, 2, -2))
	var a := _clock * 0.19
	player.global_position = _center + Vector3(sin(a) * 12, 0, cos(a) * 12)
	GameServer.report_position(player.player_id, world.realm_id, player.global_position)
	player.model.animate(0.4, delta)
	_bars.track_list(Boss.active_near(player.global_position, 2))
	var fighters := _fighters()
	if fighters.is_empty():
		if _guardians and world.encounter.stage == world.encounter.CHAMPIONS:
			_label.text = "The champions are coming..."
		else:
			_label.text = ("Guardians defeated" if _guardians else "Morgrave defeated") + " - R replay - Escape close"
			if _guardians and _fast and _clock > 5.0: get_tree().quit()
		return
	var lead: Boss = fighters[0]
	var key := lead.phase + (10 if _guardians and world.encounter.stage == world.encounter.CHAMPIONS else 0)
	if key != _phase and lead.state == Enemy.State.ACTIVE:
		_phase = key
		print("[king-watch] %s phase=%d hp=%d" % [lead.def.enemy_name, lead.phase + 1, lead.hp])
		_shot_index += 1
		if _shots: _screenshot(_shot_index)
	_pulse -= delta
	if _auto and _pulse <= 0:
		_pulse = 0.5
		for fighter: Boss in fighters:
			if fighter.state != Enemy.State.ACTIVE: continue
			fighter.take_hit(fighter.global_position + Vector3.UP, Vector3.ZERO, ceili(fighter.max_hp / (25.0 if _fast else 180.0)) + fighter.defense, player)
			for role in fighter._support.keys():
				for helper: Enemy in fighter.support(role).duplicate():
					helper.take_hit(helper.global_position + Vector3.UP, Vector3.ZERO, ceili(helper.max_hp / (5.0 if _fast else 30.0)) + helper.defense, player)
	_label.text = "%s - phase %d - %d HP\nP pause - D auto damage %s - R replay - Escape close" % [lead.def.enemy_name, lead.phase + 1, lead.hp, "ON" if _auto else "OFF"]


func _screenshot(index: int) -> void:
	await get_tree().create_timer(2.0).timeout
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/hollow_king_phase_%d.png" % index)


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	match event.keycode:
		KEY_ESCAPE: get_tree().quit()
		KEY_R: get_tree().reload_current_scene()
		KEY_D: _auto = not _auto
		KEY_P:
			for fighter in _fighters(): fighter.set_physics_process(not fighter.is_physics_processing())
