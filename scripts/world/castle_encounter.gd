extends Node3D
## The Hollow Castle's run (docs/ENDGAME.md), on CastleMap's layout. The
## authority owns progression, inventory and actors; clients replay events.
##
##   WOODS     players land at this run's two camps (dealt in turn). On each
##             lane a warband musters at the first clearing and marches for the
##             castle; camp guards hold the second clearing and the Crossing.
##             Every marcher that reaches the bridgehead makes Morgrave tougher.
##   BRIDGE    the garrison (and every arrival) holds the bridge.
##   ENTRANCE  the Gate of Ash rises. Stepping into the court drops the
##             portcullis behind you:
##   KNIGHTS   two Oathsworn Knights rise and fight as a pair (CastleGuardian).
##   CHAMPIONS the alcoves' rubble bursts and two Ashen Champions stride out.
##   KEY       the last champion drops the Throne Key; it opens the throne door.
##   THRONE    the procession into the hall; Morgrave rises from his throne.
##   KING      the fight (hollow_king.gd). DONE when he falls (his death opens
##             the Reliquary portal, EnemyDef.portal_drop).
signal king_defeated(realm_id: String)
const DOOR := CastleMap.DOOR
const GATE_Z := CastleMap.GATE_Z
const ASH_Z := CastleMap.ASH_GATE_Z
## Stages (docs/ENDGAME.md). Clients get them in "state" events.
enum { WOODS, BRIDGE, ENTRANCE, KNIGHTS, CHAMPIONS, KEY, THRONE, KING, DONE }
## Each warband member that reaches the castle makes Morgrave this much tougher, up to the cap.
const ARRIVAL_TOUGHNESS := 0.02
const ARRIVAL_CAP := 0.3
const WOODS_LIMIT := 150.0  # seconds after the last band sets off: stragglers reach the castle
const MUSTER := [22.0, 34.0]  # seconds before each lane's warband marches
var world: CastleWorld
var stage := WOODS
var _marchers: Array[Enemy] = []
var _marches: Array[CastleMarch] = []
var arrived := 0
var _arrivals: Array[String] = []
var _placed := {}  # player id -> camp index
var _march_started := false
var _march_line := ""
var _woods_deadline := INF
var _pack := EnemyPack.new()
var _living: Array[Enemy] = []
var king: Boss
var _gate: StaticBody3D
var _ash_gate: StaticBody3D
var _door: StaticBody3D
var _plugs: Array[StaticBody3D] = []
var _target: InteractionTarget
var _seen: Array = []
var _last_positions := {}
var _camera: Camera3D
var _prior_camera: Camera3D
var _camera_tween: Tween
var _cut_serial := 0
var _cut_player: Player
var _prior_lock := false
var _seated: CreatureModel
var _hidden_gui: Array[CanvasLayer] = []
var _cut_audio := {}
var _line_clock := 0.0


func _process(_delta: float) -> void:
	if is_instance_valid(_camera): _hide_gui(get_tree().root)

func _hide_gui(node: Node) -> void:
	if node is CanvasLayer and node.get_viewport() == get_viewport() and node.visible:
		if not node in _hidden_gui: _hidden_gui.append(node)
		node.hide()
	for child in node.get_children(): _hide_gui(child)


