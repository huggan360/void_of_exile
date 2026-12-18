class_name MarketScreen
extends GameScreen
## The player market (from the Market Clerk in the Tavern), full screen like the
## House screen: Browse (search every open listing, by kind, cheapest or
## newest first), Sell (pick something you carry, set a price, list it) and
## My listings (what you have up, with Cancel, and what sold or was bought).
## The account service keeps the listings for every server; MarketClient talks
## to it through the game server. A sale pays the seller at once, less 5%.

const CATS := [
	{id = "browse", name = "Browse", color = Color("ffb35c"), blurb = "Everything other players are selling. The price is for the whole stack."},
	{id = "sell", name = "Sell", color = Color("c6f566"), blurb = "Pick something you carry and set a price. When it sells, the Dots are yours at once, less a 5% market fee."},
	{id = "listings", name = "My listings", color = Color("6cc8ff"), blurb = "What you have for sale, and what sold or was bought lately."},
]
const KINDS := [["", "Everything"], ["material", "Materials"], ["essence", "Essences"], ["potion", "Potions"], ["gear", "Gear"], ["other", "Other"]]
const FEE := 0.05

var query := ""
var kind := ""
var sort := "price"
var search_page := 0
var _search_field: LineEdit
var _tooltip := ItemTooltip.new()
var _mine := DotsCounter.amount(0, 22)
## Sell: the chosen place in the inventory, how many and the price.
var _sell_place := {}
var _sell_count := 1
var _sell_price := 0
var _price_field: LineEdit
var _waiting := false


static func open(host: Node, p_stats: PlayerStats, anchor: Node3D) -> MarketScreen:
	for old: Node in host.get_tree().get_nodes_in_group("market_screen"): old.queue_free()
	var s := MarketScreen.new()
	s.stats = p_stats
	s._anchor = anchor
	var layer := CanvasLayer.new()
	layer.layer = 30
	layer.add_child(s)
	host.add_child(layer)
	s.tree_exited.connect(layer.queue_free)
	return s


## Why an item can't be sold here ("" when it can).
static func refusal(item: Item) -> String:
	if item == null: return "Nothing there."
	if item.soulbound(): return "Soulbound things stay with you."
	if item.infusion != "": return "Infused gear can't be sold."
	if item.is_story() or item.is_key(): return "That can't be sold."
	if item.id.length() > 1 and item.id[0] == "G" and item.id[1].is_valid_int():
		if not (item.id[1] in ["1", "2", "3", "4"] and item.id.substr(2, 1) == "_"): return "Only grade 1 to 4 gear sells here."
	return ""


func _init() -> void:
	cats = CATS
	page = "browse"
	emblem_icon = "market"
	reach = 8.0


func _ready() -> void:
	add_to_group("market_screen")
	add_money("YOUR DOTS", _mine)
	super._ready()
	_tooltip.stats = stats
	add_child(_tooltip)
	MarketClient.events.changed.connect(func(op: String) -> void:
		_waiting = false
		if op == "buy":
			say("Bought. It is in your backpack.", UIStyle.ACCENT)
			GameAudio.play("ui.purchase", Vector3.INF, {cooldown = 0.2})
			_search()
		elif op == "list":
			say("Listed. You will get the Dots when it sells.", UIStyle.ACCENT)
			GameAudio.play("fellowship.coins", Vector3.INF, {cooldown = 0.2})
			_sell_place = {}
			MarketClient.send("mine", {})
		elif op == "cancel":
			say("Taken down. It is back in your backpack.", UIStyle.ACCENT)
			MarketClient.send("mine", {})
		refresh())
	MarketClient.events.failed.connect(func(_op: String, text: String) -> void:
		_waiting = false
		say(text, UIStyle.BAD)
		GameAudio.play("ui.error", Vector3.INF, {cooldown = 0.3})
		refresh())
	_search()
	MarketClient.send("mine", {})


func _rail_tip() -> String:
	return "Listings are shared by every server. Soulbound and infused things can't be sold."


func _refresh_top() -> void:
	_title.text = "THE MARKET"
	_subtitle.text = "Buy and sell with every player"
	DotsCounter.set_amount(_mine, Account.dots())


func _render(id: String) -> void:
	_tooltip.hide()
	match id:
		"browse": _browse()
		"sell": _sell()
		"listings": _listings()


