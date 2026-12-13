extends "res://scripts/main.gd"
var _checks := 0
var _failures := 0
var _activations: Array[String] = []
func _parse_args() -> void:
	super._parse_args()
	_args["space-test"] = ""
func _ready() -> void:
	super._ready()
	_run.call_deferred()
	get_tree().create_timer(160.0).timeout.connect(func() -> void:
		print("[legacy-online] TIMEOUT")
		get_tree().quit(2))
func check(ok: bool, label: String) -> bool:
	_checks += 1
	if not ok: _failures += 1
	print("[legacy-online] ", "PASS " if ok else "FAIL ", label)
	return ok
func _wait(condition: Callable, seconds := 20.0) -> bool:
	var until := Time.get_ticks_msec()+int(seconds*1000)
	while not condition.call() and Time.get_ticks_msec()<until: await get_tree().process_frame
	return condition.call()
func _request(operation: String, data: Dictionary = {}) -> bool:
	Legacy.request(operation, data)
	if not await _wait(func() -> bool: return not Legacy.busy): return false
	if Legacy.problem != "": print("[legacy-online] response ", operation, ": ", Legacy.problem)
	return Legacy.problem == ""
func _settled() -> bool:
	return is_instance_valid(world) and not _traveling and not player.frozen and world.is_presentation_ready()
func _walk(at: Vector3) -> bool:
	var until := Time.get_ticks_msec()+12000
	while player.global_position.distance_to(at) > 2.8 and Time.get_ticks_msec()<until:
		var direction := at-player.global_position
		direction.y = 0
		direction = Basis(Vector3.UP, -player.camera_yaw) * direction.normalized()
		player.debug_input = Vector2(direction.x,direction.z)
		await get_tree().process_frame
	player.debug_input = Vector2.ZERO
	return player.global_position.distance_to(at) <= 3.2