func _ready() -> void:
	_pack.site = {id = "castle_encounter", pack = "", pos = CastleMap.COURT_CENTER, seed = 4107}
	_pack.respawn_time = -1.0
	_gate = _barrier(Vector3(0, 0, GATE_Z), CastleMap.PASSAGE_X * 2.0, 8.0, "portcullis")
	_gate.position.y = 8.5
	_gate.collision_layer = 0
	_ash_gate = _barrier(Vector3(0, 0, ASH_Z), CastleMap.PASSAGE_X * 2.0, 10.0, "gate")
	_door = _barrier(DOOR, CastleMap.PASSAGE_X * 2.0, 10.0, "door")
	for side in [-1.0, 1.0]:
		var gap := CastleMap.ALCOVE_GAP
		var plug := _barrier(Vector3(side * CastleMap.ALCOVE_PLUG_X, 0, (gap.x + gap.y) * 0.5), gap.y - gap.x, 6.0, "rubble")
		plug.rotation.y = PI * 0.5
		_plugs.append(plug)
	_target = InteractionTarget.new()
	_target.title = "The Throne Room"
	_target.description = "An iron door seals the last king's throne."
	_target.action_text = "Use the Throne Key"
	_target.reach = 8.0
	_target.difficulty = 7.0
	_target.large = true
	_target.enabled = false
	_target.position = DOOR + Vector3(0, 0, 3.0)
	_target.activated.connect(func(player: Node3D) -> void:
		if Net.is_client(): Net.client.send_action("castle", ["door"])
		else: on_action({player_id = player.player_id, realm = world.realm_id, pos = player.global_position}, ["door"]))
	add_child(_target)
	_seated = CreatureModel.new("hollow_king")
	_seated.position = CastleMap.THRONE_SEAT
	_seated.scale = Vector3.ONE * 0.85
	_seated.rotation.y = PI
	add_child(_seated)
	_seated.boss_pose("sit", 86400.0)
	_seated.animate(0.0, 2.0)


func _physics_process(delta: float) -> void:
	if is_instance_valid(_seated) and _seated.visible: _seated.animate(0.0, delta)
	if Net.is_client() or world.enemy_director.bullets == null: return
	var players := world.enemy_director.players
	if players.is_empty(): return
	if Net.is_server():
		var ids: Array = []
		for peer: Dictionary in Net.server.peers.values():
			if peer.get("realm", "") != world.realm_id or peer.get("dead", false): continue
			ids.append(peer.player_id)
			var pos: Vector3 = peer.pos
			var previous: Vector3 = _last_positions.get(peer.player_id, pos)
			if not _placed.has(peer.player_id) and stage <= BRIDGE:
				pos = _land(peer.player_id)
			elif _crosses_closed(previous, pos):
				var safe: Vector3 = previous if not blocks_point(previous) else _fallback(previous)
				_warp(peer.player_id, safe)
				pos = safe
			_last_positions[peer.player_id] = pos
		if ids != _seen:
			_seen = ids
			broadcast("state", _state_args())
	else:
		for player in players:
			if is_instance_valid(player) and not _placed.has(player.player_id) and stage <= BRIDGE: _land(player.player_id)
	match stage:
		WOODS:
			if not _march_started: _start_march()
			else: _tick_march()
		BRIDGE: _update_march_line()
		ENTRANCE:
			for player in players:
				if is_instance_valid(player) and not player.frozen and player.global_position.z < CastleMap.FRONT_Z.x - 3.0:
					_start_guardians()
					break


## Somewhere safe on the right side of whatever is shut.
func _fallback(at: Vector3) -> Vector3:
	if stage < ENTRANCE: return Vector3(0, 0, ASH_Z + 4.0)
	if stage < THRONE and at.z < CastleMap.FRONT_Z.x: return Vector3(0, 0, DOOR.z + 6.0)
	return Vector3(0, 0, GATE_Z - 6.0)


func _crosses_closed(a: Vector3, b: Vector3) -> bool:
	var across := func(z: float, half: float) -> bool: return (a.z - z) * (b.z - z) < 0.0 and absf(b.x) < half
	if stage < ENTRANCE and across.call(ASH_Z, CastleMap.PASSAGE_X + 1.0): return true
	if stage >= KNIGHTS and across.call(GATE_Z, CastleMap.PASSAGE_X + 1.0): return true
	if stage < THRONE and across.call(DOOR.z, CastleMap.PASSAGE_X + 1.0): return true
	if stage < CHAMPIONS:
		for side in [-1.0, 1.0]:
			if (a.x - side * CastleMap.ALCOVE_PLUG_X) * (b.x - side * CastleMap.ALCOVE_PLUG_X) < 0.0 and b.z > CastleMap.ALCOVE_GAP.x - 1.0 and b.z < CastleMap.ALCOVE_GAP.y + 1.0:
				return true
	return false


