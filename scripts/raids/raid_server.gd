class_name RaidServer
extends Node
## Raids on the authoritative server (docs/RAIDS.md): who goes in, chests, wards and
## waking the keepers. Travel reuses DungeonServer's grants and way home.
##
## A party (or a lone player) has one run of a place at a time: everyone who enters
## that place while the run lasts comes into the same instance. A new run of the same
## place starts at most every RUN_LOCK seconds per account, so the chests can't be
## farmed by stepping out and in again.
const RUN_LOCK := 1200.0
## How long an empty run stays open to come back to.
const RUN_LIFE := 2400.0
const CHEST_REACH := 3.4
const WARD_REACH := 3.6
## Party members this close to the door go in together.
const TOGETHER := 30.0

var server: NetServer
var runs := {}  # run key -> {instance, site, started}
var _started := {}  # account id -> {site: Net.now() of their last new run}
var _serial := 0


func on_action(p: Dictionary, args: Array) -> void:
	if args.is_empty() or p.dead or p.switching or not p.joined: return
	match str(args[0]):
		"enter": if args.size() == 2: enter(p, str(args[1]))
		"chest": if args.size() == 2: open_chest(p, int(args[1]))
		"ward": if args.size() == 2: put_out(p, int(args[1]))


func _world(p: Dictionary) -> RaidWorld:
	var realm: RealmInstance = server.realms.get(p.realm)
	return realm.world as RaidWorld if realm and realm.world is RaidWorld else null


func _run_key(p: Dictionary, site_id: String) -> String:
	var party := server.social.party_for(p.player_id)
	return "%s:%s" % [site_id, ("party%d" % int(party.id)) if not party.is_empty() else ("solo%d" % int(p.account_id))]


func enter(p: Dictionary, site_id: String) -> void:
	var site := RaidSites.site(site_id)
	var realm: RealmInstance = server.realms.get(p.realm)
	if site.is_empty() or realm == null or not realm.world is IslandWorld: return
	var door := RaidSites.door(site_id)
	if Vector2(p.pos.x, p.pos.z).distance_to(Vector2(door.x, door.z)) > RaidSites.ENTRANCE_REACH + 2.0: return
	var key := _run_key(p, site_id)
	var run: Dictionary = runs.get(key, {})
	var fresh := run.is_empty() or not server.realms.has(str(run.instance)) or Net.now() - float(run.started) > RUN_LIFE
	if fresh:
		var last := float(_started.get(int(p.account_id), {}).get(site_id, -INF))
		var wait := RUN_LOCK - (Net.now() - last)
		if wait > 0.0:
			server.social.system(p.player_id, "%s is still stirring after your last raid. Come back in %d min." % [site.get("name", Dungeons.definition(str(site.dungeon)).name), ceili(wait / 60.0)])
			return
		if run.get("preparing", false): return
		_serial += 1
		var instance := "dng_%s_%d" % [site.dungeon, _serial]
		run = {instance = instance, site = site_id, started = Net.now(), preparing = true}
		runs[key] = run
		var record := Dungeons.record(instance, str(site.dungeon), randi(), p.realm)
		record.origin_pos = door
		var definition := Dungeons.definition(str(site.dungeon))
		var made: Array = [null]
		var task := WorkerThreadPool.add_task(func() -> void: made[0] = DungeonLayout.new(definition, int(record.seed)))
		while not WorkerThreadPool.is_task_completed(task): await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(task)
		DungeonWorld.prepared[instance] = made[0]
		server.open_realm_record(instance, record)
		run.erase("preparing")
		if p.dead or p.switching or not p.joined or p.realm != realm.realm_id: return
	elif run.get("preparing", false):
		return
	var members: Array = [p.player_id]
	var party := server.social.party_for(p.player_id)
	if not party.is_empty(): members = party.members.duplicate()
	var place_name := str(Dungeons.definition(str(site.dungeon)).name)
	for player_id: int in members:
		var other := server.social.record(player_id)
		if other.is_empty() or not other.joined or other.realm != p.realm or other.dead or other.switching: continue
		if player_id != p.player_id and (other.pos as Vector3).distance_to(door) > TOGETHER: continue
		if fresh:
			if not _started.has(int(other.account_id)): _started[int(other.account_id)] = {}
			_started[int(other.account_id)][site_id] = Net.now()
		if not other.has("dungeon_returns"): other.dungeon_returns = {}
		other.dungeon_returns[run.instance] = {realm = other.realm, pos = door}
		server.dungeons.grants[player_id] = run.instance
		if player_id != p.player_id: server.social.system(player_id, "%s led the party into %s." % [p.name, place_name])
		server.social.send_to(player_id, run.instance)


## An empty run stays open while it lasts, so the party can step out and back in.
func keeps_open(realm_id: String) -> bool:
	for run: Dictionary in runs.values():
		if str(run.instance) == realm_id: return Net.now() - float(run.started) <= RUN_LIFE
	return false


func entered(p: Dictionary) -> void:
	var world := _world(p)
	if world: server._to_peer(p.peer_id, ["raid", "state", world.wire_state()])


func open_chest(p: Dictionary, index: int) -> void:
	var world := _world(p)
	if world == null or world.opened.has(index): return
	var chest := world.chest(index)
	if chest.is_empty() or (p.pos as Vector3).distance_to(chest.pos) > CHEST_REACH: return
	var stats := GameServer.character(p.player_id)
	if stats == null: return
	var hoard := RaidLoot.is_hoard(str(chest.type))
	if hoard:
		var place := stats.find_item("hoard_key")
		if place.is_empty():
			server.social.system(p.player_id, "This hoard takes a Hoard Key.")
			return
		var key: Item = stats.item_at(place)
		if key.count > 1:
			key.count -= 1
			stats.changed.emit()
		else:
			stats.take(place)
		server._send_character(p.peer_id)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var items := RaidLoot.roll(str(world.record.dungeon), str(chest.type), rng)
	var bag_id := GameServer.spawn_fixed_bag(world.realm_id, items, chest.pos, GameServer.PUBLIC, str(chest.type),
		{yaw = float(chest.yaw), opened = true, slots = maxi(LootBag.SLOTS, items.size())})
	world.opened[index] = bag_id
	server._to_realm(world.realm_id, Vector3.INF, ["raid", "opened", index, bag_id, str(p.name)])
	if hoard and is_instance_valid(server.campaigns): server.campaigns.raid_hoard(p, world.site_id)
	if hoard and world.lit_count() > 0 and not world.woken:
		world.wake()
		server._to_realm(world.realm_id, Vector3.INF, ["raid", "wake", str(p.name)])


func put_out(p: Dictionary, index: int) -> void:
	var world := _world(p)
	if world == null or not world.lit.has(index): return
	var ward := world.ward(index)
	if ward.is_empty() or (p.pos as Vector3).distance_to(ward.pos) > WARD_REACH: return
	world.put_out(index)
	server._to_realm(world.realm_id, Vector3.INF, ["raid", "ward", index, str(p.name)])
