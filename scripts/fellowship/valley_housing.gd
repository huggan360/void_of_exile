class_name ValleyHousing
extends Node
## Fellowship Valley instances on a game server (docs/FELLOWSHIP.md, 5).
## Each instance (realm fvl_<n>) has FellowshipValleyWorld.PLOTS plots. A
## fellowship gets a plot when its first member arrives and keeps it while any
## member is in that instance; every member goes to the same instance. When
## every plot is taken another instance opens. The houses themselves are the
## fellowships' data (account service), so a plot is only a place to show one.

var fellowships: FellowshipServer
## realm id -> {world: FellowshipValleyWorld, plots: {index: fellowship id}}
var instances := {}
## fellowship id -> [realm id, plot index]
var homes := {}
var _next := 1
## Session-only snapshots, keyed by fellowship and account, never characters.
## Only compact display records are kept; account saves remain authoritative.
var _yard_accounts := {}
var _yard_lists := {}
var _pet_poll := 0.0
const PET_POLL_SECONDS := 5.0
const PETS_PER_ACCOUNT := 8  # highest catalogue yard capacity


func _process(delta: float) -> void:
	_pet_poll -= delta
	if _pet_poll > 0.0 or fellowships == null: return
	_pet_poll = PET_POLL_SECONDS
	for fid: int in fellowships.views:
		var previous: Array = _yard_lists.get(fid, [])
		var current := _yard_pets(fid, fellowships.views[fid])
		if current != previous and homes.has(fid):
			_announce(str(homes[fid][0]), int(homes[fid][1]))


func server() -> NetServer: return fellowships.server


## Where a player arriving in the valley goes: their fellowship's plot (opened
## if needed), or as a visitor the instance asked for (a teleport) or the first.
func enter_record(p: Dictionary, destination: String) -> Dictionary:
	var fid := int(p.get("fellowship_id", 0))
	var realm_id := ""
	var arrival := FellowshipValleyWorld.SPAWN_POINT
	if fid != 0 and fellowships.views.has(fid):
		if not homes.has(fid):
			_allocate(fid)
			_world(str(homes[fid][0]))
			fellowships.storage.open_house(fid, str(homes[fid][0]), int(homes[fid][1]), p)
		realm_id = str(homes[fid][0])
		var drive := FellowshipValleyWorld.plot_transform(int(homes[fid][1])) * Vector3(0, 0, 21)
		arrival = Vector3(drive.x, _ground(realm_id, drive), drive.z)
	elif instances.has(destination):
		realm_id = destination
	else:
		for id: String in instances:
			realm_id = id
			break
		if realm_id == "": realm_id = _open()
	_world(realm_id)
	return {id = realm_id, valley = true, name = "Fellowship Valley", arrival_pos = arrival, plots = plots_wire(realm_id),
			visitor = fid == 0 or not homes.has(fid)}


func world_of(realm_id: String) -> GameWorld:
	return instances.get(realm_id, {}).get("world")


func is_valley(realm_id: String) -> bool:
	return instances.has(realm_id)


## Standing on their own fellowship's plot.
func at_home(p: Dictionary) -> bool:
	var home: Array = homes.get(int(p.get("fellowship_id", 0)), [])
	return not home.is_empty() and str(p.get("realm", "")) == str(home[0]) \
			and FellowshipValleyWorld.plot_at(p.pos) == int(home[1])


## Server-side geometry only. Pet wandering is decorative, so food requests
## validate the member's yard bounds and displayed pet identity, never a
## client-reported pet position. Posts have exact shared positions.
func pet_yard_context(p: Dictionary, post := -1) -> Dictionary:
	if not p.get("pos") is Vector3 or not (p.pos as Vector3).is_finite() or not at_home(p): return {}
	var fid := int(p.get("fellowship_id", 0))
	var view: Dictionary = fellowships.views.get(fid, {})
	var data: Dictionary = view.get("data", {})
	var anchors: Dictionary = FellowshipHouse.layout(int(data.get("tier", 1))).get("slots", {})
	for slot_id: String in data.get("slots", {}):
		var slot: Dictionary = data.slots[slot_id]
		var level := clampi(int(slot.get("lvl", 0)), 0, 5)
		if slot.get("c") != "pet_yard" or level == 0 or not anchors.has(slot_id): continue
		var anchor: Array = anchors[slot_id]
		var full := Vector2(float(anchor[4]), float(anchor[5])) if anchor.size() >= 6 else Vector2(14, 24)
		var size := PetYardFence.yard_size(level, full)
		var frame := FellowshipValleyWorld.plot_transform(int(homes[fid][1])) * Transform3D(
			Basis(Vector3.UP, float(anchor[3])), Vector3(float(anchor[0]), float(anchor[1]), float(anchor[2])))
		var local: Vector3 = frame.affine_inverse() * p.pos
		if absf(local.y) > 4.0: continue
		if post >= 0:
			if post >= level - 1 or local.distance_to(PetYardFence.training_post_position(post, size)) > 3.5: continue
		elif not Rect2(-size * 0.5, size).has_point(Vector2(local.x, local.z)):
			continue
		return {level = level, fellowship_id = fid, pets = _yard_pets(fid, view), addons = data.get("pet_addons", []),
				hatchery = (frame * PetYardFence.addon_position("hatching_station", size)).distance_to(p.pos) <= 4.0}
	return {}


