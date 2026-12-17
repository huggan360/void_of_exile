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
func left_fellowship(_p: Dictionary, old_fid: int) -> void:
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
## and their levels, cosmetics, and the projects being built.
func plot_wire(fid: int) -> Dictionary:
	var view: Dictionary = fellowships.views.get(fid, {})
	var data: Dictionary = view.get("data", {})
	return {fellowship_id = fid, name = str(view.get("name", "")), tier = int(data.get("tier", 1)),
			slots = data.get("slots", {}), cosmetics = data.get("cosmetics", {}),
			tier_project = data.get("tier_project"), members = (view.get("members", []) as Array).map(
				func(m: Dictionary) -> int: return int(m.get("account_id", 0)))}
