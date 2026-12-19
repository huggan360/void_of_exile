class_name RaidWorld
extends DungeonWorld
## Inside a raid place (docs/RAIDS.md). The plan (RaidPlans) is fixed; the run's seed
## picks which chest spots hold a chest and of what kind, which wards stand and where
## the second hoard is. Server and clients roll the same from the record's seed, so
## only what happens (opened, put out, woken) crosses the wire.
##
## Keepers sleep at their posts and only wake when someone comes close (WAKE_RADIUS):
## you can slip past them. Unlocking a hoard while a ward still burns wakes every
## keeper and calls the place's guardians to the hoard.
const WAKE_RADIUS := 9.0
const WOKEN_RADIUS := 220.0
const CACHE_CHANCE := 0.55
const EXTRA_HOARD := 0.35
const WARD_CHANCE := 0.8

var site_id := ""
var site := {}
## [{index, pos, yaw, type}] for this run. Hoards first.
var chests: Array[Dictionary] = []
## [{index, pos, yaw}] the wards that stand this run.
var wards: Array[Dictionary] = []
var lit := {}  # ward index -> true while it burns
var woken := false
var opened := {}  # chest index -> bag id (server) or true (client)
var _packs: Array[String] = []
var _chest_props := {}  # client: index -> LootBag
var _ward_props := {}  # client: index -> RaidWard


func _init(p_record: Dictionary) -> void:
	super(p_record)
	site_id = RaidSites.for_dungeon(str(record.dungeon))
	site = RaidSites.site(site_id)
	_roll()


func _roll() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(record.seed) + 55013
	var spots: Dictionary = layout.spots
	var hoards: Array = (spots.get("hoard", []) as Array).duplicate()
	var extra: Array = spots.get("hoard_extra", [])
	if not extra.is_empty() and rng.randf() < EXTRA_HOARD: hoards.append(extra[rng.randi() % extra.size()])
	var index := 0
	for at: Vector3 in hoards:
		chests.append({index = index, pos = at, yaw = _facing(at, rng), type = RaidLoot.roll_type(true, rng)})
		index += 1
	for at: Vector3 in spots.get("chests", []):
		var filled := rng.randf() < CACHE_CHANCE
		var kind := RaidLoot.roll_type(false, rng)
		if filled: chests.append({index = index, pos = at, yaw = _facing(at, rng), type = kind})
		index += 1
	var spots_w: Array = spots.get("wards", [])
	for i in spots_w.size():
		if rng.randf() < WARD_CHANCE or wards.size() < 2 - (spots_w.size() - 1 - i):
			wards.append({index = i, pos = spots_w[i], yaw = _facing(spots_w[i], rng)})
			lit[i] = true


## A chest or ward turns its back to the nearest wall.
func _facing(at: Vector3, rng: RandomNumberGenerator) -> float:
	var best := rng.randi() % 4
	var room := -1
	for k in 4:
		var d := Vector2i([0, 1, 0, -1][k], [1, 0, -1, 0][k])
		var free := 0
		while free < 12 and layout.open(floori(at.x) + d.x * (free + 1), floori(at.z) + d.y * (free + 1)): free += 1
		if free > room:
			room = free
			best = k
	# The chest's front (its latch) is local -z: turn it to face the open way.
	return [PI, -PI * 0.5, 0.0, PI * 0.5][best]


func chest(index: int) -> Dictionary:
	for c in chests:
		if int(c.index) == index: return c
	return {}


func ward(index: int) -> Dictionary:
	for w in wards:
		if int(w.index) == index: return w
	return {}


func lit_count() -> int:
	return lit.size()


func _populate() -> void:
	var client := not server_build and not Net.is_server()
	for i in layout.rooms.size():
		var room: Dictionary = layout.rooms[i]
		var at := layout.point(i)
		if client:
			for side in [-1.0, 1.0]:
				_add_light(at + Vector3(side * (room.radius - 2), 0, 0) + Vector3.UP * 2.4, theme.light, 2.0, 18.0)
		if room.kind == "spawn" and not Net.is_server():
			DungeonPortal.place(self, {id = "spawn_exit", pos = at + Vector3(0, 0, 4), exit = true, dungeon = record.dungeon, destination = record.get("origin", "hall")})
	var rng := RandomNumberGenerator.new()
	rng.seed = int(record.seed) + 977
	var lows: Array = definition.get("raid_low", [])
	var mids: Array = definition.get("raid_mid", [])
	var posts: Array = layout.spots.get("posts", [])
	for i in posts.size():
		var members: Array = []
		for k in rng.randi_range(1, 2): members.append(lows[rng.randi() % lows.size()])
		if rng.randf() < 0.4: members.append(mids[rng.randi() % mids.size()])
		_raid_pack("post_%d" % i, posts[i], members, WAKE_RADIUS)
	if client:
		for c in chests: _place_chest(c)
		for w in wards: _place_ward(w)
		(func() -> void: RaidStatus.refresh(self)).call_deferred()


