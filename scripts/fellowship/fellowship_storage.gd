class_name FellowshipStorage
extends Node
## A fellowship's shared chests while its house stands in a valley here
## (docs/FELLOWSHIP.md, 4: storage). When the house opens, this server takes
## the fellowship's storage lease from the account service (only one server
## may change the chests at a time), loads the chests and puts them in the
## house as bags only the fellowship's members of a high enough rank see.
## Every change is saved shortly after (op "store"): the chests together with
## the characters of the members in the valley, in one transaction, so an item
## is never in two places nor lost. The lease is renewed while the house is
## open; closing saves and lets it go.

const SAVE_DELAY := 1.5
const RENEW_EVERY := 50.0

var fellowships: FellowshipServer
## fellowship id -> {realm, plot, bags: {slot: bag id}, dirty, saving, renew, info: {slot: {name, min_rank, capacity}}}
var open := {}
var _of_bag := {}  # bag id -> fellowship id


func _ready() -> void:
	GameServer.bag_changed.connect(_on_bag_changed)
	GameServer.bag_removed.connect(_on_bag_removed)


func server() -> NetServer: return fellowships.server


func _process(delta: float) -> void:
	for fid: int in open.keys():
		var h: Dictionary = open[fid]
		h.renew = float(h.renew) - delta
		if h.renew <= 0.0:
			h.renew = RENEW_EVERY
			var actor := _actor(fid)
			if not actor.is_empty(): _renew(fid, actor)


## The members of `fid` in its valley realm.
func _present(fid: int) -> Array:
	var h: Dictionary = open.get(fid, {})
	return server().peers.values().filter(func(o: Dictionary) -> bool:
		return o.get("joined", false) and not o.get("dead", false) and int(o.get("fellowship_id", 0)) == fid \
				and str(o.get("realm", "")) == str(h.get("realm", "")))


func _actor(fid: int, also: Dictionary = {}) -> Dictionary:
	var here := _present(fid)
	if not here.is_empty(): return here[0]
	return also


func _raw(p: Dictionary, op: String, args: Dictionary, data: Variant = null) -> Dictionary:
	var body := {character_id = p.character_id, op = op, args = args}
	if data != null: body.data = data
	return await server().api.call_api("POST", "/server/fellowship", body)


## The house appeared on a plot here (its first member arrived).
func open_house(fid: int, realm_id: String, plot: int, p: Dictionary) -> void:
	if open.has(fid) or not fellowships.available(): return
	open[fid] = {realm = realm_id, plot = plot, bags = {}, dirty = false, saving = false, renew = RENEW_EVERY, info = {}, ready = false, participants = {}, lease_until = 0}
	var r := await _raw(p, "lease", {})
	if not r.ok:
		server().social.system(p.player_id, "Your fellowship's chests are open on another server right now.")
		open.erase(fid)
		return
	open[fid].lease_until = Time.get_ticks_msec() + 110000
	r = await _raw(p, "chests", {})
	if not r.ok or not open.has(fid):
		open.erase(fid)
		return
	var chests: Dictionary = r.data.get("result", {}).get("chests", {})
	_spawn(fid, chests)
	open[fid].ready = true


func _spawn(fid: int, chests: Dictionary) -> void:
	var h: Dictionary = open[fid]
	var view: Dictionary = fellowships.views.get(fid, {})
	var tier := int(view.get("data", {}).get("tier", 1))
	var anchors: Dictionary = FellowshipHouse.layout(tier).get("slots", {})
	var plot_xform := FellowshipValleyWorld.plot_transform(int(h.plot))
	for slot_id: String in chests:
		var c: Dictionary = chests[slot_id]
		if not anchors.has(slot_id): continue
		var a: Array = anchors[slot_id]
		# Where you stand to open it: just in front of the chest.
		var yaw := float(a[3]) if a.size() > 3 else 0.0
		var at := plot_xform * (Vector3(float(a[0]), float(a[1]) + 0.05, float(a[2])) + Basis(Vector3.UP, yaw) * Vector3(0, 0, -1.0))
		var capacity := maxi(1, int(c.get("capacity", 8)))
		var items: Array = Net.decode_items(c.get("items", []))
		items.resize(capacity)
		var construction := str(view.get("data", {}).get("slots", {}).get(slot_id, {}).get("c", "chest"))
		var label := str(c.get("name", "")) if str(c.get("name", "")) != "" else str(FellowshipCatalog.construction(construction).get("name", "Chest"))
		var id := GameServer.spawn_fixed_bag(str(h.realm), items, at, -2, "vault",
				{yaw = plot_xform.basis.get_euler().y + yaw, label = label, slots = capacity, hidden = true,
				viewers = _viewers(fid, str(c.get("min_rank", "member"))), fellowship = fid, fellowship_slot = slot_id,
				accepts = "consumable" if construction == "potion_cabinet" else ""})
		h.bags[slot_id] = id
		h.info[slot_id] = {min_rank = str(c.get("min_rank", "member")), capacity = capacity}
		_of_bag[id] = fid


