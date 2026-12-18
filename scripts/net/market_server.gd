class_name MarketServer
extends Node
## The service owns listings and payments. Only server-observed items are
## moved, with the character save in the same service transaction.

const OPS := ["search", "mine", "list", "buy", "cancel"]
const MAX_PRICE := 10000000
var server: NetServer
var _busy := {}


func _ready() -> void:
	MarketHall.register_taverns()


func _exit_tree() -> void:
	MarketHall._clerks.erase(0)


func on_action(p: Dictionary, args: Array) -> void:
	if args.is_empty() or not p.get("joined", false) or p.get("dead", false): return
	var op := str(args[0])
	if args.size() != 2 or not args[1] is Dictionary or op not in OPS:
		_fail(p, op, "Choose a market action and try again.")
		return
	if server.api.base_url == "" or server.config.test_mode:
		_fail(p, op, "The market needs a connected account service.")
		return
	if _busy.has(p.player_id):
		_fail(p, op, "One moment, your last request is still on its way.")
		return
	_busy[p.player_id] = true
	if op in ["search", "mine"]:
		var r := await _call(p, op, args[1])
		if r.ok: _publish(p, op, r.data)
	else:
		await _trade(p, op, args[1])
	_busy.erase(p.player_id)


func _trade(p: Dictionary, op: String, args: Dictionary) -> void:
	if not _near_clerk(p):
		_fail(p, op, "Visit the Market Clerk in the Tavern to trade.")
		return
	if p.get("saving", false) or server.fellowship.storage.locked(p):
		_fail(p, op, "Your items are being saved. Try again in a moment.")
		return
	var character_id := int(p.character_id)
	if not await _synced(p):
		_fail(p, op, "Your character couldn't be saved just now. Try again.")
		return
	var stats := GameServer.character(p.player_id)
	if not _active(p): return
	if stats == null or int(p.character_id) != character_id or p.get("dead", false) or p.get("switching", false):
		_fail(p, op, "Your character changed. Open the market again.")
		return
	if p.get("saving", false) or server.fellowship.storage.locked(p) or not _near_clerk(p):
		_fail(p, op, "Stay by the Market Clerk and try again in a moment.")
		return
	# The same lock used by inventory actions and character saves. Hold it
	# through the response, so neither autosave nor a move can keep a draft.
	p.saving = true
	var outgoing := {}
	var before_pack := _copy_items(stats.backpack)
	var before_quick := _copy_items(stats.quick)
	if op == "list":
		outgoing = _take_listing(p, stats, args)
	else:
		outgoing = _give_listing(p, stats, op, args)
	if outgoing.is_empty():
		p.saving = false
		return
	var r := await _call(p, op, outgoing, stats.to_data())
	if not r.ok:
		stats.backpack.assign(before_pack)
		stats.quick.assign(before_quick)
		stats.changed.emit()
	p.saving = false
	if r.ok: _publish(p, op, r.data)


func _take_listing(p: Dictionary, stats: PlayerStats, args: Dictionary) -> Dictionary:
	var place: Variant = args.get("place")
	if not place is Dictionary or str(place.get("kind", "")) not in ["pack", "quick"]:
		_fail(p, "list", "Choose an item in your backpack or quickslots.")
		return {}
	var slots: Array = stats.quick if place.kind == "quick" else stats.backpack
	var key: Variant = place.get("key")
	if not key is int or key < 0 or key >= slots.size():
		_fail(p, "list", "Choose an inventory slot.")
		return {}
	var item := stats.item_at(place)
	var reason := listing_refusal(item)
	if reason != "":
		_fail(p, "list", reason)
		return {}
	var count: Variant = args.get("count", item.count)
	var price: Variant = args.get("price")
	if not count is int or count < 1 or count > item.count or (item.stack_max <= 1 and count != item.count):
		_fail(p, "list", "Choose how many to sell from this stack.")
		return {}
	if not price is int or price < 1 or price > MAX_PRICE:
		_fail(p, "list", "Choose a whole price from 1 to 10,000,000 Dots.")
		return {}
	var outgoing := {item = {id = item.id, count = count}, name = item.item_name.left(80), price = price}
	# Do not serialize inf="": the service rejects the presence of that key
	# on listing items. Inventory saves still use the ordinary item serializer.
	if count == item.count: stats.take(place)
	else:
		item.count -= int(count)
		stats.changed.emit()
	return outgoing


static func listing_refusal(item: Item) -> String:
	if item == null: return "That item isn't there any more."
	if item.infusion != "": return "Infused items stay with you."
	if item.soulbound_owner > 0 or item.soulbound_id != "": return "Lent items cannot go on the market."
	if item.is_story() or item.is_key() or item.id.begins_with("story_") or item.id.begins_with("quest_") or item.id.begins_with("key_"):
		return "Keep story items and keys for your journey."
	if item.slot in ["weapon", "armor", "spell", "bonus"] and (item.tier < 1 or item.tier > 4):
		return "Only grade 1 to 4 gear can be sold here."
	if item.id == "backpack" or item.id.begins_with("elixir_of_"):
		return "Soulbound items stay with you."
	if item.soulbound(): return "Soulbound items stay with you."
	return ""


