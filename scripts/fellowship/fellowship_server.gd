class_name FellowshipServer
extends Node
## Fellowships on the dedicated server (docs/FELLOWSHIP.md). The account
## service owns every fellowship and checks every op against the shared
## catalogue; this relays the players' requests ("fellowship" actions), moves
## items between the character and the op (fund, craft, collect: the
## character is saved with the op in one transaction), keeps each fellowship's
## last view for the name tags and the valley, and pushes every new view to the
## members playing here. The Soulforge (infusing gear) is decided here.
##
## Player records (NetServer.peers) carry fellowship_id and fellowship_name.

const POLL_EVERY := 30.0
## Ops the client may send as they are; the rest are handled below.
const PLAIN_OPS := ["state", "create", "invite", "respond", "leave", "kick", "set_rank", "transfer", "disband",
		"set_permission", "deposit", "withdraw", "start", "cancel", "claim", "move", "remove", "cosmetic",
		"chest_settings", "log", "seen"]

var server: NetServer
var valley := ValleyHousing.new()
var storage := FellowshipStorage.new()
## fellowship id -> its last view from the account service
var views := {}
var _poll := POLL_EVERY
var _busy := {}  # player id -> true while an op of theirs is on its way


func _ready() -> void:
	valley.fellowships = self
	add_child(valley)
	storage.fellowships = self
	add_child(storage)


func _process(delta: float) -> void:
	_poll -= delta
	if _poll > 0.0: return
	_poll = POLL_EVERY
	# Members elsewhere (other servers) change things too: refresh each
	# fellowship with someone playing here, through one of its members.
	var asked := {}
	for p: Dictionary in server.peers.values():
		var fid := int(p.get("fellowship_id", 0))
		if not p.get("joined", false) or p.get("dead", false) or fid == 0 or asked.has(fid): continue
		asked[fid] = true
		_call(p, "state", {})


func available() -> bool:
	return server.api.base_url != ""


# --- Joining and leaving -------------------------------------------------------------

## A character was claimed: their fellowship (or invites).
func on_join(p: Dictionary) -> void:
	if not p.has("fellowship_id"):
		p.fellowship_id = 0
		p.fellowship_name = ""
	if not available(): return
	var r := await _call(p, "state", {})
	if r.ok: await _deliver_mail_atomic(p, r.data.get("result", {}).get("mail", []))


## Items the account service holds for this account (crafts from a fellowship
## they left, refunds): into the backpack with the claim, when there is room.
func _deliver_mail(p: Dictionary, mail: Array) -> void:
	if mail.is_empty(): return
	var stats := GameServer.character(p.player_id)
	if stats == null: return
	var items: Array = Net.decode_items(mail).filter(func(i: Variant) -> bool: return i != null)
	if stats.backpack.count(null) < items.size():
		server.social.system(p.player_id, "Fellowship mail is waiting for you: make room for %d item%s and travel once." % [items.size(), "" if items.size() == 1 else "s"])
		return
	if not await _synced(p): return
	var given := stats.give(items)
	var r: Dictionary = await server.api.call_api("POST", "/server/fellowship", {character_id = p.character_id, op = "mail", args = {}, data = stats.to_data()})
	if r.ok:
		server.social.system(p.player_id, "Fellowship mail: %d item%s added to your backpack." % [given, "" if given == 1 else "s"])
	else:
		for item: Item in items:
			var place := stats.find_item(item.id)
			if not place.is_empty(): stats.take(place)
		stats.changed.emit()


func on_left(p: Dictionary) -> void:
	_busy.erase(p.get("player_id", 0))


## A fellowship's tag for name plates ("" when none).
func tag_of(player_id: int) -> String:
	var p := server.social.record(player_id)
	return str(p.get("fellowship_name", "")) if not p.is_empty() else ""


func view_of(p: Dictionary) -> Dictionary:
	return views.get(int(p.get("fellowship_id", 0)), {})


# --- Requests from players -----------------------------------------------------------

