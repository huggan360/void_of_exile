class_name GatheringServer
extends Node
## Account-scoped depletion survives reconnects and character switches on this
## server. Only active cooldowns live here; no geometry or world-wide site list.
var server: NetServer
var _depleted := {}
var _sweep := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func on_action(p: Dictionary, args: Array) -> void:
	if args.size() != 3 or not args[0] is String or not args[1] is String or not args[2] is String: return
	if p.get("dead", false) or p.get("switching", false) or p.get("awaiting_arrival", false): return
	var realm: RealmInstance = server.realms.get(p.get("realm", ""))
	if realm == null or not realm.world is IslandWorld or args[1] != str(p.realm): return
	var world := realm.world as IslandWorld
	var now := Net.now()
	if now < float(p.get("gather_next", 0.0)): return
	p.gather_next = now + 0.2
	var owner := int(p.account_id)
	var entries: Dictionary = _depleted.get(owner, {})
	if args[0] == "sync":
		if now < float(p.get("gather_sync_next", 0.0)): return
		p.gather_sync_next = now + 1.0
		var states := {}
		for entry: Dictionary in entries.values():
			if entry.realm == p.realm and entry.seed == world.generator.realm_seed and float(entry.until) > now:
				states[entry.id] = float(entry.until) - now
		_send(p, world, ["sync", states])
		return
	if args[0] != "take" or Leisure.hands_busy(p.player_id) or GameServer.intro_locked(p.player_id): return
	var id: String = args[2]
	var site := world.gathering_spots.resolve(id)
	if site.is_empty(): return
	if not (p.pos as Vector3).is_finite() or (p.pos as Vector3).distance_to(site.pos) > GatheringSpots.REACH + 0.35:
		_send(p, world, ["error", id, "Move a little closer.", 0.0])
		return
	var key := "%s:%d:%s" % [p.realm, world.generator.realm_seed, id]
	var remaining := float(entries.get(key, {}).get("until", 0.0)) - now
	if remaining > 0.0:
		_send(p, world, ["error", id, "This spot is resting.", remaining])
		return
	var stats := GameServer.character(p.player_id)
	if stats == null: return
	var drops := GatheringSpots.rewards(site, _rng)
	# Preflight the complete reward. PlayerStats.give can partially merge before
	# failing, so capacity must be checked before either items or state change.
	if not fits(stats, drops):
		_send(p, world, ["error", id, "Your backpack is full.", 0.0])
		return
	var items: Array = []
	for item_id: String in drops:
		var item := Items.make(item_id)
		if item == null: return
		item.count = int(drops[item_id])
		items.append(item)
	# No await between capacity, state and inventory mutations.
	var delay := _rng.randf_range(GatheringSpots.RESPAWN_MIN, GatheringSpots.RESPAWN_MAX)
	entries[key] = {realm = str(p.realm), seed = world.generator.realm_seed, id = id, until = now + delay}
	_depleted[owner] = entries
	stats.give(items)
	# This is the existing account-XP signal path, including modifiers, Legacy
	# points and saving. Gathering does not change the character's combat XP.
	stats.xp_gained.emit(3)
	_send(p, world, ["taken", id, delay, drops])


static func fits(stats: PlayerStats, drops: Dictionary) -> bool:
	var free := stats.backpack.count(null)
	for id: String in drops:
		var left := int(drops[id])
		var item := Items.make(id)
		if item == null: return false
		for held: Item in stats.quick + stats.backpack:
			if held != null and held.id == id and held.infusion == item.infusion:
				left -= maxi(0, held.stack_max - held.count)
		if left > 0: free -= ceili(left / float(item.stack_max))
		if free < 0: return false
	return true


func _process(delta: float) -> void:
	_sweep -= delta
	if _sweep > 0.0: return
	_sweep = 1.0
	var now := Net.now()
	for owner: int in _depleted.keys():
		var entries: Dictionary = _depleted[owner]
		for key: String in entries.keys():
			var entry: Dictionary = entries[key]
			if float(entry.until) > now: continue
			entries.erase(key)
			for p: Dictionary in server.peers.values():
				if not p.get("joined", false) or int(p.get("account_id", 0)) != owner or p.realm != entry.realm: continue
				var realm: RealmInstance = server.realms.get(p.realm)
				if realm and realm.world is IslandWorld and realm.world.generator.realm_seed == entry.seed:
					_send(p, realm.world, ["grown", str(entry.id)])
		if entries.is_empty(): _depleted.erase(owner)


func _send(p: Dictionary, world: IslandWorld, data: Array) -> void:
	server.social.send(p.player_id, ["gathering", world.realm_id, world.generator.realm_seed] + data)