func blocks_point(pos: Vector3) -> bool:
	if absf(pos.x) < CastleMap.PASSAGE_X + 0.5:
		if stage < ENTRANCE and absf(pos.z - ASH_Z) < 0.9: return true
		if stage >= KNIGHTS and absf(pos.z - GATE_Z) < 0.9: return true
		if stage < THRONE and absf(pos.z - DOOR.z) < 1.2: return true
	if stage < CHAMPIONS and absf(absf(pos.x) - CastleMap.ALCOVE_PLUG_X) < 1.0 and pos.z > CastleMap.ALCOVE_GAP.x and pos.z < CastleMap.ALCOVE_GAP.y:
		return true
	return false


func broadcast(kind: String, args: Array = []) -> void:
	var event: Array = ["castle", kind]
	event.append_array(args)
	world.castle_event(event)
	if Net.is_server(): Net.server._to_realm(world.realm_id, Vector3.INF, event)


# --- The Amberwood and the bridge ------------------------------------------------------

func _state_args() -> Array:
	return [stage, arrived, _march_line]


## A newly arrived player goes to the next of the run's two camps.
func _land(id: int) -> Vector3:
	var spawns := world.map.spawns
	var index := _placed.size() % spawns.size()
	var nth := int(_placed.size() / spawns.size())
	_placed[id] = index
	var at: Vector3 = spawns[index] + Vector3((nth % 3 - 1) * 1.8, 0, int(nth / 3) * 1.8)
	_warp(id, at)
	print("[castle] player %d lands at camp %d %s" % [id, index, at])
	return at


func _start_march() -> void:
	_march_started = true
	var count := maxi(1, world.enemy_director.players.size())
	var extra := int((count - 1) / 3)
	var now := Time.get_ticks_msec() / 1000.0
	var map := world.map
	for l in map.lanes.size():
		var muster: Dictionary = map.clearings[l * 2]
		var hold: Dictionary = map.clearings[l * 2 + 1]
		var pack := EnemyPack.new()
		pack.site = {id = "march_%d" % l, pack = "", pos = muster.pos, seed = 5100 + l}
		pack.respawn_time = -1.0
		var march := CastleMarch.new(map.routes[l], now + float(MUSTER[l % 2]))
		pack.patrol = march
		_marches.append(march)
		var ids: Array[String] = ["march_standard"]
		for k in 3 + extra: ids.append("ash_footman")
		for k in 2 + extra: ids.append("ember_archer")
		for k in 2 + extra: ids.append("cinder_hound")
		for k in ids.size():
			var at: Vector3 = muster.pos + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / ids.size()) * (0.0 if k == 0 else 4.0)
			var actor := _spawn_foe(ids[k], pack, at, count)
			if k == 0: pack.leader = actor
		# The second clearing's camp guard never marches.
		var guards := EnemyPack.new()
		guards.site = {id = "camp_%d" % l, pack = "", pos = hold.pos, seed = 5200 + l}
		guards.respawn_time = -1.0
		for k in 4:
			_spawn_foe(["ember_archer", "ash_footman", "ember_archer", "cinder_hound"][k], guards, hold.pos + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 4.0 + 0.5) * 6.0, count, false)
	var crossing := EnemyPack.new()
	crossing.site = {id = "crossing", pack = "", pos = CastleMap.CROSSING, seed = 5290}
	crossing.respawn_time = -1.0
	for k in 3:
		_spawn_foe("ash_footman" if k == 1 else "ember_archer", crossing, CastleMap.CROSSING + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 3.0) * 5.0, count, false)
	_woods_deadline = now + float(MUSTER.max()) + WOODS_LIMIT
	morgrave_says("Two roads to my door, and a warband on each. Stop them, if you can.")
	_update_march_line(true)