## ["fellowship", op, args]
func on_action(p: Dictionary, args: Array) -> void:
	if args.is_empty() or p.get("dead", false) or not p.get("joined", false): return
	var op := str(args[0])
	var a: Dictionary = args[1] if args.size() > 1 and args[1] is Dictionary else {}
	if not available():
		_fail(p, op, "Fellowships need the account service (this server runs without one).")
		return
	if _busy.get(p.player_id, false):
		if op != "seen": _fail(p, op, "One moment, your last request is still on its way.")
		return
	_busy[p.player_id] = true
	match op:
		"fund": await _fund(p, a)
		"buy": await _buy(p, a)
		"pet_addon": await _pet_addon(p, a)
		"craft": await _craft(p, a)
		"collect": await _collect(p, a)
		"infuse": await _infuse(p, a)
		_:
			if op in PLAIN_OPS:
				var r := await _call(p, op, a)
				# An invited (or kicked, promoted) player playing here hears it at once.
				if r.ok and op in ["invite", "kick", "set_rank", "transfer"]:
					var other := server.social.find(str(a.get("username", "")))
					if not other.is_empty() and other != p: _call(other, "state", {})
	_busy.erase(p.player_id)


## One op on the account service; the answer updates everyone concerned.
func _call(p: Dictionary, op: String, a: Dictionary, data: Variant = null) -> Dictionary:
	var body := {character_id = p.character_id, op = op, args = a}
	if data != null: body.data = data
	var r: Dictionary = await server.api.call_api("POST", "/server/fellowship", body)
	if not server.peers.has(p.get("peer_id", -1)): return r
	if r.ok:
		_take(p, r.data, op)
	elif op != "state":
		_fail(p, op, str(r.error))
	return r


func _fail(p: Dictionary, op: String, text: String) -> void:
	server.social.send(p.player_id, ["fellowship_error", op, text])


func _take(p: Dictionary, answer: Dictionary, op: String) -> void:
	var before := int(p.get("fellowship_id", 0))
	var view: Variant = answer.get("fellowship")
	if view is Dictionary and not (view as Dictionary).is_empty():
		p.fellowship_id = int(view.id)
		p.fellowship_name = str(view.name)
		views[int(view.id)] = view
	else:
		p.fellowship_id = 0
		p.fellowship_name = ""
	if answer.has("dots") and int(answer.dots) != int(p.get("dots", 0)):
		var gained := int(answer.dots) - int(p.get("dots", 0))
		p.dots = int(answer.dots)
		server.economy.send_dots(p, gained, "fellowship")
	server.social.send(p.player_id, ["fellowship", {fellowship = view if view is Dictionary else null,
			invites = answer.get("invites", []), me = answer.get("me", {}), now = answer.get("now", 0.0),
			op = op, result = answer.get("result", {})}])
	if before != 0 and before != int(p.fellowship_id):
		valley.left_fellowship(p, before)
		_refresh_members(before, p)
	if int(p.fellowship_id) != 0:
		_push(int(p.fellowship_id), p)
		valley.fellowship_changed(int(p.fellowship_id))
		storage.refresh(int(p.fellowship_id))
	if before != 0 and before != int(p.fellowship_id): storage.refresh(before)


## Every other member playing here gets the new view; one who is no longer
## in it (kicked, disbanded) asks for their own state.
func _push(fid: int, source: Dictionary) -> void:
	var view: Dictionary = views.get(fid, {})
	var ids := {}
	for m: Dictionary in view.get("members", []):
		ids[int(m.get("account_id", 0))] = true
	for o: Dictionary in server.peers.values():
		if o == source or not o.get("joined", false) or int(o.get("fellowship_id", 0)) != fid: continue
		if ids.has(int(o.get("account_id", 0))):
			server.social.send(o.player_id, ["fellowship", {fellowship = view, now = Time.get_unix_time_from_system(), op = "push"}])
		else:
			_call(o, "state", {})