func _run() -> void:
	Legacy.activated.connect(func(ability: String) -> void: _activations.append(ability))
	if not check(await _wait(func() -> bool: return Net.is_client() and Net.client.connected and _settled(), 60.0), "connected to isolated service/server and Tavern loaded"):
		get_tree().quit(1)
		return
	check(await _request("state") and Legacy.available()==25, "service preserves 25 granted points below milestone level")
	await get_tree().create_timer(8.2).timeout
	for id in ["combat_sharpened_instinct", "combat_precision", "combat_battle_focus"]:
		check(await _request("choose", {node=id}), "network purchase " + id)
	check(int(Legacy.state.spent)==4 and player.stats.legacy_perks.has("combat_battle_focus"), "account choices replicate into character modifiers")
	check(await _request("choose", {node="combat_quickdraw"}) and int(Legacy.state.spent)==4, "network leaf swap is free")
	check(await _request("choose", {node="combat_battle_focus"}), "restore Battle Focus leaf")
	check(await _request("choose", {node="combat_glass_cannon"}), "child purchase")
	check(not await _request("choose", {node="combat_quickdraw"}), "parent choice locked by child")
	check(await _request("activate"), "active ability commits account cooldown")
	check(player.stats.modifier("fire_rate") >= .14, "Battle Focus applies to character fire rate")
	check(_activations.count("battle_focus")==1 and GameAudio._cooldowns.has("legacy.battle_focus:0"), "confirmed ability plays its dedicated activation cue once")
	hud.legacy_cooldowns._process(0.0)
	check(hud.legacy_cooldowns._cells.battle_focus.ring.active, "networked active effect turns the ability artwork red")
	var cooldown := float(Legacy.state.cooldowns.battle_focus)
	check(not await _request("activate"), "immediate second activation is refused")
	check(_activations.count("battle_focus")==1, "refused activation does not replay the activation cue")
	for id in ["void_void_blood", "void_void_absorption", "void_void_step"]:
		check(await _request("choose", {node=id}), "network dash path " + id)
	var mana_before := stats.mp
	var origin := player.global_position
	var move_action := "move_right"
	player.camera_yaw = 0.0
	for pair: Array in [[Vector3.RIGHT,"move_right"],[Vector3.LEFT,"move_left"],[Vector3.FORWARD,"move_forward"],[Vector3.BACK,"move_back"]]:
		var to := LegacyDash.destination(world, origin, pair[0], 4.0)
		if to.is_finite() and to.distance_to(origin)>3.5: move_action = pair[1]; break
	Input.action_press(move_action)
	await get_tree().create_timer(.08).timeout
	var key := ControlBindings.event_for(AppSettings.bindings["legacy_dash"]) as InputEventKey
	key.pressed = true
	key.shift_pressed = key.physical_keycode == KEY_SHIFT
	check(key.is_action_pressed("legacy_dash"), "physical Shift matches the dash binding")
	var previous_request := Legacy._sequence
	Input.parse_input_event(key)
	await get_tree().process_frame
	check(Legacy._sequence > previous_request, "Shift submits a dash request through the HUD")
	key.pressed = false
	Input.parse_input_event(key)
	check(await _wait(func() -> bool: return not Legacy.busy), "dash reply arrives without an account write")
	Input.action_release(move_action)
	check(Legacy.problem=="" and player._legacy_dash_left>0.0, "server-approved dash starts while walking")
	check(_activations.count("dash")==1 and GameAudio._cooldowns.has("legacy.dash:0"), "successful dash plays its dedicated cue once")
	hud.legacy_cooldowns._process(0.0)
	check(hud.legacy_cooldowns._cells.dash.ring.active, "dash artwork turns red during movement")
	origin = player.global_position
	await get_tree().create_timer(.4).timeout
	check(player.global_position.distance_to(origin) > .3 and player.global_position.distance_to(origin) <= 6.5, "server-approved dash moves within allowed range")
	check(stats.mp <= mana_before - 90.0, "networked dash spends 100 MP, allowing for regeneration")
	check(float(Legacy.state.get("cooldowns", {}).get("dash", 0.0)) <= Legacy.now(), "networked dash has no account cooldown")
	check(not await _request("claim", {window=int(Legacy.offer.window)}), "remote blessing claim rejected away from a crystal")
	var shrine: CrystalShrine
	for site: CrystalShrine in get_tree().get_nodes_in_group("blessing_shrines"):
		if world.is_ancestor_of(site): shrine=site; break
	if check(shrine != null, "Tavern crystal exists beside Mira"):
		check(await _walk(Vector3(20, shrine.global_position.y, -14)) and await _walk(shrine.global_position), "walk to Tavern crystal through normal movement")
		check(await _request("claim", {window=int(Legacy.offer.window)}), "nearby global blessing claim")
		check(not player.stats.blessing.is_empty(), "character receives blessing modifiers")
		check(await _request("remove") and player.stats.blessing.is_empty(), "remove blessing")
		check(await _request("claim", {window=int(Legacy.offer.window)}), "reclaim the same global blessing")
	var held := player.stats.blessing.duplicate(true)
	var old_id := Net.client.character_id
	var others := Account.characters().filter(func(c: Dictionary) -> bool: return int(c.id)!=old_id)
	if check(not others.is_empty(), "isolated fixture has second character"):
		var second := int(others[0].id)
		Net.client.switch_character(second)
		check(await _wait(func() -> bool: return Net.client.character_id==second and _settled()), "switch to a second character")
		check(await _request("state") and player.stats.blessing.is_empty(), "blessing belongs only to its character")
		check(is_equal_approx(float(Legacy.state.cooldowns.battle_focus),cooldown), "active cooldown survives character change")
		check(player.stats.legacy_perks.has("void_void_step"), "Legacy unlocks apply to the second character")
		Net.client.switch_character(old_id)
		check(await _wait(func() -> bool: return Net.client.character_id==old_id and _settled()), "switch back")
		check(await _request("state") and player.stats.blessing==held, "original character keeps its blessing")
	print("[legacy-online] RESULT %d checks, %d failures" % [_checks,_failures])
	Net.leave()
	await get_tree().create_timer(.5).timeout
	get_tree().quit(1 if _failures else 0)
