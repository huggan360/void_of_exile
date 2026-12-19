class_name ModerationServer
extends Node
## The developers' reach into a running server (Net.server.moderation), all
## through the heartbeat NetServer already sends the account service:
##
##   out: chat lines said since the last beat ("chat") and the commands that
##        were carried out ("done": [{id, ok, result}])
##   in:  "commands" (kick, slot, dots, message) and the open "gifts" of the
##        accounts playing here
##
## Players reach it with the "report" action (/report and the Esc menu) and
## "gift" (claim a gift from the developers). See void_of_exile_account's
## server/admin_store.py for the other side.
##
## Client events (Net.c_social): ["gift", gift], ["gift_done", id, ok, text],
## ["report_done", ok, text], ["dev_message", from, text].

const CHAT_KEEP := 400  # lines waiting for the next heartbeat at most

var server: NetServer
var _chat: Array = []
var _done: Array = []
## account id -> [gift] from the last heartbeat
var _gifts := {}
var _reporting := {}


# --- The heartbeat --------------------------------------------------------------------

## A chat line for the account service's log (only say, tell and party).
func log_chat(p: Dictionary, channel: String, text: String, to: Dictionary = {}) -> void:
	_chat.append({t = Time.get_unix_time_from_system(), r = str(p.get("realm", "")), ch = channel,
		a = int(p.get("account_id", 0)), n = str(p.get("name", "")), ta = int(to.get("account_id", 0)),
		tn = str(to.get("name", "")), x = text})
	if _chat.size() > CHAT_KEEP: _chat = _chat.slice(_chat.size() - CHAT_KEEP)


## What goes into the next heartbeat (taken: a failed beat puts them back).
func outgoing() -> Dictionary:
	var out := {chat = _chat, done = _done}
	_chat = []
	_done = []
	return out


func beat_failed(sent: Dictionary) -> void:
	_chat = sent.get("chat", []) + _chat
	_done = sent.get("done", []) + _done


func on_beat(reply: Dictionary) -> void:
	for command: Variant in reply.get("commands", []):
		if command is Dictionary: _run(command)
	var gifts: Variant = reply.get("gifts", {})
	if gifts is Dictionary:
		_gifts = {}
		for key: Variant in gifts: _gifts[int(key)] = gifts[key]
		for p: Dictionary in server.peers.values():
			if p.joined: _offer(p)


# --- Commands ---------------------------------------------------------------------------

func _run(c: Dictionary) -> void:
	var account := int(c.get("account_id", 0))
	var result := ""
	var ok := false
	match str(c.get("kind", "")):
		"kick":
			for peer_id: int in server.peers.keys():
				if int(server.peers[peer_id].get("account_id", 0)) == account:
					print("[server] %s was disconnected by a developer" % server.peers[peer_id].get("name", "?"))
					server._refuse(peer_id, str(c.get("reason", "A developer disconnected you.")))
					ok = true
			result = "" if ok else "Not on this server any more."
		"dots":
			for p: Dictionary in _peers_of(account):
				var before := int(p.get("dots", 0))
				p.dots = int(c.get("dots", before))
				server.economy.send_dots(p, p.dots - before, "gift")
				ok = true
			result = "" if ok else "Not on this server any more."
		"message":
			for p: Dictionary in _peers_of(account):
				server.social.send(p.player_id, ["dev_message", str(c.get("from", "A developer")), str(c.get("text", ""))])
				ok = true
			result = "" if ok else "Not on this server any more."
		"slot":
			result = _slot(c)
			ok = result == ""
		_:
			result = "This server doesn't know that command."
	_done.append({id = int(c.get("id", 0)), ok = ok, result = result})


func _peers_of(account: int) -> Array:
	return server.peers.values().filter(func(p: Dictionary) -> bool: return p.joined and int(p.get("account_id", 0)) == account)


## Puts an item (or nothing) in one slot of a character playing here, if the
## slot still holds what the developer saw.
func _slot(c: Dictionary) -> String:
	var p := {}
	for o: Dictionary in server.peers.values():
		if o.joined and int(o.character_id) == int(c.get("character_id", 0)): p = o
	if p.is_empty() or p.dead: return "That hero isn't playing here any more."
	var stats := GameServer.character(p.player_id)
	if stats == null: return "That hero isn't playing here any more."
	var kind := str(c.get("place", ""))
	var place := {kind = "pack" if kind == "backpack" else kind, key = c.get("slot")}
	if kind == "gear":
		if not str(place.key) in PlayerStats.GEAR_SLOTS: return "Unknown gear slot."
		place.key = str(place.key)
	elif kind in ["backpack", "quick"]:
		place.key = int(place.key)
		var size := stats.backpack.size() if kind == "backpack" else stats.quick.size()
		if place.key < 0 or place.key >= size: return "That slot doesn't exist."
	else:
		return "Unknown place."
	var held := stats.item_at(place)
	var expect: Variant = c.get("expect")
	if (expect == null) != (held == null) or (held != null and expect is Dictionary and held.id != str(expect.get("id", ""))):
		return "The slot changed in game meanwhile. Refresh and try again."
	var item: Item = null
	var wanted: Variant = c.get("item")
	if wanted is Dictionary:
		if not Items.exists(str(wanted.get("id", ""))): return "This server doesn't know %s." % str(wanted.get("id", ""))
		item = Items.make(str(wanted.id))
		item.count = clampi(int(wanted.get("count", 1)), 1, maxi(1, item.stack_max))
		if kind == "gear" and not stats.fits(item, place): return "%s can't wear that there." % PlayerClasses.display_name(stats.class_id)
		if kind == "quick" and not stats.fits(item, place): return "Quick slots only take things to drink or use."
	stats._put(place, item)
	stats.changed.emit()  # saved and sent to the player like any change
	server.social.system(p.player_id, "A developer changed your %s." % ("gear" if kind == "gear" else "bags"))
	return ""


