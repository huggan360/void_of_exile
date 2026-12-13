class_name RealmTravel
extends Node
## Getting round a Surface (docs/ENDGAME.md, section 5): every few seconds the
## players of every realm hear where everyone in it stands, with their level
## and class (the minimap and the world map list them; pick one to go there),
## and the travel beacons in every biome take you to them from the world map.
## Both share one cooldown, as in RotMG.

const COOLDOWN := 10.0
const ROSTER_EVERY := 2.0

var server: NetServer
var _roster_timer := 0.0
var _ready_at := {}  # player id -> server time their next teleport is allowed


func _process(delta: float) -> void:
	_roster_timer -= delta
	if _roster_timer > 0.0: return
	_roster_timer = ROSTER_EVERY
	var by_realm := {}
	for p: Dictionary in server.peers.values():
		if not p.joined or p.dead or p.realm == "": continue
		if not by_realm.has(p.realm): by_realm[p.realm] = []
		var pos: Vector3 = p.pos
		var stats := GameServer.character(p.player_id)
		# [player id, name, x, z, level, class]
		by_realm[p.realm].append([int(p.player_id), str(p.name), snappedf(pos.x, 0.5), snappedf(pos.z, 0.5),
			stats.level if stats else 1, stats.class_id if stats else "archer"])
	for realm_id: String in by_realm:
		server._to_realm(realm_id, Vector3.INF, ["roster", by_realm[realm_id]])


func _is_surface(realm_id: String) -> bool:
	var realm: RealmInstance = server.realms.get(realm_id)
	return realm != null and realm.world is IslandWorld


## True (and starts the cooldown) if they may teleport now; tells them otherwise.
func spend(p: Dictionary) -> bool:
	var left := float(_ready_at.get(p.player_id, 0.0)) - Net.now()
	if left > 0.0:
		server.social.system(p.player_id, "You can teleport again in %d s." % ceili(left))
		return false
	_ready_at[p.player_id] = Net.now() + COOLDOWN
	return true


## [index]: to a beacon of the Surface they stand on.
func beacon(p: Dictionary, index: int) -> void:
	if p.dead or p.switching or not p.joined: return
	var realm: RealmInstance = server.realms.get(p.realm)
	if realm == null or not realm.world is IslandWorld: return
	var spots := (realm.world as IslandWorld).beacon_spots()
	if index < 0 or index >= spots.size(): return
	if not spend(p): return
	server.social.warp(p.player_id, p.realm, spots[index].arrive)


## [name]: a player's card (chat names, PlayerCard): level, class and the four gear slots.
func inspect(p: Dictionary, player_name: String) -> void:
	var other := server.social.find(player_name)
	var stats := GameServer.character(other.player_id) if not other.is_empty() else null
	if stats == null:
		server.social.system(p.player_id, "%s isn't online." % player_name)
		return
	var gear := {}
	for slot: String in PlayerStats.GEAR_SLOTS:
		var item: Item = stats.gear.get(slot)
		gear[slot] = item.id if item else ""
	server.social.send(p.player_id, ["inspect", {name = str(other.name), level = stats.level, class_id = stats.class_id,
		gear = gear, here = other.realm == p.realm}])


## [name]: to a player, from the big map (the /tp command has no cooldown check of its own).
func to_player(p: Dictionary, player_name: String) -> void:
	if p.dead or not p.joined: return
	var other := server.social.find(player_name)
	if other.is_empty() or other.realm != p.realm:
		server.social.system(p.player_id, "%s isn't here any more." % player_name)
		return
	if not spend(p): return
	if not server.social.teleport(p, player_name): _ready_at.erase(p.player_id)
