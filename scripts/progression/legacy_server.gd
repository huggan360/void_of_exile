class_name LegacyServer
extends Node
## Server-authoritative bridge to account-owned progression and world interactions.
var server: NetServer
var offer: Dictionary = {}
var _clock_offset := 0.0
var _timer := 0.0
var _fetching := false
var _hall: LegacyHallCollision
var _hall_view: SubViewport

func world_for(p: Dictionary) -> GameWorld:
	if server.realms.has(p.realm): return server.realms[p.realm].world
	if Campaigns.is_tavern(str(p.realm)):
		if _hall == null:
			_hall_view = SubViewport.new()
			_hall_view.own_world_3d = true
			_hall_view.size = Vector2i(2, 2)
			_hall_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
			add_child(_hall_view)
			_hall = LegacyHallCollision.new()
			_hall_view.add_child(_hall)
			_hall.build()
		return _hall
	return server._pet_yards.get(p.realm)

func near_crystal(p: Dictionary) -> bool:
	if Campaigns.is_tavern(str(p.realm)):
		var hall := world_for(p) as LegacyHallCollision
		return hall.shrine_positions.any(func(at: Vector3) -> bool: return at.distance_to(p.pos) <= 5.0)
	return CrystalShrine.near_player(server.get_tree(), str(p.realm), p.pos)


func _ready() -> void:
	world_for({realm = "hall"})

func _process(delta: float) -> void:
	_timer -= delta
	if not offer.is_empty():
		var left := float(offer.get("ends", INF)) - Time.get_unix_time_from_system() - _clock_offset
		if left > 0.0: _timer = minf(_timer, left + .2)
	if _timer <= 0.0 and not _fetching:
		_timer = 5.0
		refresh_offer()

func refresh_offer() -> void:
	_fetching = true
	var r := await server.api.call_api("POST", "/server/blessings", {})
	_fetching = false
	if not r.ok: return
	offer = r.data
	_timer = 30.0
	_clock_offset = float(offer.now) - Time.get_unix_time_from_system()
	for p: Dictionary in server.peers.values():
		if p.get("joined", false): send(p)

func take_character(p: Dictionary, stats: PlayerStats, claim: Dictionary) -> void:
	p.legacy = claim.account.get("legacy", LegacyRules.initial()).duplicate(true)
	p.blessing = claim.character.get("blessing", {})
	p.identity_busy = false
	stats.set_identity(p.legacy.get("selected", []), p.blessing)

func payload(p: Dictionary) -> Dictionary:
	var current := offer.duplicate(true)
	if not current.is_empty(): current.now = Time.get_unix_time_from_system() + _clock_offset
	return {legacy = p.get("legacy", LegacyRules.initial()), blessing = p.get("blessing", {}), offer = current, character_id = p.character_id}

func send(p: Dictionary, extra: Dictionary = {}) -> void:
	var result := payload(p)
	result.merge(extra, true)
	server.social.send(p.player_id, ["legacy", result])