# --- Gifts ------------------------------------------------------------------------------

## Shows a player their gifts that this session hasn't shown yet.
func _offer(p: Dictionary) -> void:
	var shown: Dictionary = p.get("gifts_shown", {})
	for gift: Dictionary in _gifts.get(int(p.get("account_id", 0)), []):
		if shown.has(int(gift.id)): continue
		shown[int(gift.id)] = true
		server.social.send(p.player_id, ["gift", gift])
	p.gifts_shown = shown


## A player claims a gift: it goes in the backpack and the Dots on the
## account, saved in one go, or not at all.
func claim(p: Dictionary, gift_id: int) -> void:
	var gift := {}
	for g: Dictionary in _gifts.get(int(p.get("account_id", 0)), []):
		if int(g.id) == gift_id: gift = g
	if gift.is_empty():
		_answer_gift(p, gift_id, false, "That gift was already claimed.")
		return
	var stats := GameServer.character(p.player_id)
	if stats == null or p.dead or p.get("claiming_gift", false): return
	var items: Array = []
	for entry: Variant in gift.get("items", []):
		if not entry is Dictionary or not Items.exists(str(entry.get("id", ""))): continue
		var left := clampi(int(entry.get("count", 1)), 1, 999)
		while left > 0:
			var item := Items.make(str(entry.id))
			item.count = mini(left, maxi(1, item.stack_max))
			left -= item.count
			items.append(item)
	var needed := _slots_needed(stats, items)
	if stats.backpack.count(null) < needed:
		_answer_gift(p, gift_id, false, "Make room in your backpack first: %d free slot%s needed." % [needed, "" if needed == 1 else "s"])
		return
	p.claiming_gift = true
	if not await server.fellowship._synced(p):
		p.claiming_gift = false
		_answer_gift(p, gift_id, false, "Your hero couldn't be saved. Try again in a moment.")
		return
	while p.get("saving", false): await get_tree().process_frame
	if not server.peers.has(int(p.peer_id)) or p.dead:
		p.claiming_gift = false
		return
	p.saving = true
	var before: Dictionary = stats.to_data()
	stats.give(items)
	var r: Dictionary = await server.api.call_api("POST", "/server/gift/claim", {character_id = p.character_id, gift_id = gift_id, data = stats.to_data()})
	if not r.ok:
		_undo(stats, before)
	p.saving = false
	p.claiming_gift = false
	if r.ok:
		var account := int(p.get("account_id", 0))
		_gifts[account] = _gifts.get(account, []).filter(func(g: Dictionary) -> bool: return int(g.id) != gift_id)
		if r.data.get("dots") != null:
			p.dots = int(r.data.dots)
			server.economy.send_dots(p, int(gift.get("dots", 0)), "gift")
		_answer_gift(p, gift_id, true, "")
	else:
		_answer_gift(p, gift_id, false, str(r.error))


## Backpack slots the items need beyond the stacks they can top up.
static func _slots_needed(stats: PlayerStats, items: Array) -> int:
	var room := {}
	for other: Variant in stats.quick + stats.backpack:
		if other is Item and other.stack_max > 1 and other.infusion == "" and other.soulbound_owner == 0:
			room[other.id] = int(room.get(other.id, 0)) + other.stack_max - other.count
	var needed := 0
	for item: Item in items:
		var top := mini(item.count, int(room.get(item.id, 0)))
		room[item.id] = int(room.get(item.id, 0)) - top
		if item.count - top > 0: needed += 1
	return needed


## Puts the inventory back the way it was before a refused claim.
static func _undo(stats: PlayerStats, before: Dictionary) -> void:
	stats.backpack.fill(null)
	var pack: Array = before.get("backpack", [])
	for i in mini(pack.size(), stats.backpack.size()): stats.backpack[i] = PlayerStats._item_from(pack[i])
	var quick: Array = before.get("quick", [])
	for i in mini(quick.size(), stats.quick.size()): stats.quick[i] = PlayerStats._item_from(quick[i])
	stats.changed.emit()


func _answer_gift(p: Dictionary, gift_id: int, ok: bool, text: String) -> void:
	server.social.send(p.player_id, ["gift_done", gift_id, ok, text])


## A joining or switching player sees their waiting gifts again.
func on_join(p: Dictionary) -> void:
	p.gifts_shown = {}
	_offer(p)


# --- Reports ----------------------------------------------------------------------------

## ["report", name, category, reason]: sent to the developers with the chat around it.
func report(p: Dictionary, args: Array) -> void:
	if args.size() != 3 or _reporting.get(p.player_id, false): return
	var target := str(args[0]).strip_edges().left(24)
	if target == "":
		server.social.send(p.player_id, ["report_done", false, "Write who you are reporting."])
		return
	if server.config.test_mode or server.api.server_key == "":
		server.social.send(p.player_id, ["report_done", false, "Reports need an online server."])
		return
	_reporting[p.player_id] = true
	var r: Dictionary = await server.api.call_api("POST", "/server/report", {account_id = int(p.get("account_id", 0)),
			target = target, category = str(args[1]).left(20), reason = str(args[2]).left(500), realm = str(p.get("realm", ""))})
	_reporting.erase(p.player_id)
	if r.ok:
		print("[server] %s reported %s (%s)" % [p.name, target, str(args[1])])
		server.social.send(p.player_id, ["report_done", true, "Thank you. Your report about %s went to the developers." % str(r.data.get("target", target))])
	else:
		server.social.send(p.player_id, ["report_done", false, str(r.error)])