func _refresh_members(fid: int, source: Dictionary) -> void:
	for o: Dictionary in server.peers.values():
		if o != source and o.get("joined", false) and int(o.get("fellowship_id", 0)) == fid:
			_call(o, "state", {})


# --- Ops that move items -----------------------------------------------------------

## The character as last saved, so the account service compares against it.
func _synced(p: Dictionary) -> bool:
	if p.get("dirty", false) or p.get("vault", {}).get("dirty", false):
		var r: Dictionary = await server.save_record(p)
		return r.get("ok", false)
	return true


## {project, dots, items: {id: n}, from_treasury}: items leave the backpack
## with the op; the account service pays only what's still needed.
func _fund(p: Dictionary, a: Dictionary) -> void:
	var stats := GameServer.character(p.player_id)
	if stats == null: return
	var wanted: Dictionary = a.get("items", {}) if a.get("items", {}) is Dictionary else {}
	var items := {}
	for id: String in wanted:
		var n := mini(int(wanted[id]), count_of(stats, id))
		if n > 0: items[id] = n
	if items.is_empty():
		await _call(p, "fund", {project = str(a.get("project", "")), dots = maxi(0, int(a.get("dots", 0))),
				items = {}, from_treasury = bool(a.get("from_treasury", false)), pay = _pay(a), max_own = a.get("max_own")})
		return
	# Never more than the project still needs: ask the cached view.
	items = _cap_to_needs(p, str(a.get("project", "")), items)
	if items.is_empty():
		_fail(p, "fund", "The project doesn't need those.")
		return
	if not await _synced(p):
		_fail(p, "fund", "Your character couldn't be saved just now. Try again.")
		return
	var taken := take_items(stats, items)
	var r := await _call(p, "fund", {project = str(a.get("project", "")), dots = maxi(0, int(a.get("dots", 0))),
			items = taken, from_treasury = bool(a.get("from_treasury", false)), pay = _pay(a), max_own = a.get("max_own")}, stats.to_data())
	if not r.ok: give_items(stats, taken)


## {kind, target, slot, from_treasury}: start a project and pay all of it at
## once (the House screen's Buy).
func _buy(p: Dictionary, a: Dictionary) -> void:
	var stats := GameServer.character(p.player_id)
	if stats == null: return
	var fdata: Dictionary = view_of(p).get("data", {})
	var cost := FellowshipCatalog.project_cost(fdata, str(a.get("kind", "")), a.get("target"), str(a.get("slot", "")))
	# Bought whole: every material comes from the bags at once (none in a demo
	# stack with free materials), the Dots in full from the payer or the treasury.
	var needs: Dictionary = {} if view_of(p).get("free_materials", false) else cost.get("items", {})
	var items := {}
	for id: String in needs:
		if count_of(stats, id) < int(needs[id]):
			_fail(p, "buy", "You need every material in your bags to buy it.")
			return
		items[id] = int(needs[id])
	var args := {kind = str(a.get("kind", "")), target = a.get("target"), slot = str(a.get("slot", "")),
			dots = int(cost.get("dots", 0)), from_treasury = bool(a.get("from_treasury", false)), pay = _pay(a), max_own = a.get("max_own"), items = {}}
	if args.kind == "tier": args.target = int(a.get("target", 0))
	if items.is_empty():
		var r0 := await _call(p, "buy", args)
		if r0.ok: _buy_fx(p, args, r0)
		return
	if not await _synced(p):
		_fail(p, "buy", "Your character couldn't be saved just now. Try again.")
		return
	var taken := take_items(stats, items)
	args.items = taken
	var r := await _call(p, "buy", args, stats.to_data())
	if not r.ok: give_items(stats, taken)
	else: _buy_fx(p, args, r)