## Player ids of the members here whose rank opens a chest.
func _viewers(fid: int, min_rank: String) -> Dictionary:
	var out := {}
	var ranks := {}
	for m: Dictionary in fellowships.views.get(fid, {}).get("members", []):
		ranks[int(m.get("account_id", 0))] = str(m.get("rank", "member"))
	for o: Dictionary in server().peers.values():
		if not o.get("joined", false) or int(o.get("fellowship_id", 0)) != fid: continue
		if FellowshipCatalog.rank_value(str(ranks.get(int(o.get("account_id", 0)), "member"))) >= FellowshipCatalog.rank_value(min_rank):
			out[int(o.player_id)] = true
	return out


## Someone joined, left or changed rank, or the house changed: who sees each
## chest, and whether the chests still match the house's storage.
func refresh(fid: int) -> void:
	var h: Dictionary = open.get(fid, {})
	if h.is_empty() or not h.get("ready", false): return
	var data: Dictionary = fellowships.views.get(fid, {}).get("data", {})
	var storage := {}
	for slot_id: String in data.get("slots", {}):
		var s: Dictionary = data.slots[slot_id]
		if str(FellowshipCatalog.construction(str(s.get("c", ""))).get("kind", "")) == "storage" and int(s.get("lvl", 0)) > 0:
			storage[slot_id] = true
	var same := storage.size() == (h.bags as Dictionary).size()
	for slot_id: String in storage: if not h.bags.has(slot_id): same = false
	var tier := int(data.get("tier", 1))
	if not same or int(h.get("tier", tier)) != tier or _capacity_changed(fid, data):
		h.tier = tier
		_rebuild(fid)
		return
	h.tier = tier
	for slot_id: String in h.bags:
		var record := GameServer.bag(int(h.bags[slot_id]))
		if record.is_empty(): continue
		var want := _viewers(fid, str(h.info.get(slot_id, {}).get("min_rank", "member")))
		var had: Dictionary = record.viewers
		record.viewers = want
		for pid: int in want:
			if not had.has(pid) and server().by_player.has(pid):
				server()._to_realm(record.realm, Vector3.INF, ["bag+", server()._bag_wire(record)], 0, 0, server().by_player[pid])
		for pid: int in had:
			if not want.has(pid) and server().by_player.has(pid):
				server()._to_realm(record.realm, Vector3.INF, ["bag-", int(record.id)], 0, 0, server().by_player[pid])


func _capacity_changed(fid: int, data: Dictionary) -> bool:
	var h: Dictionary = open[fid]
	for slot_id: String in h.bags:
		var s: Dictionary = data.get("slots", {}).get(slot_id, {})
		var lvl := FellowshipCatalog.level(str(s.get("c", "")), int(s.get("lvl", 1)))
		var want := int(lvl.get("capacity", 8)) + int(FellowshipCatalog.research_effect(data, "chest_bonus"))
		if want != int(h.info.get(slot_id, {}).get("capacity", want)): return true
	return false


## New chests, moved ones or a new tier: save, reload from the service, respawn.
func _rebuild(fid: int) -> void:
	var actor := _actor(fid)
	if actor.is_empty(): return
	await flush(fid, actor)
	if not open.has(fid): return
	var r := await _raw(actor, "chests", {})
	if not r.ok or not open.has(fid): return
	_despawn(fid)
	_spawn(fid, r.data.get("result", {}).get("chests", {}))


func _despawn(fid: int) -> void:
	var h: Dictionary = open.get(fid, {})
	for slot_id: String in h.get("bags", {}):
		_of_bag.erase(int(h.bags[slot_id]))
		GameServer.remove_bag(int(h.bags[slot_id]))
	if not h.is_empty(): h.bags = {}