func _search() -> void:
	MarketClient.send("search", {query = query, category = kind, sort = sort, page = search_page})


# --- Browse -----------------------------------------------------------------------------------

func _browse() -> void:
	var color: Color = cat("browse").color
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	_content.add_child(bar)
	_search_field = LineEdit.new()
	_search_field.placeholder_text = "Search by name"
	_search_field.text = query
	_search_field.custom_minimum_size = Vector2(380, 44)
	_search_field.clear_button_enabled = true
	FellowshipUI.bind_typing(_search_field)
	_search_field.text_submitted.connect(func(t: String) -> void:
		query = t.strip_edges()
		search_page = 0
		_search())
	bar.add_child(_search_field)
	bar.add_child(_button("Search", func() -> void:
		query = _search_field.text.strip_edges()
		search_page = 0
		_search(), "primary"))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	for s: Array in [["price", "Cheapest"], ["newest", "Newest"]]:
		var b := _chip(s[1], sort == s[0], color)
		b.pressed.connect(func() -> void:
			sort = s[0]
			search_page = 0
			_search()
			refresh())
		bar.add_child(b)
	var kinds := HBoxContainer.new()
	kinds.add_theme_constant_override("separation", 8)
	_content.add_child(kinds)
	for k: Array in KINDS:
		var b := _chip(k[1], kind == k[0], color)
		b.pressed.connect(func() -> void:
			kind = k[0]
			search_page = 0
			_search()
			refresh())
		kinds.add_child(b)
	var found: Dictionary = MarketClient.last_search
	var listings: Array = found.get("listings", [])
	if listings.is_empty():
		_content.add_child(_line("Nothing for sale here yet. Try another search, or be the first to sell." if not found.is_empty() else "Looking..."))
		return
	var me := int(Account.data.get("account", {}).get("id", 0))
	for l: Dictionary in listings:
		_content.add_child(_listing_row(l, me, color))
	var total := int(found.get("total", listings.size()))
	var pages := maxi(1, ceili(total / 30.0))
	if pages > 1:
		var nav := HBoxContainer.new()
		nav.add_theme_constant_override("separation", 10)
		nav.alignment = BoxContainer.ALIGNMENT_CENTER
		_content.add_child(nav)
		var back := _button("Back", func() -> void:
			search_page = maxi(0, search_page - 1)
			_search(), "stone", search_page > 0)
		nav.add_child(back)
		nav.add_child(UIStyle.label("Page %d of %d" % [search_page + 1, pages], 17, UIStyle.TEXT_DIM))
		nav.add_child(_button("Next", func() -> void:
			search_page += 1
			_search(), "stone", search_page + 1 < pages))


func _item_of(l: Dictionary) -> Item:
	var d: Dictionary = l.get("item", {})
	var id := str(d.get("id", ""))
	if not Items.exists(id): return null
	var item := Items.make(id)
	item.count = maxi(1, int(d.get("count", 1)))
	return item


func _listing_row(l: Dictionary, me: int, color: Color) -> Control:
	var item := _item_of(l)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIStyle.framed(12))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	row.add_child(_slot(item))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	var name := item.item_name if item else str(l.get("item", {}).get("id", "?"))
	var count := int(l.get("item", {}).get("count", 1))
	column.add_child(UIStyle.heading(("%s%s" % [name, "  x%d" % count if count > 1 else ""]).to_upper(), 24, UIStyle.TEXT))
	var info := HBoxContainer.new()
	info.add_theme_constant_override("separation", 10)
	column.add_child(info)
	info.add_child(_tag(str(l.get("category", "other")).to_upper(), color))
	info.add_child(UIStyle.label(HouseScreen._ago(float(l.get("created", 0.0))), 15, UIStyle.TEXT_DIM))
	var price := VBoxContainer.new()
	price.add_theme_constant_override("separation", 0)
	price.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(price)
	price.add_child(DotsCounter.amount(int(l.get("price", 0)), 26))
	if count > 1: price.add_child(UIStyle.label("%s each" % Dots.format(roundi(float(l.get("price", 0)) / count)), 14, UIStyle.TEXT_DIM))
	var mine := int(l.get("seller", 0)) == me
	var afford := Account.dots() >= int(l.get("price", 0))
	var b := _button("Yours" if mine else "Buy", func() -> void: _confirm_buy(l, name, count), "primary",
			not mine and afford and not _waiting, "You don't have enough Dots." if not afford else "")
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(b)
	return box