## {id, from_treasury}: something for the Pet Yard, bought whole; its
## materials leave the bags in the same step.
func _pet_addon(p: Dictionary, a: Dictionary) -> void:
	var stats := GameServer.character(p.player_id)
	if stats == null: return
	var id := str(a.get("id", ""))
	var def: Dictionary = FellowshipCatalog.data().get("pet_addons", {}).get(id, {})
	if def.is_empty():
		_fail(p, "pet_addon", "Unknown Pet Yard add-on.")
		return
	var needs: Dictionary = {} if view_of(p).get("free_materials", false) else def.get("cost", {}).get("items", {})
	var items := {}
	for item_id: String in needs:
		if count_of(stats, item_id) < int(needs[item_id]):
			_fail(p, "pet_addon", "You need every material in your bags to buy it.")
			return
		items[item_id] = int(needs[item_id])
	var args := {id = id, from_treasury = bool(a.get("from_treasury", false)), pay = _pay(a), max_own = a.get("max_own")}
	if items.is_empty():
		var r0 := await _call(p, "pet_addon", args)
		if r0.ok: server.social.send(p.player_id, ["fellowship_fx", "pet_addon", id])
		return
	if not await _synced(p):
		_fail(p, "pet_addon", "Your character couldn't be saved just now. Try again.")
		return
	var taken := take_items(stats, items)
	var r := await _call(p, "pet_addon", args, stats.to_data())
	if not r.ok: give_items(stats, taken)
	else: server.social.send(p.player_id, ["fellowship_fx", "pet_addon", id])


## How a house thing is paid: "treasury", "split" (the treasury first, the
## rest from the player) or "own"; old clients send only from_treasury.
func _pay(a: Dictionary) -> String:
	var pay := str(a.get("pay", ""))
	if pay in ["treasury", "split", "own"]: return pay
	return "treasury" if bool(a.get("from_treasury", false)) else "own"


func _buy_fx(p: Dictionary, args: Dictionary, r: Dictionary) -> void:
	var result: Dictionary = r.get("data", {}).get("result", {}) if r.get("data") is Dictionary else {}
	var project: Dictionary = result.get("project", {}) if result.get("project") is Dictionary else {}
	server.social.send(p.player_id, ["fellowship_fx", "bought", str(args.kind), str(project.get("slot", "")), bool(result.get("done", false))])


func _cap_to_needs(p: Dictionary, project_key: String, items: Dictionary) -> Dictionary:
	var project := project_of(view_of(p).get("data", {}), project_key)
	if project.is_empty(): return items
	var needs: Dictionary = project.get("needs", {}).get("items", {})
	var paid: Dictionary = project.get("paid", {}).get("items", {})
	var out := {}
	for id: String in items:
		var left := int(needs.get(id, 0)) - int(paid.get(id, 0))
		if left > 0: out[id] = mini(int(items[id]), left)
	return out


## A project in a fellowship's data by its key: "tier", "research" or a slot id.
static func project_of(fdata: Dictionary, key: String) -> Dictionary:
	if key == "tier": return fdata.get("tier_project", {}) if fdata.get("tier_project") is Dictionary else {}
	if key == "research": return fdata.get("research_project", {}) if fdata.get("research_project") is Dictionary else {}
	var s: Variant = fdata.get("slots", {}).get(key)
	if s is Dictionary and s.get("project") is Dictionary: return s.project
	return {}


## {slot, recipe}: the inputs leave the backpack with the op.
func _craft(p: Dictionary, a: Dictionary) -> void:
	var stats := GameServer.character(p.player_id)
	var recipe: Dictionary = FellowshipCatalog.recipes().get(str(a.get("recipe", "")), {})
	if stats == null or recipe.is_empty(): return
	var inputs: Dictionary = recipe.get("inputs", {})
	for id: String in inputs:
		if count_of(stats, id) < int(inputs[id]):
			_fail(p, "craft", "You need %d %s." % [int(inputs[id]), _name(id)])
			return
	# The account service checks the selected payer and both balances atomically.
	# A player with no personal Dots can still craft from the treasury.
	if not await _synced(p):
		_fail(p, "craft", "Your character couldn't be saved just now. Try again.")
		return
	var taken := take_items(stats, inputs)
	var r := await _call(p, "craft", {slot = str(a.get("slot", "")), recipe = str(a.get("recipe", "")), pay = _pay(a), max_own = a.get("max_own")}, stats.to_data())
	if r.ok:
		server.social.send(p.player_id, ["fellowship_fx", "craft", str(a.get("recipe", ""))])
	else:
		give_items(stats, taken)


