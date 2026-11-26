class_name RealmClose
extends Node
## The Surface closes when its stronghold lords have all fallen (docs/ENDGAME.md):
## a realm-wide countdown, then everyone on it goes to a fresh public Hollow
## Castle, and the Surface wakes again as a new realm once it empties.
##
## A lord is the leader of a stronghold lair pack (Enemies.PACKS "*_lair"). The
## record keeps which have fallen (`lords_down`), so a restart resumes the count.

const COUNTDOWN := 30.0
## Seconds the castle waits for the last travellers before the Surface is reset.
const RESET_AFTER := 20.0

var server: NetServer
var _closing := {}  # realm id -> {at (server time of the move), castle}
var _serial := 0
static var _lords: Array = []


## Every enemy id that leads a stronghold lair.
static func lords() -> Array:
	if _lords.is_empty():
		for id: String in Enemies.PACKS:
			if id.ends_with("_lair"):
				var leader: Dictionary = Enemies.PACKS[id].get("leader", {})
				if leader.has("enemy"): _lords.append(str(leader.enemy))
	return _lords


static func is_public_surface(realm_id: String) -> bool:
	return realm_id.begins_with("realm_") and not Campaigns.is_campaign_realm(realm_id)


## How many lords this Surface has (one per stronghold).
func lord_count(realm: RealmInstance) -> int:
	if realm.world is IslandWorld and (realm.world as IslandWorld).generator:
		return maxi(1, (realm.world as IslandWorld).generator.strongholds.size())
	return 5


func closing(realm_id: String) -> bool:
	return _closing.has(realm_id)


func enemy_killed(realm_id: String, definition: EnemyDef) -> void:
	if not is_public_surface(realm_id) or not definition.id in lords() or _closing.has(realm_id): return
	var realm: RealmInstance = server.realms.get(realm_id)
	if realm == null: return
	var down: Array = realm.record.get("lords_down", [])
	if not definition.id in down: down.append(definition.id)
	realm.record.lords_down = down
	WorldServer.save_record(realm.record)
	var total := lord_count(realm)
	var left := total - down.size()
	if left > 0:
		server._to_realm(realm_id, Vector3.INF, ["realm_lords", down.size(), total, definition.enemy_name])
		return
	begin(realm_id)


## Starts the countdown (also the --test "close" action).
func begin(realm_id: String) -> void:
	if _closing.has(realm_id) or not server.realms.has(realm_id): return
	_closing[realm_id] = {at = Net.now() + COUNTDOWN, castle = ""}
	print("[server] %s is closing" % realm_id)
	_announce(realm_id)


func _announce(realm_id: String) -> void:
	var state: Dictionary = _closing[realm_id]
	server._to_realm(realm_id, Vector3.INF, ["realm_close", maxf(0.0, float(state.at) - Net.now())])


## Late arrivals hear the countdown too.
func entered(p: Dictionary) -> void:
	if _closing.has(p.realm):
		server._to_peer(p.peer_id, ["realm_close", maxf(0.0, float(_closing[p.realm].at) - Net.now())])


func _process(_delta: float) -> void:
	for realm_id: String in _closing.keys():
		var state: Dictionary = _closing[realm_id]
		if not server.realms.has(realm_id):
			_closing.erase(realm_id)
			continue
		if state.castle == "" and Net.now() >= float(state.at):
			_send_everyone(realm_id, state)
		elif state.castle != "" and Net.now() >= float(state.at) + RESET_AFTER:
			_reset(realm_id)


func _send_everyone(realm_id: String, state: Dictionary) -> void:
	_serial += 1
	var castle_id := "cst_pub_%d_%d" % [_serial, randi() % 100000]
	state.castle = castle_id
	var castle := server.open_realm_record(castle_id, {id = castle_id, castle = true, public = true, seed = randi(),
		destroyed = [], name = "The Hollow Castle", origin = "hall"})
	if castle == null: return
	var sent := 0
	for p: Dictionary in server.peers.values():
		if p.realm != realm_id or not p.joined or p.dead or p.switching: continue
		server.dungeons.grants[p.player_id] = castle_id
		if not p.has("dungeon_returns"): p.dungeon_returns = {}
		# The Surface is about to become a new realm: the way home is the Tavern.
		p.dungeon_returns[castle_id] = {realm = "hall", pos = Vector3.INF}
		server.social.send_to(p.player_id, castle_id)
		sent += 1
	print("[server] %s closed: %d sent to %s" % [realm_id, sent, castle_id])


## The Surface starts over: every finite pack, broken obstacle and opened gate
## comes back, as in a new realm. Anyone still on it (arrived late) leaves
## for the Tavern first.
func _reset(realm_id: String) -> void:
	_closing.erase(realm_id)
	var realm: RealmInstance = server.realms.get(realm_id)
	if realm == null: return
	var record := realm.record
	for p: Dictionary in server.peers.values():
		if p.realm == realm_id: server.social.send_to(p.player_id, "hall")
	server.close_realm(realm_id)
	record.lords_down = []
	record.cleared_packs = []
	record.pack_survivors = {}
	record.destroyed = []
	record.erase("opened_gates")
	record.erase("stronghold_gates")
	WorldServer.save_record(record)
	print("[server] %s wakes as a new realm" % realm_id)