## The plot's owner at a position (0 = nobody's).
func owner_at(realm_id: String, pos: Vector3) -> int:
	var index := FellowshipValleyWorld.plot_at(pos)
	return int(instances.get(realm_id, {}).get("plots", {}).get(index, 0)) if index >= 0 else 0


func _open() -> String:
	var id := FellowshipValleyWorld.id_for(_next)
	_next += 1
	instances[id] = {world = null, plots = {}}
	return id


func _allocate(fid: int) -> void:
	var count := FellowshipValleyWorld.PLOTS.size()
	for id: String in instances:
		var plots: Dictionary = instances[id].plots
		for i in count:
			if not plots.has(i):
				plots[i] = fid
				homes[fid] = [id, i]
				_announce(id, i)
				return
	var fresh := _open()
	instances[fresh].plots[0] = fid
	homes[fid] = [fresh, 0]


func _world(realm_id: String) -> void:
	var entry: Dictionary = instances.get(realm_id, {})
	if entry.is_empty():
		instances[realm_id] = {world = null, plots = {}}
		entry = instances[realm_id]
	if entry.world == null:
		var world := FellowshipValleyWorld.new({id = realm_id, valley = true})
		world.server_build = true
		entry.world = world
		server().add_child(world)
		GameServer.set_environment(world)


func _ground(realm_id: String, at: Vector3) -> float:
	var world: GameWorld = world_of(realm_id)
	return world.ground_height(at.x, at.z) if world else at.y


## A player left a valley realm (travel, logout, death).
func left_realm(p: Dictionary, realm_id: String) -> void:
	# NetServer has already removed a logging-out peer from its peer map.
	_remember_pets(p)
	if not instances.has(realm_id): return
	var still := {}
	var anyone := false
	for o: Dictionary in server().peers.values():
		if o == p or not o.get("joined", false) or str(o.get("realm", "")) != realm_id: continue
		anyone = true
		still[int(o.get("fellowship_id", 0))] = true
	var plots: Dictionary = instances[realm_id].plots
	for i: int in plots.keys():
		if not still.has(int(plots[i])):
			fellowships.storage.close_house(int(plots[i]), p)
			homes.erase(int(plots[i]))
			plots.erase(i)
			_announce(realm_id, i)
	if not anyone:
		var world: Node = instances[realm_id].world
		if is_instance_valid(world): world.queue_free()
		instances.erase(realm_id)


## Someone left their fellowship: their old fellowship's plot stays while
## other members are there (left_realm tidies up when they go).
func left_fellowship(p: Dictionary, old_fid: int) -> void:
	var cached: Dictionary = _yard_accounts.get(old_fid, {})
	cached.erase(int(p.get("account_id", 0)))
	if homes.has(old_fid): fellowship_changed(old_fid)


## The fellowship's house changed: everyone in its valley instance sees it.
func fellowship_changed(fid: int) -> void:
	if homes.has(fid): _announce(str(homes[fid][0]), int(homes[fid][1]))


func _announce(realm_id: String, index: int) -> void:
	var fid := int(instances.get(realm_id, {}).get("plots", {}).get(index, 0))
	var wire: Variant = plot_wire(fid) if fid != 0 else null
	for o: Dictionary in server().peers.values():
		if o.get("joined", false) and str(o.get("realm", "")) == realm_id:
			server().social.send(o.player_id, ["valley_plot", realm_id, index, wire])