func _spawn_foe(id: String, pack: EnemyPack, at: Vector3, players: int, counts := true) -> Enemy:
	var definition := Enemies.get_def(id).duplicate(true) as EnemyDef
	definition.hp = roundi(definition.hp * (1.0 + 0.2 * (players - 1)))
	var actor := Enemy.new().setup(definition, pack, world.enemy_director)
	var spot := Campaigns.open_spot(at, world)
	actor.position = spot if spot.is_finite() else at
	actor.position.y = 0.0
	pack.members.append(actor)
	world.enemy_director.add_child(actor)
	if counts:
		_marchers.append(actor)
		actor.died.connect(_marcher_died)
	else:
		actor.died.connect(func(dead: Enemy) -> void:
			if is_instance_valid(dead.pack): dead.pack._on_member_died(dead)
			world.enemy_director.enemy_killed.emit(dead))
	return actor


func _tick_march() -> void:
	var late := Time.get_ticks_msec() / 1000.0 > _woods_deadline
	for actor: Enemy in _marchers.duplicate():
		if not is_instance_valid(actor) or not actor.is_alive(): continue
		# Wherever a fight leaves them, that is where they pick the road up again.
		if actor.state != Enemy.State.ACTIVE: actor._home = actor.global_position
		if actor.pack.patrol is CastleMarch:
			var to := CastleMap.BRIDGEHEAD - actor.global_position
			if Vector2(to.x, to.z).length() < 5.0 or late:
				actor.set_meta(&"arrived", true)
				actor.despawn()
	_update_march_line()


func _update_march_line(force := false) -> void:
	_line_clock -= get_physics_process_delta_time()
	if not force and _line_clock > 0.0: return
	_line_clock = 0.5
	var line := ""
	if stage == WOODS:
		line = "%d of the warbands in the Amberwood   %d reached the castle" % [_marchers.size(), arrived]
		if _marches.all(func(m: CastleMarch) -> bool: return not m.started()):
			var first := INF
			for march in _marches: first = minf(first, march.wait_left())
			if first < INF: line = "The warbands march in %d s - stop them before they reach the bridge" % ceili(first)
	elif stage == BRIDGE:
		line = "%d hold the bridge" % _marchers.size()
	if line != _march_line:
		_march_line = line
		broadcast("march", [arrived, line])


func _marcher_died(actor: Enemy) -> void:
	_marchers.erase(actor)
	if is_instance_valid(actor.pack): actor.pack._on_member_died(actor)
	if actor.has_meta(&"arrived"):
		arrived += 1
		_arrivals.append(actor.def.id)
	else:
		world.enemy_director.enemy_killed.emit(actor)
	if not _marchers.is_empty(): return
	if stage == WOODS: _start_bridge()
	elif stage == BRIDGE: _open_ash()


func _start_bridge() -> void:
	stage = BRIDGE
	broadcast("bridge")
	morgrave_says("The woods are lost. Then break my bridge." if arrived == 0 else "%d of mine reached the bridge. They wait for you there." % arrived)
	var count := maxi(1, world.enemy_director.players.size())
	var pack := EnemyPack.new()
	pack.site = {id = "bridge", pack = "", pos = Vector3(0, 0, -10), seed = 5300}
	pack.respawn_time = -1.0
	var ids: Array[String] = ["march_standard", "ash_footman", "ash_footman", "ember_archer", "ember_archer", "ember_archer"]
	ids.append_array(_arrivals.slice(0, 16))
	for k in ids.size():
		var at := Vector3((k % 3 - 1) * 3.5, 0, -30.0 + (k / 3) * 5.0)
		var actor := _spawn_foe(ids[k], pack, at, count)
		if k == 0: pack.leader = actor
	_update_march_line(true)