func action(p: Dictionary, args: Array) -> void:
	if args.size() != 1 or not args[0] is Dictionary: return
	var input: Dictionary = args[0]
	var operation := str(input.get("operation", "state"))
	var reply := {operation = operation, request = int(input.get("request", 0)), node = str(input.get("node", ""))}
	if p.get("identity_busy", false):
		reply.error = "A progression request is already being saved."
		send(p, reply)
		return
	var stats := GameServer.character(p.player_id)
	if stats == null or stats.hp <= 0 or p.dead or p.switching: return
	if operation in ["choose", "equip"] and minf(Net.now() - stats.last_hurt, Net.now() - stats.last_attack) < 8.0:
		reply.error = "Leave combat for 8 seconds before changing Legacy choices."
		send(p, reply)
		return
	if operation in ["claim", "remove"] and not near_crystal(p):
		reply.error = "Stand beside a crystal ball to change your blessing."
		send(p, reply)
		return
	var dash_to := Vector3.INF
	var dash_direction := Vector3.ZERO
	var dash_distance := LegacyDash.distance_for(stats)
	if operation in ["activate", "dash"]:
		if GameServer.intro_locked(p.player_id) or GameServer.interacting(p.player_id) or Leisure.hands_busy(p.player_id) or stats.buffs.has_effect("static") or stats.buffs.has_effect("quiet") or (int(p.flags) & 30) != 0:
			reply.error = "This ability cannot be used right now."
			send(p, reply)
			return
		var place := world_for(p)
		if SpaceLayout.pocket_at(p.pos) >= 0 or place is SpaceWorld and ((place as SpaceWorld).zone_at(p.pos) == "ship" or (place as SpaceWorld).city.seat_of(int(p.player_id)) != ""):
			reply.error = "Stand on the ground before using a Legacy ability."
			send(p, reply)
			return
		if operation == "activate" and str(p.legacy.get("active", "")) == "phantom_trail" and minf(Net.now()-stats.last_hurt, Net.now()-stats.last_attack) < 8.0:
			reply.error = "Phantom Trail requires 8 seconds out of combat."
			send(p, reply)
			return
		if operation == "dash":
			if stats.mp < float(LegacyDefs.data().abilities.dash.mana_cost):
				reply.error = "Void Step requires 100 MP."
				send(p, reply)
				return
			var direction: Variant = input.get("direction", Vector3.ZERO)
			if not direction is Vector3 or not direction.is_finite(): return
			dash_direction = direction.normalized()
			dash_to = LegacyDash.destination(world_for(p), p.pos, dash_direction, dash_distance)
			if not dash_to.is_finite() or dash_to.distance_to(p.pos) < .25:
				reply.error = "The way is blocked."
				send(p, reply)
				return
	if operation == "dash":
		# Mana is owned by this game server. A resource-paid movement action
		# has no account cooldown to persist and needs no HTTP round trip.
		var selected: Array = p.legacy.get("selected", [])
		if not selected.any(func(id: Variant) -> bool: return LegacyDefs.node(str(id)).get("ability", "") == "dash"):
			reply.error = "Unlock Void Step first."
		elif Net.now() < float(p.get("legacy_dash", {}).get("moving_until", 0.0)):
			reply.error = "Void Step is already moving."
		elif not LegacyDash.pay_cost(stats):
			reply.error = "Void Step requires 100 MP."
		else:
			p.legacy_dash = {from = p.pos, to = dash_to, realm = str(p.realm), until = Net.now() + 0.65,
				moving_until = Net.now() + float(LegacyDefs.data().abilities.dash.duration)}
			p.pos = dash_to
			GameServer.report_position(p.player_id, p.realm, dash_to)
			var realm: RealmInstance = server.realms.get(p.realm)
			var proxy: Node3D = realm.proxies.get(p.player_id) if realm else null
			if proxy: proxy.global_position = dash_to
			reply.dash_to = dash_to
			reply.dash_mp = stats.mp
			p.dirty = true
		send(p, reply)
		return
	p.identity_busy = true
	var character_id := int(p.character_id)
	var realm_id := str(p.realm)
	var body := {character_id = character_id, operation = operation, catalog_version = int(LegacyDefs.data().version), revision = int(input.get("revision", -1))}
	for key in ["node", "ability", "window"]:
		if input.has(key): body[key] = input[key]
	var response: Dictionary
	if server.config.test_mode:
		response = {ok = true, data = {}}
		if operation in ["claim", "remove"]:
			response.data.blessing = {id = offer.get("id", ""), window = offer.get("window", 0)} if operation == "claim" else {}
		elif operation != "state":
			response.data = LegacyRules.apply(p.legacy, operation, body, Time.get_unix_time_from_system() + _clock_offset)
			response.ok = not response.data.has("error")
			response.error = response.data.get("error", "")
	else:
		# Flush pending XP before the service decides how many points are earned.
		if operation in ["choose", "state"] and int(p.acct_pending) > 0:
			var saved := await server.save_record(p)
			if saved.ok and int(p.acct_pending) > 0: saved = await server.save_record(p)
			if not saved.ok:
				p.identity_busy = false
				reply.error = "Your Account XP could not be saved. Try again."
				send(p, reply)
				return
		response = await server.api.call_api("POST", "/server/identity", body)
	p.identity_busy = false
	if not server.peers.has(p.peer_id) or p.dead or p.switching or int(p.character_id) != character_id: return
	if not response.ok:
		reply.error = str(response.get("error", "Progression could not be saved."))
		if int(response.get("status", 0)) == 409 and not server.config.test_mode:
			var canonical := await server.api.call_api("POST", "/server/identity", {character_id = character_id, operation = "state", catalog_version = int(LegacyDefs.data().version)})
			if canonical.ok and int(p.character_id) == character_id:
				p.legacy = canonical.data.legacy
				p.blessing = canonical.data.blessing
				offer = canonical.data.offer
				stats.set_identity(p.legacy.selected, p.blessing)
		send(p, reply)
		return
	var result: Dictionary = response.data
	p.legacy = result.get("legacy", p.legacy)
	p.blessing = result.get("blessing", p.blessing)
	if result.has("offer"):
		offer = result.offer
		_clock_offset = float(offer.now) - Time.get_unix_time_from_system()
	stats.set_identity(p.legacy.selected, p.blessing)
	# Cooldown is already committed. Never transfer an activation into a new realm.
	if realm_id == p.realm and operation == "activate":
		var ability := str(result.get("activated", ""))
		var def: Dictionary = LegacyDefs.data().abilities.get(ability, {})
		if not def.is_empty():
			stats.activate_legacy(ability, Time.get_unix_time_from_system() + float(def.duration))
			reply.effect = ability
			reply.effect_left = def.duration

	p.dirty = true
	send(p, reply)


func allows_dash_move(p: Dictionary, pos: Vector3, now: float) -> bool:
	var dash: Dictionary = p.get("legacy_dash", {})
	if dash.is_empty(): return false
	if now > float(dash.until) or str(dash.realm) != str(p.realm):
		p.erase("legacy_dash")
		return false
	return LegacyDash.on_validated_path(dash.from, dash.to, pos)