func _raid_pack(id: String, at: Vector3, members: Array, radius: float) -> void:
	var key := "%s_%s" % [realm_id, id]
	var specs: Array = []
	for member in members: specs.append({enemy = member, min = 1, max = 1})
	Enemies.pack_overrides[key] = {members = specs, respawn_time = -1.0, activate_radius = radius}
	enemy_director.add_quest_site({id = key, pack = key, pos = at, seed = int(record.seed) + _packs.size() * 97})
	_packs.append(key)


## Server: every keeper wakes and the guardians come for the hoard.
func wake() -> void:
	if woken: return
	woken = true
	for key in _packs:
		if Enemies.pack_overrides.has(key): Enemies.pack_overrides[key].activate_radius = WOKEN_RADIUS
	var keepers: Array = definition.get("keepers", [])
	for c in chests:
		if RaidLoot.is_hoard(str(c.type)) and not keepers.is_empty():
			_raid_pack("guard_%d" % int(c.index), c.pos + Vector3(0, 0, 3), keepers, WOKEN_RADIUS)


func put_out(index: int) -> void:
	lit.erase(index)
	if _ward_props.has(index): (_ward_props[index] as RaidWard).put_out(true)


func wire_state() -> Dictionary:
	var open := {}
	for i in opened: open[i] = true
	return {lit = lit.keys(), woken = woken, opened = open.keys()}


## Client: the events RaidServer sends ([op, ...]).
func raid_event(args: Array) -> void:
	if args.is_empty(): return
	match str(args[0]):
		"state":
			var state: Dictionary = args[1]
			var still: Array = state.get("lit", [])
			for i: int in lit.keys():
				if not i in still:
					lit.erase(i)
					if _ward_props.has(i): (_ward_props[i] as RaidWard).put_out(false)
			woken = bool(state.get("woken", false))
			for i: int in state.get("opened", []): _chest_opened(i, false)
			RaidStatus.refresh(self)
		"opened":  # [index, bag id, who]
			_chest_opened(int(args[1]), true)
			ChestReveal.show_for(self, int(args[2]), str(args[3]))
		"ward":  # [index, who]
			put_out(int(args[1]))
			var w := ward(int(args[1]))
			if not w.is_empty(): GameAudio.play("raid.ward_out", w.pos)
			RaidStatus.refresh(self)
		"wake":  # [who]
			woken = true
			GameAudio.play("raid.wake")
			if glow: glow.set_level(-0.4, 0.6, 2.5)
			FellowshipCelebration.play(get_tree().root, "%s WAKES" % str(definition.name).to_upper().trim_prefix("THE "),
				"%s unlocked a hoard while the %s burned." % [str(args[1]), str(site.get("wards", "wards"))], Color("ff6a5a"), "")
			RaidStatus.refresh(self)


func _chest_opened(index: int, animated: bool) -> void:
	opened[index] = true
	var prop: LootBag = _chest_props.get(index)
	if is_instance_valid(prop):
		_chest_props.erase(index)
		if animated:
			if RaidLoot.is_hoard(str(chest(index).get("type", ""))): GameAudio.play("raid.unlock", prop.global_position)
			GameAudio.play("fellowship.chest_open", prop.global_position)
		prop.queue_free()


func _place_chest(c: Dictionary) -> void:
	if opened.has(int(c.index)): return
	var prop := LootBag.new({id = -1000 - int(c.index), type = c.type, expires = 1 << 62, pos = c.pos, yaw = c.yaw})
	add_child(prop)
	var target := RaidChestTarget.new()
	target.world = self
	target.index = int(c.index)
	target.hoard = RaidLoot.is_hoard(str(c.type))
	target.title = LootBag.display_name(str(c.type))
	target.position = Vector3(0, 0.4, 0)
	prop.add_child(target)
	_chest_props[int(c.index)] = prop


func _place_ward(w: Dictionary) -> void:
	var prop := RaidWard.new()
	prop.style = str(site.get("style", "manor"))
	prop.color = site.get("color", Color.WHITE)
	prop.position = w.pos
	prop.rotation.y = float(w.yaw)
	add_child(prop)
	if not lit.has(int(w.index)): prop.put_out(false)
	var target := InteractionTarget.new()
	target.title = str(site.get("ward", "Ward"))
	target.action_text = str(site.get("verb", "Put out"))
	target.hold = true
	target.reach = 3.0
	target.position = Vector3(0, 0.6, 0)
	var index := int(w.index)
	target.activated.connect(func(_p: Node3D) -> void:
		if lit.has(index) and Net.is_client(): Net.client.send_action("raid", ["ward", index]))
	prop.add_child(target)
	prop.target = target
	_ward_props[index] = prop


func _exit_tree() -> void:
	super()
	for key in _packs: Enemies.pack_overrides.erase(key)