func _open_ash() -> void:
	stage = ENTRANCE
	morgrave_says("The gate is open. Come in, then.")
	_march_line = ""
	broadcast("ash_open")
	broadcast("state", _state_args())


# --- The guardians ---------------------------------------------------------------------

func _start_guardians() -> void:
	stage = KNIGHTS
	# Everyone in the gatehouse is drawn in before the portcullis falls.
	var index := 0
	for player in world.enemy_director.players:
		if not is_instance_valid(player) or player.frozen: continue
		var at: Vector3 = player.global_position
		if at.z > GATE_Z - 1.0 and absf(at.x) < CastleMap.PASSAGE_X + 1.0 and at.z < CastleMap.FRONT_Z.y + 2.0:
			_warp(player.player_id, Vector3((index % 5 - 2) * 1.8, 0, GATE_Z - 6.0))
			index += 1
	broadcast("gate_close")
	morgrave_says("My oathsworn. Kneel no longer.")
	broadcast("cutscene", ["guardians", 3.5])
	_spawn_pair("castle_knight", [Vector3(-8, 0, -80), Vector3(8, 0, -80)], 3.0)


func _spawn_pair(id: String, spots: Array, delay: float) -> void:
	_living.clear()
	for at: Vector3 in spots:
		var definition := Enemies.get_def(id)
		var actor := EnemyDirector._make_actor(definition).setup(definition, _pack, world.enemy_director)
		actor.position = at
		_pack.members.append(actor)
		_living.append(actor)
		world.enemy_director.add_child(actor)
		actor.died.connect(_guard_died)
		if actor is Boss:
			(actor as Boss).encounter_center = at if id == "castle_knight" else CastleMap.COURT_CENTER + Vector3(signf(at.x) * 9.0, 0, 0)
	for actor in _living: actor.model.boss_pose("kneel" if id == "castle_knight" else "cast", delay)
	await get_tree().create_timer(delay).timeout
	for actor in _living:
		if not is_instance_valid(actor): continue
		actor.model.boss_pose("rise", 0.8)
		if actor is Boss: (actor as Boss)._begin_fight()


func _guard_died(actor: Enemy) -> void:
	_living.erase(actor)
	_pack._on_member_died(actor)
	world.enemy_director.enemy_killed.emit(actor)
	for other in _living:
		if is_instance_valid(other) and other.has_method("partner_fell"): other.partner_fell()
	if not _living.is_empty(): return
	if stage == KNIGHTS:
		stage = CHAMPIONS
		broadcast("holes_open")
		morgrave_says("Champions. Show them the old fire.")
		await get_tree().create_timer(1.6).timeout
		_spawn_pair("castle_champion", CastleMap.ALCOVES, 2.0)
	elif stage == CHAMPIONS:
		stage = KEY
		GameServer.spawn_bag(world.realm_id, [Items.make("story_throne_key")], actor.global_position, GameServer.PUBLIC, "story")
		broadcast("key_dropped", [actor.global_position])
		morgrave_says("So. Bring me the key, then.")


## Called by NetServer's "castle" action. Never trust a client stage or key claim.
func on_action(p: Dictionary, args: Array) -> void:
	if Net.is_client() or args != ["door"] or stage != KEY: return
	if str(p.get("realm", "")) != world.realm_id: return
	var pos: Vector3 = p.get("pos", Vector3.INF)
	if Vector2(pos.x - DOOR.x, pos.z - DOOR.z).length() > 9.0: return
	var stats := GameServer.character(int(p.get("player_id", 0)))
	if stats == null: return
	var key := stats.find_item("story_throne_key")
	if key.is_empty(): return
	stats.take(key)
	stage = THRONE  # consume and advance atomically, before the first await
	broadcast("door_open")
	_gather(DOOR + Vector3(0, 0, 5.0), 9.0)
	broadcast("cutscene", ["throne", 8.0])
	for z in [DOOR.z - 3.0, DOOR.z - 7.0, DOOR.z - 11.0]:
		await get_tree().create_timer(0.9).timeout
		_gather(Vector3(0, 0, z), 0.0)
	await get_tree().create_timer(2.2).timeout
	broadcast("king_rise")
	await get_tree().create_timer(3.5).timeout
	start_king(false)