## {job}: the output goes into the backpack with the op.
func _collect(p: Dictionary, a: Dictionary) -> void:
	var stats := GameServer.character(p.player_id)
	if stats == null: return
	var job := {}
	for j: Dictionary in view_of(p).get("data", {}).get("jobs", []):
		if int(j.get("id", -1)) == int(a.get("job", -2)): job = j
	if job.is_empty() or int(job.get("account", 0)) != int(p.account_id):
		_fail(p, "collect", "That isn't yours to collect.")
		return
	var recipe: Dictionary = FellowshipCatalog.recipes().get(str(job.get("recipe", "")), {})
	var output: Dictionary = (recipe.get("output", {}) as Dictionary).duplicate()
	if str(recipe.get("facility", "")) == "greenhouse":
		var extra := int(FellowshipCatalog.research_effect(view_of(p).get("data", {}), "greenhouse_yield"))
		for id: String in output: output[id] = int(output[id]) + extra
	if not await _synced(p):
		_fail(p, "collect", "Your character couldn't be saved just now. Try again.")
		return
	var given := give_items(stats, output, false)
	if given.size() != output.size() or given.keys().any(func(k: String) -> bool: return int(given[k]) != int(output[k])):
		take_items(stats, given)
		_fail(p, "collect", "Make room in your backpack first.")
		return
	var r := await _call(p, "collect", {job = int(job.id)}, stats.to_data())
	if r.ok:
		server.social.send(p.player_id, ["fellowship_fx", "collect", str(job.get("recipe", ""))])
	else:
		take_items(stats, output)


# --- The Soulforge -------------------------------------------------------------------

## {place, essence}: infuse the gear at `place` with an essence the player
## carries, at their fellowship's Soulforge (in the valley, on their plot).
func _infuse(p: Dictionary, a: Dictionary) -> void:
	var stats := GameServer.character(p.player_id)
	var place: Variant = a.get("place")
	var essence := str(a.get("essence", ""))
	if stats == null or not place is Dictionary or not Essences.is_essence(essence): return
	var fdata: Dictionary = view_of(p).get("data", {})
	if not valley.at_home(p):
		_fail(p, "infuse", "Infuse at your own house's Soulforge.")
		return
	var forge := 0
	for slot_id: String in fdata.get("slots", {}):
		var s: Dictionary = fdata.slots[slot_id]
		if str(s.get("c", "")) == "soulforge": forge = maxi(forge, int(s.get("lvl", 0)))
	var grade := Essences.grade(essence)
	if forge < grade:
		_fail(p, "infuse", "This essence needs a Soulforge of level %d." % grade)
		return
	var item := stats.item_at(place)
	var reason := Essences.can_infuse(item, essence) if item else "Pick a piece of gear."
	if reason != "":
		_fail(p, "infuse", reason)
		return
	var saving := int(FellowshipCatalog.research_effect(fdata, "essence_saving")) if not essence.begins_with("EB_") else 0
	var needed := Essences.count_needed(essence, saving)
	if count_of(stats, essence) < needed:
		_fail(p, "infuse", "You need %d %s." % [needed, _name(essence)])
		return
	if not await _synced(p):
		_fail(p, "infuse", "Your character couldn't be saved just now. Try again.")
		return
	take_items(stats, {essence: needed})
	item = stats.item_at(place)
	var previous := item.infusion
	item.infusion = essence
	stats.changed.emit()
	var r := await _call(p, "infuse", {place = place, essence = essence, grade = grade,
			pay = _pay(a), max_own = a.get("max_own")}, stats.to_data())
	if not r.ok:
		item.infusion = previous
		give_items(stats, {essence: needed})
		return
	server.social.send(p.player_id, ["fellowship_fx", "infused", item.id, essence])
	server.social.system(p.player_id, "The Soulforge flares: [b]%s[/b] is infused with %s." % [item.item_name, _name(essence)])