func _give_listing(p: Dictionary, stats: PlayerStats, op: String, args: Dictionary) -> Dictionary:
	var id: Variant = args.get("listing_id")
	if not id is int or id < 1:
		_fail(p, op, "Choose a listing first.")
		return {}
	var listing := {}
	for entry: Dictionary in p.get("market_search", []) + p.get("market_mine", []):
		if int(entry.get("id", 0)) == id: listing = entry
	if listing.is_empty() or str(listing.get("status", "")) != "open":
		_fail(p, op, "Refresh the market and choose an open listing.")
		return {}
	var outgoing := {listing_id = id}
	if op == "buy":
		var price: Variant = args.get("price")
		if not price is int or price != int(listing.get("price", 0)):
			_fail(p, op, "The price changed. Refresh the market.")
			return {}
		outgoing.price = price
	elif int(listing.get("seller", 0)) != int(p.get("account_id", 0)):
		_fail(p, op, "Only the seller can cancel this listing.")
		return {}
	var wire: Dictionary = listing.get("item", {})
	var item := Items.make(str(wire.get("id", ""))) if Items.exists(str(wire.get("id", ""))) else null
	if item == null or listing_refusal(item) != "" or int(wire.get("count", 0)) < 1:
		_fail(p, op, "This item isn't available on this game version.")
		return {}
	item.count = int(wire.count)
	if not _add_backpack(stats, item):
		_fail(p, op, "Make room in your backpack first.")
		return {}
	stats.changed.emit()
	return outgoing


## Plan capacity before touching a slot. Market returns use only backpack
## space and never top up quickslots or spill into ground bags.
static func _add_backpack(stats: PlayerStats, item: Item) -> bool:
	var capacity := 0
	for held: Item in stats.backpack:
		if held == null: capacity += maxi(1, item.stack_max)
		elif _stacks(item, held): capacity += maxi(0, held.stack_max - held.count)
	if capacity < item.count: return false
	var left := item.count
	for held: Item in stats.backpack:
		if not _stacks(item, held): continue
		var n := mini(left, maxi(0, held.stack_max - held.count))
		held.count += n
		left -= n
	for key in stats.backpack.size():
		if left == 0: break
		if stats.backpack[key] != null: continue
		var part := item.duplicate(true) as Item
		part.count = mini(left, maxi(1, item.stack_max))
		stats.backpack[key] = part
		left -= part.count
	return true


static func _stacks(item: Item, held: Item) -> bool:
	return held != null and item.stack_max > 1 and held.id == item.id and held.infusion == "" and held.soulbound_owner == 0 and held.soulbound_id == ""


static func _copy_items(items: Array) -> Array[Item]:
	var out: Array[Item] = []
	for item: Item in items: out.append(item.duplicate(true) as Item if item else null)
	return out


func _synced(p: Dictionary) -> bool:
	if p.get("dirty", false) or p.get("vault", {}).get("dirty", false):
		var r: Dictionary = await server.save_record(p)
		return r.get("ok", false)
	return true


func _near_clerk(p: Dictionary) -> bool:
	return MarketHall.near_clerk(str(p.get("realm", "")), p.get("pos", Vector3.INF))


func _active(p: Dictionary) -> bool:
	return server.peers.get(p.get("peer_id", -1), {}) == p


func _call(p: Dictionary, op: String, args: Dictionary, data: Variant = null) -> Dictionary:
	var body := {character_id = p.character_id, op = op, args = args}
	if data != null: body.data = data
	var r: Dictionary = await server.api.call_api("POST", "/server/market", body)
	if not r.ok: _fail(p, op, str(r.get("error", "The market couldn't answer. Try again.")))
	return r


func _publish(p: Dictionary, op: String, answer: Dictionary) -> void:
	if not _active(p): return
	var result: Dictionary = answer.get("result", {})
	if op == "search": p.market_search = result.get("listings", [])
	elif op == "mine": p.market_mine = result.get("open", [])
	elif result.get("listing") is Dictionary:
		var listing: Dictionary = result.listing
		for key: String in ["market_search", "market_mine"]:
			p[key] = (p.get(key, []) as Array).filter(func(entry: Dictionary) -> bool: return int(entry.get("id", 0)) != int(listing.id))
		if op == "list": p.market_mine.push_front(listing)
	var gained := int(answer.get("dots", p.get("dots", 0))) - int(p.get("dots", 0))
	p.dots = int(answer.get("dots", p.get("dots", 0)))
	server.economy.send_dots(p, gained, "market")
	server.social.send(p.player_id, ["market", {op = op, result = result, dots = p.dots, now = answer.get("now", 0.0)}])


func _fail(p: Dictionary, op: String, text: String) -> void:
	if _active(p): server.social.send(p.player_id, ["market_error", op, text])
