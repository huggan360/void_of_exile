class_name FellowshipClient
extends RefCounted
## The client's side of fellowships (docs/FELLOWSHIP.md): the last view the
## server sent, the requests going back, and small helpers the panels share.
## Connect to `FellowshipClient.events.changed` (a plain object signal: a
## static Signal on a script resolves to the Resource's own `changed`).

class Events:
	extends RefCounted
	signal changed
	## An op was refused: (op, reason).
	signal failed(op: String, text: String)
	## Something to celebrate or animate: ["craft", recipe], ["collect", recipe],
	## ["infused", item id, essence], ["claim", project]...
	signal fx(ev: Array)
	## A plot in the valley the player is in changed: (realm id, index, wire or null).
	signal plot(realm_id: String, index: int, wire: Variant)

static var events := Events.new()
## The fellowship ({} when none): id, name, treasury, data, members, permissions, chests...
static var view := {}
static var invites: Array = []
static var me := {}
## The account service's clock at the last answer, and our clock then.
static var _service_now := 0.0
static var _received_at := 0.0
static var last_op := ""
static var last_result := {}


static func receive(ev: Array) -> void:
	match str(ev[0]):
		"fellowship":
			var d: Dictionary = ev[1]
			var v: Variant = d.get("fellowship")
			if str(d.get("op", "")) != "push" or v is Dictionary:
				view = v if v is Dictionary else {}
			if d.has("invites"): invites = d.invites
			if d.has("me") and not (d.me as Dictionary).is_empty(): me = d.me
			if float(d.get("now", 0.0)) > 0.0:
				_service_now = float(d.now)
				_received_at = Time.get_ticks_msec() / 1000.0
			last_op = str(d.get("op", ""))
			last_result = d.get("result", {}) if d.get("result") is Dictionary else {}
			if last_op == "claim": events.fx.emit(["claim"])
			events.changed.emit()
		"fellowship_error":
			events.failed.emit(str(ev[1]), str(ev[2]))
		"fellowship_fx":
			events.fx.emit(ev.slice(1))
		"valley_plot":
			events.plot.emit(str(ev[1]), int(ev[2]), ev[3])


static func send(op: String, args := {}) -> void:
	if Net.is_client(): Net.client.send_action("fellowship", [op, args])


static func member() -> bool: return not view.is_empty()
static func data() -> Dictionary: return view.get("data", {})
static func tier() -> int: return int(data().get("tier", 1))
static func name() -> String: return str(view.get("name", ""))


## The account service's time now (timers count against it).
static func now() -> float:
	if _service_now <= 0.0: return Time.get_unix_time_from_system()
	return _service_now + Time.get_ticks_msec() / 1000.0 - _received_at


static func my_rank() -> String:
	var mine := int(me.get("account_id", 0))
	for m: Dictionary in view.get("members", []):
		if int(m.get("account_id", -1)) == mine: return str(m.get("rank", "member"))
	return str(me.get("rank", "member"))


## Whether my rank allows `action` (the fellowship's permissions).
static func can(action: String) -> bool:
	if not member(): return false
	var perms: Dictionary = view.get("permissions", FellowshipCatalog.rules().get("permissions", {}))
	var need := str(perms.get(action, "leader"))
	return FellowshipCatalog.rank_value(my_rank()) >= FellowshipCatalog.rank_value(need)


## "funding", "waiting" (paid, no free builder), "building", "ready" or "".
static func project_state(project: Variant) -> String:
	if not project is Dictionary or (project as Dictionary).is_empty(): return ""
	var started := float(project.get("started", 0.0))
	if started <= 0.0:
		return "waiting" if paid_fraction(project) >= 0.999 else "funding"
	return "ready" if float(project.get("ends", 0.0)) <= now() else "building"


static func paid_fraction(project: Dictionary) -> float:
	var needs: Dictionary = project.get("needs", {})
	var paid: Dictionary = project.get("paid", {})
	var total := float(int(needs.get("dots", 0)))
	var done := minf(float(int(paid.get("dots", 0))), total)
	for id: String in needs.get("items", {}):
		var worth := float(maxi(1, FellowshipCatalog.value(id)))
		total += int(needs.items[id]) * worth
		done += minf(int(paid.get("items", {}).get(id, 0)), int(needs.items[id])) * worth
	return 1.0 if total <= 0.0 else clampf(done / total, 0.0, 1.0)


static func time_left(project: Dictionary) -> float:
	return maxf(0.0, float(project.get("ends", 0.0)) - now())


## Every project (tier, research, slots) as [key, project].
static func projects() -> Array:
	var out: Array = []
	var d := data()
	if d.get("tier_project") is Dictionary: out.append(["tier", d.tier_project])
	if d.get("research_project") is Dictionary: out.append(["research", d.research_project])
	for slot_id: String in d.get("slots", {}):
		var s: Variant = d.slots[slot_id]
		if s is Dictionary and s.get("project") is Dictionary: out.append([slot_id, s.project])
	return out


## How many of construction `id` the house has (built or being built).
static func count_built(id: String) -> int:
	var n := 0
	for slot_id: String in data().get("slots", {}):
		if str(data().slots[slot_id].get("c", "")) == id: n += 1
	return n


## A crafting facility's level by slot ("" slot = the best of that facility).
static func facility_level(slot_id: String) -> int:
	var s: Dictionary = data().get("slots", {}).get(slot_id, {})
	return int(s.get("lvl", 0))


## Crafting jobs in a slot.
static func jobs_in(slot_id: String) -> Array:
	return (data().get("jobs", []) as Array).filter(func(j: Dictionary) -> bool: return str(j.get("slot", "")) == slot_id)


## Whether `player_name` is in my fellowship (not me).
static func is_fellow(player_name: String) -> bool:
	if not member() or player_name == "": return false
	for m: Dictionary in view.get("members", []):
		if str(m.get("username", "")).nocasecmp_to(player_name) == 0:
			return int(m.get("account_id", -1)) != int(me.get("account_id", 0))
	return false


## Fellows online on this game server, by name (party invites reach them).
static func fellows_here() -> Array[String]:
	var out: Array[String] = []
	if not member() or not Net.is_client() or Net.client == null: return out
	var here := {}
	for entry: Array in Net.client.roster: here[str(entry[1]).to_lower()] = true
	for m: Dictionary in view.get("members", []):
		var who := str(m.get("username", ""))
		if int(m.get("account_id", -1)) != int(me.get("account_id", 0)) and here.has(who.to_lower()): out.append(who)
	return out


static func username_of(account_id: int) -> String:
	for m: Dictionary in view.get("members", []):
		if int(m.get("account_id", -1)) == account_id: return str(m.get("username", "?"))
	return "a former member"