# --- Inventory helpers -------------------------------------------------------------

static func count_of(stats: PlayerStats, id: String) -> int:
	var n := 0
	for inventory: Array in [stats.backpack, stats.quick]:
		for item: Item in inventory:
			if item and item.id == id and item.infusion == "": n += item.count
	return n


## Takes {id: n} out of the backpack and quickslots (whatever is there, up to n).
static func take_items(stats: PlayerStats, items: Dictionary) -> Dictionary:
	var taken := {}
	for id: String in items:
		var left := int(items[id])
		for inventory: Array in [stats.backpack, stats.quick]:
			for i in inventory.size():
				var item: Item = inventory[i]
				if left <= 0 or item == null or item.id != id or item.infusion != "": continue
				var n := mini(left, item.count)
				item.count -= n
				left -= n
				if item.count <= 0: inventory[i] = null
		if int(items[id]) - left > 0: taken[id] = int(items[id]) - left
	if not taken.is_empty(): stats.changed.emit()
	return taken


## Puts {id: n} into the backpack (stacking first). With `spill`, what doesn't
## fit... stays out; returns what went in.
static func give_items(stats: PlayerStats, items: Dictionary, _spill := true) -> Dictionary:
	var given := {}
	for id: String in items:
		var left := int(items[id])
		while left > 0:
			var item := Items.make(id)
			if item == null: break
			item.count = mini(left, maxi(1, item.stack_max))
			var before := item.count
			if stats.give([item]) == 0: break
			left -= before
			given[id] = int(given.get(id, 0)) + before
	if not given.is_empty(): stats.changed.emit()
	return given


static func _name(id: String) -> String:
	var item := Items.make(id) if Items.exists(id) else null
	return item.item_name if item else id


## Soulbound-safe replacement for _deliver_mail. The caller must use this entry
## point so inventory actions pause until the service commits the delivery.
func _deliver_mail_atomic(p: Dictionary, mail: Array) -> void:
	if mail.is_empty() or not await _synced(p): return
	var stats := GameServer.character(p.player_id)
	if stats == null: return
	var items := Net.decode_items(mail).filter(func(i: Variant) -> bool: return i != null)
	if stats.backpack.count(null) < items.size():
		server.social.system(p.player_id, "Mail is waiting. Make room in your backpack and travel again.")
		return
	while p.get("saving", false): await get_tree().process_frame
	p.saving = true
	stats.give(items)
	var r: Dictionary = await server.api.call_api("POST", "/server/fellowship", {character_id = p.character_id, op = "mail", args = {}, data = stats.to_data()})
	if not r.ok:
		# Undo only the delivered quantities, matching the complete instance
		# identity. Never remove an unrelated item that happens to share its id.
		for entry: Variant in mail:
			if not entry is Dictionary: continue
			var left := int(entry.get("count", 1))
			for place: Dictionary in _mail_places(stats):
				var item := stats.item_at(place)
				if left <= 0 or item == null or item.id != str(entry.get("id", "")) or item.infusion != str(entry.get("inf", "")): continue
				if item.soulbound_owner != int(entry.get("sb", 0)) or item.soulbound_id != str(entry.get("sid", "")): continue
				var take := mini(left, item.count)
				item.count -= take
				left -= take
				if item.count == 0: stats._put(place, null)
		stats.changed.emit()
	p.saving = false
	server.social.system(p.player_id, "Your mail arrived." if r.ok else "Your mail is still waiting. Try travelling again.")


func _mail_places(stats: PlayerStats) -> Array[Dictionary]:
	var places: Array[Dictionary] = []
	for slot: String in stats.gear: places.append({kind = "gear", key = slot})
	for index: int in stats.backpack.size(): places.append({kind = "pack", key = index})
	for index: int in stats.quick.size(): places.append({kind = "quick", key = index})
	return places