func _confirm_buy(l: Dictionary, name: String, count: int) -> void:
	_confirm("Buy %s%s?" % [name, " x%d" % count if count > 1 else ""], "For %s Dots. It goes into your backpack." % Dots.format(int(l.get("price", 0))),
			func() -> void:
				_waiting = true
				MarketClient.send("buy", {listing_id = int(l.get("id", 0)), price = int(l.get("price", 0))}))


func _slot(item: Item) -> ItemSlot:
	var slot := ItemSlot.new()
	slot.set_item(item)
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slot.hovered.connect(func(_s: ItemSlot, it: Item) -> void: if it: _tooltip.show_item(it))
	slot.unhovered.connect(_tooltip.hide)
	return slot


# --- Sell -------------------------------------------------------------------------------------

func _sell() -> void:
	var color: Color = cat("sell").color
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	_content.add_child(row)
	# What you carry.
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	left.add_child(_section("WHAT YOU CARRY", color))
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	left.add_child(grid)
	var places: Array = []
	if stats:
		for i in stats.backpack.size(): places.append({kind = "pack", key = i})
		for i in stats.quick.size(): places.append({kind = "quick", key = i})
	for place: Dictionary in places:
		var item: Item = stats.item_at(place)
		var slot := _slot(item)
		var why := refusal(item) if item else ""
		if item and why != "": slot.modulate = Color(1, 1, 1, 0.35)
		if place == _sell_place: slot.modulate = Color(1.3, 1.35, 1.1)
		if item:
			slot.tooltip_text = why
			slot.gui_input.connect(func(event: InputEvent) -> void:
				if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
					if why != "":
						say(why, UIStyle.BAD)
						return
					GameAudio.play("ui.click", Vector3.INF, {cooldown = 0.05})
					_sell_place = place
					_sell_count = item.count
					_sell_price = MarketClient.suggested_price(item.id, item.count)
					refresh())
		grid.add_child(slot)
	if places.is_empty(): left.add_child(_line("Your backpack is empty."))
	# The chosen item.
	var right := PanelContainer.new()
	right.add_theme_stylebox_override("panel", UIStyle.framed(20))
	right.custom_minimum_size.x = 420
	row.add_child(right)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	right.add_child(column)
	var item: Item = stats.item_at(_sell_place) if stats and not _sell_place.is_empty() else null
	if item == null or refusal(item) != "":
		_sell_place = {}
		column.add_child(UIStyle.heading("PICK SOMETHING", 28, color))
		column.add_child(_line("Click an item on the left to sell it. Faded ones can't be sold here."))
		return
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	column.add_child(top)
	top.add_child(_slot(item))
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(names)
	names.add_child(UIStyle.heading(item.item_name.to_upper(), 26, UIStyle.TEXT))
	names.add_child(UIStyle.label("You have %d" % item.count if item.count > 1 else "One of a kind in your bag", 15, UIStyle.TEXT_DIM))
	if item.count > 1:
		column.add_child(UIStyle.label("HOW MANY", 14, UIStyle.TEXT_DIM))
		var counts := HBoxContainer.new()
		counts.add_theme_constant_override("separation", 8)
		column.add_child(counts)
		var picks: Array[int] = [1]
		for n: int in [maxi(1, item.count / 2), item.count]:
			if not picks.has(n): picks.append(n)
		for n: int in picks:
			var b := _chip("%d" % n if n < item.count else "All %d" % n, _sell_count == n, color)
			b.pressed.connect(func() -> void:
				var each := float(_sell_price) / maxf(1.0, float(_sell_count))
				_sell_count = n
				_sell_price = maxi(1, roundi(each * n))
				refresh())
			counts.add_child(b)
	column.add_child(UIStyle.label("PRICE FOR %s" % ("ALL %d" % _sell_count if _sell_count > 1 else "IT"), 14, UIStyle.TEXT_DIM))
	var price_row := HBoxContainer.new()
	price_row.add_theme_constant_override("separation", 10)
	column.add_child(price_row)
	_price_field = LineEdit.new()
	_price_field.text = str(_sell_price)
	_price_field.custom_minimum_size = Vector2(200, 46)
	FellowshipUI.bind_typing(_price_field)
	price_row.add_child(_price_field)
	for step: Array in [["-10%", 0.9], ["+10%", 1.1]]:
		price_row.add_child(_button(step[0], func() -> void:
			_sell_price = maxi(1, roundi(_sell_price * float(step[1])))
			refresh()))
	var lowest := _lowest_each(item.id)
	if lowest > 0: column.add_child(UIStyle.label("Cheapest in your last search: %s Dots each" % Dots.format(lowest), 15, color))
	var take := HBoxContainer.new()
	take.add_theme_constant_override("separation", 8)
	column.add_child(take)
	take.add_child(UIStyle.label("You get", 17, UIStyle.TEXT_DIM))
	var gets := DotsCounter.amount(0, 22)
	take.add_child(gets)
	var fee_note := UIStyle.label("", 15, UIStyle.TEXT_DIM)
	take.add_child(fee_note)
	var show_take := func() -> void:
		var fee := ceili(_sell_price * FEE)
		DotsCounter.set_amount(gets, maxi(0, _sell_price - fee))
		fee_note.text = "after the %s fee" % Dots.format(fee)
	show_take.call()
	_price_field.text_changed.connect(func(t: String) -> void:
		_sell_price = clampi(int(t.strip_edges().replace(",", "")), 0, 10000000)
		show_take.call())
	var go := _button("List it for sale", func() -> void:
		if _sell_price <= 0:
			say("Set a price first.", UIStyle.BAD)
			return
		_waiting = true
		MarketClient.send("list", {place = _sell_place, count = _sell_count, price = _sell_price})
		refresh(), "primary", not _waiting)
	go.custom_minimum_size.y = 50
	column.add_child(go)