func plots_wire(realm_id: String) -> Dictionary:
	var out := {}
	var plots: Dictionary = instances.get(realm_id, {}).get("plots", {})
	for i: int in plots:
		out[i] = plot_wire(int(plots[i]))
	return out


## What visitors need to draw a fellowship's house: name, tier, constructions
## and their levels, cosmetics, projects, and decorative member pets.
func plot_wire(fid: int) -> Dictionary:
	var view: Dictionary = fellowships.views.get(fid, {})
	var data: Dictionary = view.get("data", {})
	return {fellowship_id = fid, name = str(view.get("name", "")), tier = int(data.get("tier", 1)),
			slots = data.get("slots", {}), cosmetics = data.get("cosmetics", {}), pet_addons = data.get("pet_addons", []),
			tier_project = data.get("tier_project"), research_project = data.get("research_project"), pets = _yard_pets(fid, view), members = (view.get("members", []) as Array).map(
				func(m: Dictionary) -> int: return int(m.get("account_id", 0)))}


func _remember_pets(p: Dictionary) -> void:
	var fid := int(p.get("fellowship_id", 0))
	var account := int(p.get("account_id", 0))
	if fid <= 0 or account <= 0 or not p.get("pets") is Dictionary: return
	if not _yard_accounts.has(fid): _yard_accounts[fid] = {}
	var state: Dictionary = p.pets
	var records: Array = []
	var owned: Array = state.get("pets", []).duplicate()
	# Training first, then equipped and stable pet ids. Account-local ids are never
	# used alone as an identity on the wire or on the client.
	var equipped := int(state.get("equipped", 0))
	owned.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.has("training") != b.has("training"): return a.has("training")
		if (int(a.id) == equipped) != (int(b.id) == equipped): return int(a.id) == equipped
		return int(a.id) < int(b.id))
	for pet: Dictionary in owned:
		if records.size() >= PETS_PER_ACCOUNT: break
		var species := str(pet.get("species", ""))
		if not PetDefs.SPECIES.has(species): continue
		records.append({id = int(pet.id), owner_id = account, owner_name = str(p.get("name", "")).left(48),
			species = species, rarity = str(pet.get("rarity", "common")),
			name = str(pet.get("name", PetDefs.SPECIES[species].name)).left(48),
			level = clampi(int(pet.get("level", 1)), 1, PetDefs.MAX_LEVEL),
			training = pet.has("training")})
	_yard_accounts[fid][account] = records


func _yard_pets(fid: int, view: Dictionary) -> Array:
	var members := {}
	var online := {}
	for member: Dictionary in view.get("members", []):
		var account := int(member.get("account_id", 0))
		if account > 0: members[account] = str(member.get("name", member.get("username", ""))).left(48)
	for p: Dictionary in server().peers.values():
		var account := int(p.get("account_id", 0))
		if not members.has(account): continue
		if int(p.get("fellowship_id", 0)) == fid:
			_remember_pets(p)
			if p.get("joined", false) and not p.get("dead", false) and not p.get("switching", false) and p.has("pets"):
				var entry: Dictionary = server().pets.accounts.get(account, {})
				online[account] = bool(entry.get("persistent", false))
		elif _yard_accounts.has(fid):
			# A departed member can briefly remain in an old cached service view.
			_yard_accounts[fid].erase(account)
	var cached: Dictionary = _yard_accounts.get(fid, {})
	for account: int in cached.keys():
		if not members.has(account): cached.erase(account)
	var capacity := 0
	for slot: Dictionary in view.get("data", {}).get("slots", {}).values():
		if str(slot.get("c", "")) == "pet_yard":
			capacity = maxi(capacity, int(FellowshipCatalog.level("pet_yard", int(slot.get("lvl", 0))).get("pets", 0)))
	var out: Array = []
	var owners := cached.keys()
	owners.sort()
	# Round robin gives each known owner a place before showing their second pet.
	for index in PETS_PER_ACCOUNT:
		for account: int in owners:
			if out.size() >= capacity: break
			var records: Array = cached[account]
			if index >= records.size(): continue
			var pet: Dictionary = records[index].duplicate()
			pet.owner_online = bool(online.get(account, false))
			if members.get(account, "") != "": pet.owner_name = members[account]
			out.append(pet)
		if out.size() >= capacity: break
	_yard_lists[fid] = out
	return out
