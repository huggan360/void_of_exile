class_name MarketClient
extends RefCounted
## Shared market state for the screen. Prices are total Dots for the listing.

class Events:
	extends RefCounted
	signal changed(op: String)
	signal failed(op: String, text: String)

static var events := Events.new()
static var last_search := {listings = [], page = 0, total = 0}
static var mine := {open = [], history = []}
static var last_result := {}
static var dots := 0
static var now := 0.0
static var _pending := false
static var _queue: Array = []


static func send(op: String, args: Dictionary = {}) -> void:
	if not Net.is_client(): return
	_queue.append([op, args.duplicate(true)])
	_send_next()


static func reset() -> void:
	_pending = false
	_queue.clear()
	last_search = {listings = [], page = 0, total = 0}
	mine = {open = [], history = []}
	last_result = {}
	dots = 0
	now = 0.0


static func _send_next() -> void:
	if _pending or _queue.is_empty() or not Net.is_client(): return
	_pending = true
	Net.client.send_action("market", _queue.pop_front())


static func receive(ev: Array) -> void:
	if ev.is_empty(): return
	if str(ev[0]) == "market_error":
		if ev.size() >= 3: events.failed.emit(str(ev[1]), str(ev[2]))
		_pending = false
		_send_next()
		return
	if str(ev[0]) != "market" or ev.size() < 2 or not ev[1] is Dictionary: return
	var answer: Dictionary = ev[1]
	var op := str(answer.get("op", ""))
	last_result = answer.get("result", {}) if answer.get("result") is Dictionary else {}
	dots = int(answer.get("dots", dots))
	now = float(answer.get("now", now))
	match op:
		"search":
			last_search = {listings = last_result.get("listings", []), page = int(last_result.get("page", 0)), total = int(last_result.get("total", 0))}
		"mine":
			mine = {open = last_result.get("open", []), history = last_result.get("history", [])}
		"list", "buy", "cancel":
			var listing: Dictionary = last_result.get("listing", {})
			var id := int(listing.get("id", 0))
			if id > 0:
				var previous: Array = last_search.listings
				last_search.listings = _without(previous, id)
				last_search.total = maxi(0, int(last_search.total) - (previous.size() - last_search.listings.size()))
				mine.open = _without(mine.open, id)
				if op == "list": mine.open.push_front(listing)
				if op == "buy":
					mine.history = _without(mine.history, id)
					mine.history.push_front(listing)
					mine.history.resize(mini(30, mine.history.size()))
	events.changed.emit(op)
	_pending = false
	_send_next()


static func _without(listings: Array, id: int) -> Array:
	return listings.filter(func(entry: Dictionary) -> bool: return int(entry.get("id", 0)) != id)


## Match the cheapest unit price on the current search page, rounding up.
## With no comparable listing, use material value, forge value or shop stock.
static func suggested_price(item_id: String, count: int) -> int:
	var cheapest := INF
	for listing: Dictionary in last_search.listings:
		var item: Dictionary = listing.get("item", {})
		if str(item.get("id", "")) != item_id or str(listing.get("status", "open")) != "open": continue
		var price := float(listing.get("price", 0)) / maxi(1, int(item.get("count", 1)))
		if price > 0.0: cheapest = minf(cheapest, price)
	if cheapest == INF:
		var item := Items.make(item_id) if Items.exists(item_id) else null
		cheapest = float(maxi(1, FellowshipCatalog.value(item_id)))
		if item: cheapest = maxf(cheapest, Dots.dismantle_value(item) * 2.0)
		var shop_price := INF
		for shop: Dictionary in Shops.state.get("shops", {}).values():
			for entry: Dictionary in shop.get("stock", []):
				if str(entry.get("id", "")) == item_id and int(entry.get("price", 0)) > 0:
					shop_price = minf(shop_price, int(entry.price))
		if shop_price != INF: cheapest = maxf(cheapest, ceilf(shop_price * 0.75))
	return clampi(ceili(cheapest * maxi(1, count)), 1, 10000000)