func _gather(at: Vector3, duration: float) -> void:
	var ids: Array = []
	var index := 0
	for player in world.enemy_director.players:
		if not is_instance_valid(player) or player.frozen: continue
		ids.append(player.player_id)
		_warp(player.player_id, at + Vector3((index % 5 - 2) * 1.8, 0, floori(index / 5.0) * 1.8))
		index += 1
	if duration > 0.0: GameServer.begin_boss_intro(get_instance_id(), world.realm_id, ids, duration)


func _warp(id: int, pos: Vector3) -> void:
	_last_positions[id] = pos
	GameServer.report_position(id, world.realm_id, pos)
	if Net.is_server(): Net.server.social.warp(id, world.realm_id, pos)
	for player in world.enemy_director.players:
		if is_instance_valid(player) and player.player_id == id: player.global_position = pos


func start_king(play_intro := true) -> Boss:
	if is_instance_valid(king): return king
	stage = KING
	broadcast("state", _state_args())
	_pack.site.pos = CastleMap.ARENA
	var definition := Enemies.get_def("hollow_king")
	if arrived > 0:
		# Every marcher that reached the castle stands with him.
		definition = definition.duplicate(true) as EnemyDef
		definition.hp = roundi(definition.hp * (1.0 + minf(ARRIVAL_CAP, arrived * ARRIVAL_TOUGHNESS)))
	king = EnemyDirector._make_actor(definition).setup(definition, _pack, world.enemy_director) as Boss
	king.position = CastleMap.THRONE_SEAT
	_pack.members.append(king)
	_pack.leader = king
	world.enemy_director.add_child(king)
	king.encounter_center = CastleMap.ARENA
	king.died.connect(_king_died)
	if play_intro: king.activate()
	else: king._begin_fight()
	return king


func _king_died(actor: Enemy) -> void:
	stage = DONE
	_pack._on_member_died(actor)
	world.enemy_director.enemy_killed.emit(actor)
	broadcast("king_dead", [actor.global_position])
	king_defeated.emit(world.realm_id)
	world.king_defeated.emit(world.realm_id)


# --- Clients ------------------------------------------------------------------------------

## Full event arrays, including ["castle", kind, ...], from NetClient or offline tools.
func apply_event(ev: Array) -> void:
	if ev.size() > 2 and ev[1] == "castle": ev = ev.slice(1)
	if ev.size() < 2 or ev[0] != "castle": return
	match str(ev[1]):
		"state":
			stage = int(ev[2])
			if ev.size() > 3: arrived = int(ev[3])
			if ev.size() > 4: _march_line = str(ev[4])
			_set_gate(stage >= KNIGHTS, false)
			_set_ash_gate(stage < ENTRANCE, false)
			if stage >= CHAMPIONS: _open_plugs(false)
			if stage >= THRONE: _open_door(false)
			_seated.visible = stage < KING
		"march":
			arrived = int(ev[2])
			_march_line = str(ev[3])
		"bridge": stage = maxi(stage, BRIDGE)
		"ash_open":
			stage = maxi(stage, ENTRANCE)
			_set_ash_gate(false, true)
		"gate_close":
			stage = maxi(stage, KNIGHTS)
			_set_gate(true, true)
		"holes_open":
			stage = maxi(stage, CHAMPIONS)
			_open_plugs(true)
		"key_dropped": stage = maxi(stage, KEY)
		"door_open":
			stage = maxi(stage, THRONE)
			_open_door(true)
		"cutscene":
			if not Net.is_server(): _cutscene(str(ev[2]), float(ev[3]))
		"king_rise": _seated.boss_pose("rise", 1.0)
		"king_dead":
			stage = DONE
			_seated.visible = false
	_target.enabled = stage == KEY