## The lowest price each for `id` among the last search's listings (0: none).
func _lowest_each(id: String) -> int:
	var best := 0
	for l: Dictionary in MarketClient.last_search.get("listings", []):
		if str(l.get("item", {}).get("id", "")) != id: continue
		var each := roundi(float(l.get("price", 0)) / maxf(1.0, float(l.get("item", {}).get("count", 1))))
		if best == 0 or each < best: best = each
	return best


# --- My listings ------------------------------------------------------------------------------

func _listings() -> void:
	var color: Color = cat("listings").color
	var mine: Dictionary = MarketClient.mine
	var open: Array = mine.get("open", [])
	_content.add_child(_section("FOR SALE  (%d of 20)" % open.size(), color))
	if open.is_empty(): _content.add_child(_line("Nothing listed. Sell something from the Sell page."))
	for l: Dictionary in open:
		var item := _item_of(l)
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", UIStyle.framed(12))
		_content.add_child(box)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		box.add_child(row)
		row.add_child(_slot(item))
		var name := UIStyle.heading(("%s  x%d" % [item.item_name if item else "?", int(l.get("item", {}).get("count", 1))]).to_upper(), 24, UIStyle.TEXT)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(name)
		var price := DotsCounter.amount(int(l.get("price", 0)), 24)
		price.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(price)
		var b := _button("Take down", func() -> void:
			_waiting = true
			MarketClient.send("cancel", {listing_id = int(l.get("id", 0))}), "stone", not _waiting)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
	var history: Array = mine.get("history", [])
	_content.add_child(_section("LATELY", color))
	if history.is_empty(): _content.add_child(_line("No sales yet."))
	var me := int(Account.data.get("account", {}).get("id", 0))
	for l: Dictionary in history:
		var item := _item_of(l)
		var sold := int(l.get("seller", 0)) == me
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 12)
		_content.add_child(line)
		var when := UIStyle.label(HouseScreen._ago(float(l.get("closed", 0.0))), 15, UIStyle.TEXT_DIM)
		when.custom_minimum_size.x = 110
		line.add_child(when)
		line.add_child(UIStyle.label("%s %s x%d for" % ["Sold" if sold else "Bought", item.item_name if item else "?", int(l.get("item", {}).get("count", 1))], 17, UIStyle.TEXT))
		line.add_child(DotsCounter.amount(int(l.get("price", 0)) - (ceili(int(l.get("price", 0)) * FEE) if sold else 0), 18))
