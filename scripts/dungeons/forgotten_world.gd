class_name ForgottenWorld
extends DungeonWorld
## The Forgotten (docs/dungeons/THE_FORGOTTEN.md), behind the Ferryman. Big rooms walled by
## dead forest (FineScenery "forgotten"), a large wooden square in the far room (the
## layout's boss room) and a small wooden plate in every other room.
##
## One monument stands on a plate at a time. Break it (it never shoots back) and a light
## ripple runs out from it, black grass growing behind the ripple, and one of the three
## bosses comes to the wooden square. When that boss falls the next monument rises in a
## room that has not had one; after the last room's boss the way out opens on the square.
## No room twice. No boss intro camera here (BossDef.no_intro_camera).
const SQUARE := 7.0  # half size of the wooden square (m)
const PLATE := 1.8
const UNWEPT_CHANCE := 0.25

var order: Array[int] = []  # room indexes that get a monument, in turn
var used := 0
var boss_up := false
var finished := false
var _rng := RandomNumberGenerator.new()


func _init(p_record: Dictionary) -> void:
	super(p_record)
	_rng.seed = int(record.seed) + 70123
	for i in range(2, layout.rooms.size()): order.append(i)
	# The same order on the server and every client (the seed).
	for i in range(order.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var swap := order[i]
		order[i] = order[j]
		order[j] = swap


func square() -> Vector3:
	return layout.point(1)


func _populate() -> void:
	var client := not server_build and not Net.is_server()
	var lows: Array = definition.get("forgotten_low", [])
	var mids: Array = definition.get("forgotten_mid", [])
	var rng := RandomNumberGenerator.new()
	rng.seed = int(record.seed) + 977
	for i in layout.rooms.size():
		var room: Dictionary = layout.rooms[i]
		var at := layout.point(i)
		if client:
			for side in [-1.0, 1.0]:
				_add_light(at + Vector3(side * (room.radius - 2), 0, 0) + Vector3.UP * 2.6, theme.light, 1.4, 16.0)
		match room.kind:
			"spawn":
				if not Net.is_server(): DungeonPortal.place(self, {id = "spawn_exit", pos = at + Vector3(0, 0, 4), exit = true, dungeon = record.dungeon, destination = record.get("origin", "hall")})
			"boss":
				if client: _wood(at, SQUARE, true)
			_:
				if client: _wood(at, PLATE, false)
				var members: Array = []
				for k in rng.randi_range(2, 4): members.append(lows[rng.randi() % lows.size()])
				if rng.randf() < 0.6: members.append(mids[rng.randi() % mids.size()])
				_pack("room_%d" % i, at + Vector3(rng.randf_range(-4, 4), 0, rng.randf_range(-4, 4)), members, 26.0)
	if Net.is_server() or server_build or not Net.is_client():
		if not order.is_empty(): _monument(order[0])


func _pack(id: String, at: Vector3, members: Array, radius: float) -> void:
	var key := "%s_%s" % [realm_id, id]
	var specs: Array = []
	for member in members: specs.append({enemy = member, min = 1, max = 1})
	Enemies.pack_overrides[key] = {members = specs, respawn_time = -1.0, activate_radius = radius}
	enemy_director.add_quest_site({id = key, pack = key, pos = at, seed = int(record.seed) + hash(id) % 10007})


func _monument(room: int) -> void:
	_pack("monument_%d" % used, layout.point(room), ["forgotten_monument"], 70.0)


## Server: something died here (DungeonServer.enemy_killed).
func forgotten_killed(def: EnemyDef, pos: Vector3) -> void:
	if finished: return
	if def.id == "forgotten_monument" and not boss_up:
		boss_up = true
		var bosses: Array = definition.get("bosses", [])
		var pick: String = bosses[2] if _rng.randf() < UNWEPT_CHANCE else bosses[_rng.randi() % 2]
		_pack("boss_%d" % used, square(), [pick], 60.0)
		Net.server._to_realm(realm_id, Vector3.INF, ["forgotten", "broken", pos, pick])
	elif def is BossDef and def.id in definition.get("bosses", []):
		boss_up = false
		used += 1
		if used < order.size():
			_monument(order[used])
			Net.server._to_realm(realm_id, Vector3.INF, ["forgotten", "monument", layout.point(order[used]), used, order.size()])
		else:
			finished = true
			Net.server.dungeons.spawn(realm_id, square() + Vector3(0, 0, 3), str(record.dungeon), true)
			Net.server._to_realm(realm_id, Vector3.INF, ["forgotten", "done"])


## Client: what the server says happened.
func forgotten_event(args: Array) -> void:
	if args.is_empty(): return
	match str(args[0]):
		"broken":  # [where, which boss]
			var at: Vector3 = args[1]
			GlowRipples.emit(self, at, Color("eef2f8"), {speed = 9.0, width = 2.2, range = 60.0, strength = 1.6})
			var bloom := ForgottenBloom.new()
			bloom.position = at
			add_child(bloom)
			GameAudio.play("raid.wake", at)
			FellowshipCelebration.play(get_tree().root, "THE MONUMENT FALLS", "%s comes to the wooden square." % Enemies.get_def(str(args[2])).enemy_name, Color("e8ecf2"), "")
		"monument":  # [where, how many fell, of how many]
			GlowRipples.emit(self, args[1], Color("bfc6d0"), {speed = 6.0, width = 1.6, range = 30.0})
			if args.size() > 3:
				var hud: Hud = get_tree().get_first_node_in_group("hud") as Hud
				if hud: hud.toasts.push("Another monument rises (%d of %d)." % [int(args[2]) + 1, int(args[3])], Color("e8ecf2"), 4.0)
		"done":
			if glow: glow.set_level(0.6, 2.0)


## The big wooden square (or a small plate): planks on low posts, a little above the mud.
func _wood(at: Vector3, half: float, big: bool) -> void:
	var root := Node3D.new()
	root.position = at
	add_child(root)
	var plank := StandardMaterial3D.new()
	plank.albedo_color = Color("5a4a3a")
	plank.roughness = 0.95
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("3a3028")
	var width := 0.5
	var n := int(half * 2.0 / width)
	for i in n:
		var board := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(width - 0.04, 0.12, half * 2.0 - (0.2 if i % 3 == 0 else 0.0))
		board.mesh = box
		board.material_override = dark if i % 5 == 2 else plank
		board.position = Vector3(-half + width * 0.5 + i * width, 0.08 + (0.02 if i % 2 == 0 else 0.0), 0)
		root.add_child(board)
	if big:
		for corner in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(1, 0, 1)]:
			var post := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.4, 2.4, 0.4)
			post.mesh = box
			post.material_override = dark
			post.position = corner * (half - 0.2) + Vector3.UP * 1.2
			root.add_child(post)


func _exit_tree() -> void:
	super()
	for key: String in Enemies.pack_overrides.keys():
		if key.begins_with(realm_id + "_"): Enemies.pack_overrides.erase(key)