func _set_ash_gate(closed: bool, animated: bool) -> void:
	_ash_gate.collision_layer = Player.TERRAIN_LAYER if closed else 0
	var y := 0.0 if closed else 11.0
	if animated: create_tween().tween_property(_ash_gate, "position:y", y, 2.2).set_trans(Tween.TRANS_SINE)
	else: _ash_gate.position.y = y


func _set_gate(closed: bool, animated: bool) -> void:
	_gate.collision_layer = Player.TERRAIN_LAYER if closed else 0
	var y := 0.0 if closed else 8.5
	if animated:
		create_tween().tween_property(_gate, "position:y", y, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		if closed and not Net.is_server():
			CameraShake.shake_at(world.to_global(Vector3(0, 0, GATE_Z)), 0.35, 30.0)
			GameAudio.play("hazard.slam", world.to_global(Vector3(0, 0, GATE_Z)), {cooldown = 0.2})
	else: _gate.position.y = y


func _open_door(animated: bool) -> void:
	_door.collision_layer = 0
	if animated: create_tween().tween_property(_door, "position:y", 11.0, 1.8).set_trans(Tween.TRANS_SINE)
	else: _door.position.y = 11.0


## The rubble in the alcoves' openings bursts; the stones tumble away.
func _open_plugs(animated: bool) -> void:
	for plug in _plugs:
		if not plug.visible: continue
		plug.collision_layer = 0
		if not animated:
			plug.hide()
			continue
		if not Net.is_server():
			HazardLook.blast(self, plug.global_position + Vector3.UP * 1.5, 4.0, Color("ff8a3a"), true)
			CameraShake.shake_at(plug.global_position, 0.4, 40.0)
		for block in plug.get_children():
			if not block is Node3D: continue
			var tw := create_tween().set_parallel(true)
			tw.tween_property(block, "position", (block as Node3D).position + Vector3(randf_range(-2, 2), -6, randf_range(-3, 3)), 1.1)
			tw.tween_property(block, "rotation", Vector3(randf(), randf(), randf()) * 3, 1.1)
		get_tree().create_timer(1.2).timeout.connect(func() -> void: if is_instance_valid(plug): plug.hide())


func _cutscene(kind: String, duration: float) -> void:
	_cut_serial += 1
	var serial := _cut_serial
	if _camera_tween: _camera_tween.kill()
	if not is_instance_valid(_camera):
		_prior_camera = get_viewport().get_camera_3d()
		_cut_player = world.enemy_director.player
		if is_instance_valid(_cut_player):
			_prior_lock = _cut_player.input_locked
			_cut_player.input_locked = true
			_cut_player.begin_interaction(get_instance_id())
		_camera = Camera3D.new()
		add_child(_camera)
		if is_instance_valid(_prior_camera): _camera.environment = _prior_camera.environment
	_camera.make_current()
	var throne := kind == "throne"
	_hide_gui(get_tree().root)
	if throne:
		GameAudio.stop(_cut_audio, .08)
		_cut_audio = GameAudio.play("boss_intro", Vector3.INF, {bus="SFX", priority=3, duration=duration})
	_camera.global_position = world.to_global(Vector3(11, 10, -118) if throne else Vector3(6, 14, -60))
	var look := world.to_global(CastleMap.THRONE_SEAT + Vector3(0, 4, 0) if throne else Vector3(0, 2, -80))
	_camera.look_at(look)
	_camera_tween = create_tween()
	_camera_tween.tween_property(_camera, "global_position", _camera.global_position + (Vector3(-8, 1, -6) if throne else Vector3(-6, 1, -4)), duration)
	await get_tree().create_timer(duration).timeout
	if serial != _cut_serial: return
	_restore_camera()


func _restore_camera() -> void:
	GameAudio.stop(_cut_audio, .12)
	_cut_audio = {}
	for gui in _hidden_gui:
		if is_instance_valid(gui): gui.show()
	_hidden_gui.clear()
	if is_instance_valid(_prior_camera): _prior_camera.make_current()
	if is_instance_valid(_cut_player):
		_cut_player.input_locked = _prior_lock
		_cut_player.end_interaction(get_instance_id())
	if is_instance_valid(_camera): _camera.queue_free()
	_camera = null


func _exit_tree() -> void:
	_restore_camera()
	GameServer.cancel_boss_intro(get_instance_id())


## A barrier across x at `at` (`width` wide): a portcullis, the iron-bound Gate
## of Ash, the throne door, or a heap of rubble.
func _barrier(at: Vector3, width: float, height: float, look: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Player.TERRAIN_LAYER
	body.collision_mask = 0
	body.position = at
	add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, height, 1.0)
	shape.shape = box
	shape.position.y = height * 0.5
	body.add_child(shape)
	if Net.is_server(): return body
	var iron := Color("1c1e26")
	match look:
		"portcullis":
			for i in int(width / 0.75) + 1: _box(body, Vector3(i * 0.75 - width * 0.5, height * 0.5, 0), Vector3(0.2, height, 0.25), iron, 0.8)
			for y in [1.2, 3.6, 6.0]: _box(body, Vector3(0, y, 0), Vector3(width, 0.25, 0.35), Color("2c2e38"), 0.8)
			for i in int(width / 0.75) + 1: _box(body, Vector3(i * 0.75 - width * 0.5, -0.25, 0), Vector3(0.14, 0.5, 0.14), Color("3a3c46"), 0.9)
		"gate":
			for i in int(width / 1.0):
				_box(body, Vector3(i + 0.5 - width * 0.5, height * 0.5, 0), Vector3(0.94, height, 0.6), Color("3a2418") if i % 2 else Color("4a2e1c"), 0.0)
			for y in [1.5, height * 0.5, height - 1.5]: _box(body, Vector3(0, y, 0.35), Vector3(width, 0.4, 0.12), iron, 0.8)
			_box(body, Vector3(0, height * 0.5, 0.45), Vector3(1.4, 1.4, 0.1), Color("ff7a2a"), 0.0, 2.5)
		"door":
			_box(body, Vector3(0, height * 0.5, 0), Vector3(width, height, 0.8), Color("20222c"), 0.6)
			for x in range(-5, 6, 2): _box(body, Vector3(x, height * 0.5, 0.45), Vector3(0.22, height - 0.6, 0.12), Color("8a7a52"), 0.9)
			_box(body, Vector3(0, height * 0.62, 0.5), Vector3(2.4, 2.4, 0.1), Color("e0b04a"), 0.9, 1.4)
		"rubble":
			var rng := RandomNumberGenerator.new()
			rng.seed = int(at.x * 13.0)
			for k in 34:
				var s := rng.randf_range(0.8, 1.7)
				var p := Vector3(rng.randf_range(-width * 0.5, width * 0.5), rng.randf_range(0.4, height - 0.6) * (1.0 - absf(rng.randf_range(-1, 1)) * 0.3), rng.randf_range(-0.4, 0.4))
				_box(body, p, Vector3(s, s * 0.8, s), [Color("46454e"), Color("55545c"), Color("3a3a42")][k % 3], 0.0)
	return body


func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color, metal := 0.0, glow := 0.0) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metal
	material.roughness = 0.4 if metal > 0.5 else 0.85
	if glow > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = glow
	mesh.material_override = material
	mesh.position = at
	parent.add_child(mesh)


## Morgrave speaks to everyone in the castle in the chat (no banner).
func morgrave_says(text: String) -> void:
	if not Net.is_server(): return
	for p: Dictionary in Net.server.peers.values():
		if p.get("joined", false) and p.get("realm", "") == world.realm_id:
			Net.server.social.send(p.player_id, ["chat", "npc", "Morgrave", 0, text, ""])