func _on_bag_changed(bag_id: int) -> void:
	var fid := int(_of_bag.get(bag_id, 0))
	if fid == 0 or not open.has(fid): return
	var h: Dictionary = open[fid]
	h.dirty = true
	# Retain participants through travel/logout until their atomic save lands.
	for p: Dictionary in _present(fid): h.participants[int(p.character_id)] = p
	h.revision = int(h.get("revision", 0)) + 1
	if not h.get("queued", false):
		h.queued = true
		get_tree().create_timer(SAVE_DELAY).timeout.connect(func() -> void:
			if not open.has(fid): return
			open[fid].queued = false
			flush(fid, _actor(fid)))


## Saves the chests and the members in the valley, together.
func flush(fid: int, actor: Dictionary) -> void:
	var h: Dictionary = open.get(fid, {})
	if h.is_empty() or not h.dirty or actor.is_empty() or server().config.test_mode: return
	while h.get("saving", false): await get_tree().process_frame
	if not h.dirty: return
	h.saving = true
	var revision := int(h.get("revision", 0))
	var people := _present(fid)
	for p: Dictionary in h.participants.values():
		if not people.has(p): people.append(p)
	if not people.has(actor): people.append(actor)
	for p: Dictionary in people:
		while p.get("saving", false): await get_tree().process_frame
	var chests := {}
	for slot_id: String in h.bags:
		var record := GameServer.bag(int(h.bags[slot_id]))
		if not record.is_empty(): chests[slot_id] = Net.encode_items(record.items)
	var characters: Array = []
	for o: Dictionary in people:
		var stats := GameServer.character(o.player_id)
		if stats: characters.append({character_id = o.character_id, data = stats.to_data()})
	var r := await _raw(actor, "store", {chests = chests, characters = characters})
	h.saving = false
	if r.ok:
		h.failed = false
		if int(h.get("revision", 0)) == revision:
			h.dirty = false
			h.participants.clear()
			for o: Dictionary in people: o.dirty = false
	else:
		h.failed = true
		push_warning("Couldn't save fellowship %d's chests: %s" % [fid, r.error])


## The house left the valley (its last member went): save and let go.
func close_house(fid: int, leaving: Dictionary) -> void:
	if not open.has(fid): return
	var actor := _actor(fid, leaving)
	if not actor.is_empty():
		await flush(fid, actor)
		if open.has(fid) and open[fid].dirty: return
		_raw(actor, "release", {})
	_despawn(fid)
	open.erase(fid)


## Whether this member is beside their fellowship's open chests (their saves go with them).
func holds(p: Dictionary) -> bool:
	var h: Dictionary = open.get(int(p.get("fellowship_id", 0)), {})
	return not h.is_empty() and h.get("ready", false) and (str(p.get("realm", "")) == str(h.realm) or h.participants.has(int(p.get("character_id", 0))))


func flush_with(p: Dictionary) -> bool:
	var fid := int(p.get("fellowship_id", 0))
	if not open.has(fid): return true
	open[fid].dirty = true
	await flush(fid, p)
	return not open.has(fid) or not open[fid].dirty


## Mark immediately before a validated move, including a swapped deposit.
func bind_move(stats: PlayerStats, from: Dictionary, to: Dictionary) -> void:
	for pair: Array in [[from, to], [to, from]]:
		var into: Dictionary = pair[1]
		var item := stats.item_at(pair[0])
		if into.kind != "bag" or item == null or not stats.fits(item, into): continue
		var fid := int(_of_bag.get(int(into.bag), 0))
		if fid == 0 or not item.soulbound() or item.soulbound_owner > 0: continue
		item.soulbound_owner = stats.account_id()
		item.soulbound_id = Crypto.new().generate_random_bytes(16).hex_encode()


func locked(p: Dictionary) -> bool:
	var h: Dictionary = open.get(int(p.get("fellowship_id", 0)), {})
	return not h.is_empty() and (h.get("saving", false) or h.get("failed", false) or h.get("lease_failed", false) or Time.get_ticks_msec() >= int(h.lease_until))


func _renew(fid: int, actor: Dictionary) -> void:
	if not open.has(fid) or Time.get_ticks_msec() >= int(open[fid].lease_until):
		# An expired lease may have allowed recalls elsewhere. Never unlock a
		# cached chest by simply acquiring a fresh lease over its old contents.
		return
	var r := await _raw(actor, "lease", {})
	if open.has(fid):
		open[fid].lease_failed = not r.ok
		if r.ok and Time.get_ticks_msec() < int(open[fid].lease_until): open[fid].lease_until = Time.get_ticks_msec() + 110000


func _on_bag_removed(id: int) -> void:
	_of_bag.erase(id)
