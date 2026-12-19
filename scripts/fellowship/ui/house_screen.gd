class_name HouseScreen
extends GameScreen
## The fellowship house's management screen (the House Bench), full screen.
## A rail of simple categories, each with its own colour: Home (the house,
## the treasury, what is ready and what is at work), Shop (buy things; they
## appear in the house with a green marker), Upgrades (the house tier and
## every construction's level), Planner (each floor from above; drag things
## between spots), Research and Style (colours). Everything is bought whole:
## all the Dots and every material at once, never started early. The "?" in
## the corner explains each page. Rebuilds wait for the next frame, never
## inside a button's own signal.

const CATS := [
	{id = "home", name = "Home", color = UIStyle.FELLOWSHIP},
	{id = "shop", name = "Shop", color = Color("ffb35c")},
	{id = "upgrades", name = "Upgrades", color = Color("6cc8ff")},
	{id = "planner", name = "Planner", color = Color("5fe3c0")},
	{id = "research", name = "Research", color = Color("b48cff")},
	{id = "pets", name = "Pets", color = Color("8fe39a")},
	{id = "style", name = "Style", color = Color("ff8fc8")},
]
const SHOP_FILTERS := [["all", "Everything"], ["work", "Workshops"], ["storage", "Storage"], ["decor", "Decor"], ["outdoor", "Outdoor"]]
const THUMBS := "res://props/fellowship/thumbs/"
const CARD_W := 300.0
const CARD_H := 470.0


## Where a construction goes: its own place, or any spot indoors or outdoors.
static func _where(def: Dictionary) -> String:
	match str(def.get("size", "")):
		"bench": return "BENCH"
		"vault": return "VAULT ROOM"
		"wall": return "ROUND THE PLOT"
		"yard": return "OWN YARD"
	return "OUTDOORS" if str(def.get("area", "inside")) == "yard" else "INDOORS"

var house: FellowshipHouse
var shop_filter := "all"
var style_part := "wall"
var _treasury := DotsCounter.amount(0, 22)
var _mine := DotsCounter.amount(0, 22)
var _pips := FellowshipTab.TierPips.new(1)
var _planner: HousePlanner
var _planner_floor := "ground"
var _planner_pick := ""
var _tick := 0.0
var _last_ready := ""


static func open(host: Node, p_stats: PlayerStats, anchor: Node3D, p_house: FellowshipHouse = null) -> HouseScreen:
	for old: Node in host.get_tree().get_nodes_in_group("house_screen"): old.queue_free()
	var s := HouseScreen.new()
	s.stats = p_stats
	s._anchor = anchor
	s.house = p_house
	GameScreen.mount(host, s, 30)
	return s


## Loaded once and kept: a texture drawn from _draw must outlive the frame.
static var _thumbs := {}


static func thumb(id: String, lvl := 1) -> Texture2D:
	var key := "%s_%d" % [id, lvl]
	if _thumbs.has(key): return _thumbs[key]
	var tex: Texture2D = null
	for l in range(clampi(lvl, 1, 5), 0, -1):
		var path := THUMBS + "%s_%d.png" % [id, l]
		if ResourceLoader.exists(path):
			tex = load(path)
			break
	_thumbs[key] = tex
	return tex


static func house_picture(tier: int) -> Texture2D:
	var key := "house_t%d" % clampi(tier, 1, 5)
	if not _thumbs.has(key):
		_thumbs[key] = load(THUMBS + key + ".png") if ResourceLoader.exists(THUMBS + key + ".png") else null
	return _thumbs[key]


## "Ground floor, spot 3", "The yard, spot 2".
static func slot_name(slot_id: String) -> String:
	if slot_id == "bench": return "The House Bench"
	if slot_id == "vault": return "The vault room"
	if slot_id == "pet_yard": return "The Pet Yard"
	if slot_id == "wall": return "Round the plot"
	var n := slot_id.substr(1)
	match slot_id[0]:
		"i": return "Ground floor, spot %s" % n
		"u": return "Upper floor, spot %s" % n
		"y": return "The yard, spot %s" % n
	return slot_id


## What a construction level gives, in plain words.
static func perks(level: Dictionary) -> String:
	var out: Array[String] = []
	if level.has("capacity"): out.append("holds %d" % int(level.capacity))
	if level.has("queue"): out.append("%d at a time" % int(level.queue))
	if level.has("speed") and float(level.speed) < 1.0: out.append("%d%% faster" % roundi((1.0 - float(level.speed)) * 100.0))
	if level.has("grade"): out.append("essences up to grade %d" % int(level.grade))
	if level.has("research"): out.append("studies up to tier %d" % int(level.research))
	if level.has("pets"): out.append("room for %d pets" % int(level.pets))
	if level.has("research_speed"): out.append("research %d%% faster" % roundi(float(level.research_speed) * 100.0))
	if out.is_empty(): return ""
	var text := ", ".join(out)
	return text.left(1).to_upper() + text.substr(1)


## A demo stack where projects need only Dots (account config).
static func free_materials() -> bool:
	return bool(FellowshipClient.view.get("free_materials", false))


## A cost as it is charged: without materials on a free-materials stack.
static func charged(cost: Dictionary) -> Dictionary:
	if not free_materials(): return cost
	return {dots = int(cost.get("dots", 0)), items = {}}


func _init() -> void:
	cats = CATS
	page = "home"
	emblem_icon = "home"
	fellowship = true


func _ready() -> void:
	add_to_group("house_screen")
	add_money("TREASURY", _treasury)
	add_money("YOUR DOTS", _mine)
	super._ready()
	_subtitle_row.add_child(_pips)
	FellowshipClient.events.changed.connect(refresh)
	FellowshipClient.events.failed.connect(_on_failed)
	FellowshipClient.events.fx.connect(_on_fx)


func _help(id: String) -> Array:
	var key := AppSettings.binding_text("interact")
	match id:
		"home": return [
			"Your fellowship's house. [b]Ready[/b] is what is finished, [b]At work[/b] what is being built or crafted.",
			"Put Dots in the [b]treasury[/b]: officers and the leader buy for the house with them.",
			"Hold [b]%s[/b] on anything in the house to pick it up and carry it." % key]
		"shop": return [
			"Everything is [b]bought whole[/b]: all the Dots and every material at once.",
			"Dots come from the [b]treasury[/b] or your own. Materials come from your bags.",
			"New things stand in a free spot with a [b]green marker[/b]. Move them in the Planner.",
			"Officers and the leader buy."]
		"upgrades": return [
			"A higher [b]house tier[/b] gives more spots, more chests and higher workshop levels.",
			"Upgrades are [b]bought whole[/b], then built over the time shown.",
			"A workshop can't go above the level the house tier allows."]
		"planner": return [
			"Every floor seen from above. [b]Drag[/b] a piece onto another spot to move it. If something stands there, they swap.",
			"Click a piece to see it, name a chest or take it down.",
			"In the house, hold [b]%s[/b] on a piece to carry it yourself." % key]
		"research": return [
			"Studies at the [b]Arcane Research Desk[/b] make the whole house better.",
			"One study at a time, bought whole. Higher studies need a better desk."]
		"pets": return [
			"The [b]Pet Yard[/b] is where the fellowship's pets live while their owners are away.",
			"Add-ons are bought whole and stand in the yard at once.",
			"The [b]Hatching Station[/b] hatches Pet Eggs and opens your pets. Training posts come with the yard's level.",
			"New pets come from Pet Eggs, sold at the Pet Store in the Pet Yard."]
		"style": return [
			"Colours are bought once from the [b]treasury[/b] and kept for good.",
			"Switching between colours you own is free."]
	return []


func _should_close() -> bool:
	return not FellowshipClient.member()


func _process(delta: float) -> void:
	super._process(delta)
	_tick -= delta
	if _tick > 0.0: return
	_tick = 0.5
	var ready := _ready_signature()
	if ready != _last_ready:
		_last_ready = ready
		refresh()


func _ready_signature() -> String:
	var states: Array = []
	for e: Array in FellowshipClient.projects(): states.append([e[0], FellowshipClient.project_state(e[1])])
	for j: Dictionary in _my_jobs(): states.append([j.get("id"), float(j.get("ends", 0.0)) <= FellowshipClient.now()])
	if is_instance_valid(house): states.append(house.wire.get("pets", []))
	return JSON.stringify(states)


func _is_wide(id: String) -> bool:
	return id == "planner"


func _refresh_top() -> void:
	var tier := FellowshipClient.tier()
	_title.text = "[%s]" % FellowshipClient.name()
	_subtitle.text = str(FellowshipCatalog.tier(tier).get("name", ""))
	_pips.tier = tier
	_pips.queue_redraw()
	DotsCounter.set_amount(_treasury, int(FellowshipClient.view.get("treasury", 0)))
	DotsCounter.set_amount(_mine, Account.dots())


func _render(id: String) -> void:
	match id:
		"home": _home()
		"shop": _shop()
		"upgrades": _upgrades()
		"planner": _planner_page()
		"research": _research()
		"pets": _pets()
		"style": _style()


func _on_failed(_op: String, text: String) -> void:
	say(text, UIStyle.BAD)
	GameAudio.play("ui.error", Vector3.INF, {cooldown = 0.3})


func _on_fx(ev: Array) -> void:
	if ev.is_empty(): return
	match str(ev[0]):
		"bought":
			var kind := str(ev[1]) if ev.size() > 1 else ""
			var slot_id := str(ev[2]) if ev.size() > 2 else ""
			var done := bool(ev[3]) if ev.size() > 3 else false
			if kind == "build":
				var c := str(FellowshipClient.data().get("slots", {}).get(slot_id, {}).get("c", ""))
				var title := str(FellowshipCatalog.construction(c).get("name", "It"))
				say("%s %s. Look for the green marker: %s." % [title, "is in place" if done else "is being built", slot_name(slot_id).to_lower()], UIStyle.ACCENT)
			elif kind == "tier":
				if done:
					say("The house is now the %s." % FellowshipCatalog.tier(FellowshipClient.tier()).get("name", "next tier"), UIStyle.FELLOWSHIP)
					GameAudio.play("fellowship.tier_up", Vector3.INF, {cooldown = 0.3})
					FellowshipCelebration.play(get_tree().root, str(FellowshipCatalog.tier(FellowshipClient.tier()).get("name", "")).to_upper(), "[%s] has a bigger house." % FellowshipClient.name())
					return
				say("The house upgrade has begun.", UIStyle.FELLOWSHIP)
			elif kind == "research":
				say("The study has begun.", UIStyle.FELLOWSHIP)
			else:
				say("The upgrade has begun.", UIStyle.FELLOWSHIP)
			GameAudio.play("fellowship.build_start", Vector3.INF, {cooldown = 0.3})
		"pet_addon":
			var def: Dictionary = FellowshipCatalog.data().get("pet_addons", {}).get(str(ev[1]) if ev.size() > 1 else "", {})
			say("%s now stands in the Pet Yard." % def.get("name", "It"), UIStyle.ACCENT)
			GameAudio.play("fellowship.build_start", Vector3.INF, {cooldown = 0.3})
		"claim":
			var finished: Array = FellowshipClient.data().get("completed", [])
			var tier_up := not finished.is_empty() and str((finished[-1] as Dictionary).get("kind", "")) == "tier"
			GameAudio.play("fellowship.tier_up" if tier_up else "fellowship.claim", Vector3.INF, {cooldown = 0.3})
			if not finished.is_empty():
				var last: Dictionary = finished[-1]
				FellowshipCelebration.play(get_tree().root, FellowshipUI.project_title(str(last.get("slot", "")), last).to_upper(), "[%s] built it together." % FellowshipClient.name())


func _badge(id: String) -> int:
	match id:
		"home":
			var n := 0
			for e: Array in FellowshipClient.projects():
				if FellowshipClient.project_state(e[1]) == "ready": n += 1
			for j: Dictionary in _my_jobs():
				if float(j.get("ends", 0.0)) <= FellowshipClient.now(): n += 1
			return n
	return 0


func _my_jobs() -> Array:
	var mine := int(FellowshipClient.me.get("account_id", -1))
	return (FellowshipClient.data().get("jobs", []) as Array).filter(func(j: Dictionary) -> bool: return int(j.get("account", 0)) == mine)


# --- Paying ------------------------------------------------------------------------------------

## Why `cost` can't be paid in full right now ("" when it can). Dots come
## from the treasury first, then your own.
func _cost_problem(cost: Dictionary) -> String:
	cost = charged(cost)
	if not FellowshipUI.can_afford(int(cost.get("dots", 0))): return "Not enough Dots"
	var carried := FellowshipUI.carried(stats)
	for id: String in cost.get("items", {}):
		if int(carried.get(id, 0)) < int(cost.items[id]): return "Missing materials"
	return ""


## A cost as chips: what you carry against what it needs, the Dots red
## when the treasury and you together can't pay them.
func _cost_chips(cost: Dictionary, font := 16) -> HFlowContainer:
	return FellowshipUI.cost_chips(charged(cost), FellowshipUI.carried(stats), font)


## "Ready at once" or "Builds in 5m".
static func build_time(seconds: float) -> String:
	return "Ready at once" if seconds <= 0.0 else "Builds in " + FellowshipCatalog.duration_text(seconds)


func _build_seconds(seconds: float) -> float:
	return seconds * (1.0 - FellowshipCatalog.research_effect(FellowshipClient.data(), "build_speed"))


## The sheet before paying: picture, what it is, the full cost, who pays,
## and a button that only works when everything is there.
func _pay_sheet(title: String, text: String, picture: Texture2D, cost: Dictionary, time_line: String, verb: String, go: Callable) -> void:
	cost = charged(cost)
	var sheet := _modal(title.to_upper(), 640)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	sheet.body.add_child(row)
	if picture:
		var pic := Thumb.new(picture, accent())
		pic.custom_minimum_size = Vector2(150, 130)
		row.add_child(pic)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 8)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(words)
	var l := UIStyle.label(text, 18, UIStyle.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 400
	words.add_child(l)
	if time_line != "": words.add_child(UIStyle.label(time_line, 16, FellowshipUI.BUILD_COLOR))
	sheet.body.add_child(UIStyle.label("COST", 14, UIStyle.TEXT_DIM))
	sheet.body.add_child(_cost_chips(cost, 18))
	var dots := int(cost.get("dots", 0))
	var bank := FellowshipUI.treasury()
	var payment := {pay = "treasury"} if dots <= bank else {pay = "split", max_own = dots - bank}
	var problem := UIStyle.label("", 16, UIStyle.BAD)
	problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	problem.custom_minimum_size.x = 580
	var ok := UIModal.button(verb, func() -> void: pass, 200)
	UIStyle.button_styles(ok, "fellowship")
	if dots > 0:
		if payment.pay == "treasury":
			sheet.body.add_child(UIStyle.label("Paid from the fellowship treasury.", 16, UIStyle.TEXT_DIM))
		else:
			# The treasury falls short: the rest from your own Dots, said plainly.
			var note := PanelContainer.new()
			note.add_theme_stylebox_override("panel", UIStyle.flat(Color(UIStyle.FELLOWSHIP, 0.14), Color.TRANSPARENT, 8, 14))
			var column := VBoxContainer.new()
			column.add_theme_constant_override("separation", 8)
			note.add_child(column)
			column.add_child(UIStyle.heading("NOT ENOUGH IN THE TREASURY", 22, UIStyle.FELLOWSHIP))
			var row2 := HBoxContainer.new()
			row2.add_theme_constant_override("separation", 10)
			column.add_child(row2)
			row2.add_child(UIStyle.label("The treasury pays %s. The remaining" % Dots.format(bank), 17, UIStyle.TEXT))
			row2.add_child(DotsCounter.amount(dots - bank, 22))
			row2.add_child(UIStyle.label("comes from your own Dots.", 17, UIStyle.TEXT))
			sheet.body.add_child(note)
	var carried := FellowshipUI.carried(stats)
	var missing: Array[String] = []
	for id: String in cost.get("items", {}):
		var short := int(cost.items[id]) - int(carried.get(id, 0))
		if short > 0: missing.append("%d %s" % [short, _item_name(id)])
	var why := ""
	if not FellowshipUI.can_afford(dots): why = "Not enough Dots: the treasury and you together have %s." % Dots.format(bank + Account.dots())
	if not missing.is_empty(): why = (why + " " if why != "" else "") + "You still need %s in your bags." % ", ".join(missing)
	problem.text = why
	problem.visible = why != ""
	ok.disabled = why != "" or not Net.is_client()
	if payment.pay == "split" and why == "": ok.text = "Pay with my Dots too"
	sheet.body.add_child(problem)
	ok.pressed.connect(func() -> void:
		if ok.disabled: return
		ok.disabled = true
		sheet.close()
		go.call(payment)
		GameAudio.play("ui.purchase", Vector3.INF, {cooldown = 0.3}))
	sheet.buttons([UIModal.button("Cancel", sheet.close), ok])
	add_child(sheet)


func _buy(kind: String, target: Variant, slot_id := "") -> void:
	var d := FellowshipClient.data()
	if kind == "build": slot_id = FellowshipCatalog.free_slot(d, str(target))
	var cost := FellowshipCatalog.project_cost(d, kind, target, slot_id)
	var title := ""
	var text := ""
	var picture: Texture2D
	var seconds := 0.0
	var verb := "Buy"
	match kind:
		"build":
			var def := FellowshipCatalog.construction(str(target))
			title = str(def.get("name", target))
			text = "It goes to %s. Move it any time in the Planner." % slot_name(slot_id).to_lower()
			picture = thumb(str(target))
			seconds = _build_seconds(float(FellowshipCatalog.level(str(target), 1).get("time", 0)))
		"upgrade":
			var here: Dictionary = d.get("slots", {}).get(slot_id, {})
			var c := str(here.get("c", ""))
			var next := FellowshipCatalog.level(c, int(here.get("lvl", 0)) + 1)
			title = "%s to level %d" % [FellowshipCatalog.construction(c).get("name", c), int(here.get("lvl", 0)) + 1]
			text = perks(next) if perks(next) != "" else "Finer and faster."
			picture = thumb(c, int(here.get("lvl", 0)) + 1)
			seconds = _build_seconds(float(next.get("time", 0)))
			verb = "Upgrade"
		"tier":
			var t := FellowshipCatalog.tier(int(target))
			title = "Upgrade the house"
			text = "To tier %d, the %s." % [int(target), t.get("name", "")]
			picture = house_picture(int(target))
			seconds = _build_seconds(float(t.get("time", 0)))
			verb = "Upgrade"
		"research":
			var r: Dictionary = FellowshipCatalog.research_defs().get(str(target), {})
			var have := int(d.get("research", {}).get(str(target), 0))
			title = "%s %s" % [r.get("name", target), FellowshipUI.roman(have + 1)]
			text = str(r.get("blurb", ""))
			var levels: Array = r.get("levels", [])
			seconds = float(levels[have].get("time", 0)) if have < levels.size() else 0.0
			verb = "Study"
	var time_line := build_time(seconds) if kind != "research" else "Takes " + FellowshipCatalog.duration_text(seconds)
	_pay_sheet(title, text, picture, cost, time_line, verb, func(payment: Dictionary) -> void:
		_send("buy", {kind = kind, target = target, slot = slot_id}.merged(payment)))


## An old project that was started before buying whole: pay what is left.
func _pay_rest(key: String, project: Dictionary) -> void:
	var left := _still_needed(project)
	_pay_sheet("Finish paying", FellowshipUI.project_title(key, project), null, left, "", "Pay", func(payment: Dictionary) -> void:
		_send("fund", {project = key, dots = int(left.get("dots", 0)), items = left.get("items", {})}.merged(payment)))


static func _still_needed(project: Dictionary) -> Dictionary:
	var needs: Dictionary = project.get("needs", {})
	var paid: Dictionary = project.get("paid", {})
	var items := {}
	for id: String in needs.get("items", {}):
		var left := int(needs.items[id]) - int(paid.get("items", {}).get(id, 0))
		if left > 0: items[id] = left
	return {dots = maxi(0, int(needs.get("dots", 0)) - int(paid.get("dots", 0))), items = items}


static func _item_name(id: String) -> String:
	var item := Items.make(id) if Items.exists(id) else null
	return item.item_name if item else id


func _send(op: String, args: Dictionary) -> void:
	_send_op(op, args)


## Rebuilt only when this changes: the fellowship, your Dots and bags, the
## page's own choices, and what has become ready since.
func _signature() -> String:
	return JSON.stringify([FellowshipClient.view.get("id"), FellowshipClient.name(), FellowshipClient.data(),
			FellowshipClient.view.get("treasury", 0), FellowshipClient.view.get("permissions", {}), FellowshipClient.my_rank(),
			FellowshipClient.view.get("chests", []), free_materials(), Net.is_client(), Account.dots(), FellowshipUI.carried(stats), page, shop_filter, style_part,
			_planner_floor, _planner_pick, _ready_signature()])


## A project's bar with Claim (or, for an old unpaid one, Pay / Cancel).
func _project_row(key: String, project: Dictionary, title := "") -> ProjectRow:
	var row := ProjectRow.new(key, project)
	if title != "": row._title.text = title
	match FellowshipClient.project_state(project):
		"funding":
			row.actions.add_child(_button("Pay the rest", func() -> void: _pay_rest(key, project), "primary", FellowshipClient.can("build"), "Only officers and the leader buy."))
			row.actions.add_child(_button("Cancel", func() -> void: _confirm("Cancel this?", "What was paid goes back: Dots to the treasury, materials to a chest.",
					func() -> void: _send("cancel", {project = key})), "red", FellowshipClient.can("build"), "Only officers and the leader cancel."))
		"ready":
			row.actions.add_child(_button("Claim", func() -> void: _send("claim", {project = key}), "primary"))
	return row


# --- Home -------------------------------------------------------------------------------------

func _home() -> void:
	var d := FellowshipClient.data()
	var tier := FellowshipClient.tier()
	# The house.
	var hero := _card(cat("home").color)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	hero.add_child(row)
	var pic := TextureRect.new()
	pic.texture = house_picture(tier)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(300, 210)
	row.add_child(pic)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 14)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(info)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 16)
	info.add_child(name_row)
	name_row.add_child(UIStyle.heading(str(FellowshipCatalog.tier(tier).get("name", "")).to_upper(), 36, UIStyle.TEXT))
	name_row.add_child(FellowshipTab.TierPips.new(tier))
	var facts := HFlowContainer.new()
	facts.add_theme_constant_override("h_separation", 10)
	facts.add_theme_constant_override("v_separation", 10)
	info.add_child(facts)
	var open := FellowshipCatalog.slots_at(tier).filter(func(s: String) -> bool: return FellowshipCatalog.is_spot(s))
	var used := 0
	for s: String in open:
		if d.get("slots", {}).has(s): used += 1
	facts.add_child(_fact("SPOTS USED", "%d / %d" % [used, open.size()]))
	facts.add_child(_fact("CHESTS", "%d / %d" % [FellowshipClient.count_built("chest") + FellowshipClient.count_built("potion_cabinet") + FellowshipClient.count_built("vault"), int(FellowshipCatalog.tier(tier).get("chests", 2))]))
	facts.add_child(_fact("WORKSHOPS UP TO", "Level %d" % int(FellowshipCatalog.tier(tier).get("max_level", 1))))
	var tp: Variant = d.get("tier_project")
	if tp is Dictionary:
		info.add_child(_project_row("tier", tp, "Upgrading to tier %d" % int(tp.get("to_level", 0))))
	elif tier < FellowshipCatalog.max_tier():
		var go := _button("See the next tier", func() -> void: show_page("upgrades"), "primary")
		go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		info.add_child(go)
	# The treasury.
	var bank := _card(Color("f2cf63"))
	var bank_row := HBoxContainer.new()
	bank_row.add_theme_constant_override("separation", 20)
	bank.add_child(bank_row)
	var amount := VBoxContainer.new()
	amount.add_theme_constant_override("separation", 0)
	amount.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bank_row.add_child(amount)
	amount.add_child(UIStyle.label("TREASURY", 14, Color("f2cf63")))
	amount.add_child(DotsCounter.amount(int(FellowshipClient.view.get("treasury", 0)), 38))
	var put := _button("Put Dots in", func() -> void: DotsAmountDialog.ask(self, "Put Dots in", "From your own Dots into the fellowship's treasury.",
			Account.dots(), func(n: int) -> void:
				_send("deposit", {dots = n})
				GameAudio.play("fellowship.coins", Vector3.INF, {cooldown = 0.2})), "primary")
	put.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bank_row.add_child(put)
	var take := _button("Take Dots out", func() -> void: DotsAmountDialog.ask(self, "Take Dots out", "From the treasury into your own Dots.",
			int(FellowshipClient.view.get("treasury", 0)), func(n: int) -> void: _send("withdraw", {dots = n})), "stone",
			FellowshipClient.can("bank_withdraw"), "Only officers and the leader take Dots out.")
	take.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bank_row.add_child(take)
	# Ready, then at work.
	var ready: Array = []
	var running: Array = []
	for e: Array in FellowshipClient.projects():
		if str(e[0]) == "tier": continue
		if FellowshipClient.project_state(e[1]) == "ready": ready.append(e)
		else: running.append(e)
	var my_jobs := _my_jobs()
	var jobs_ready := my_jobs.filter(func(j: Dictionary) -> bool: return float(j.get("ends", 0.0)) <= FellowshipClient.now())
	var jobs_running := my_jobs.filter(func(j: Dictionary) -> bool: return float(j.get("ends", 0.0)) > FellowshipClient.now())
	if not ready.is_empty() or not jobs_ready.is_empty():
		_content.add_child(_section("READY", FellowshipUI.READY_COLOR))
		var flow := _flow()
		for e: Array in ready:
			flow.add_child(_ready_tile(FellowshipUI.project_title(str(e[0]), e[1]), str(e[0]), func() -> void: _send("claim", {project = str(e[0])}), "Claim"))
		for j: Dictionary in jobs_ready:
			var r: Dictionary = FellowshipCatalog.recipes().get(str(j.get("recipe", "")), {})
			flow.add_child(_ready_tile(FacilityPanel._output_name(r), str(j.get("slot", "")), func() -> void: _send("collect", {job = int(j.get("id", 0))}), "Collect"))
	if not running.is_empty() or not jobs_running.is_empty():
		_content.add_child(_section("AT WORK", FellowshipUI.BUILD_COLOR))
		for e: Array in running:
			_content.add_child(_project_row(str(e[0]), e[1]))
		for j: Dictionary in jobs_running:
			var r: Dictionary = FellowshipCatalog.recipes().get(str(j.get("recipe", "")), {})
			var rowj := ProjectRow.new("", {started = float(j.get("started", 0.0)), ends = float(j.get("ends", 0.0)), needs = {}, paid = {}})
			rowj._title.text = FacilityPanel._output_name(r)
			_content.add_child(rowj)
	if ready.is_empty() and running.is_empty() and my_jobs.is_empty():
		_content.add_child(_section("WHAT NEXT", UIStyle.TEXT_DIM))
		var hint := _flow()
		hint.add_child(_hint_tile("Shop", "Buy a workshop, a chest or something nice for the rooms.", func() -> void: show_page("shop")))
		hint.add_child(_hint_tile("Upgrades", "Grow the house for more rooms and better workshops.", func() -> void: show_page("upgrades")))
		hint.add_child(_hint_tile("Planner", "Move things around, floor by floor.", func() -> void: show_page("planner")))


func _fact(title: String, value: String) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIStyle.flat(Color(1, 1, 1, 0.05), Color.TRANSPARENT, 6, 12))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", -2)
	box.add_child(column)
	column.add_child(UIStyle.label(title, 13, UIStyle.TEXT_DIM))
	column.add_child(UIStyle.heading(value, 26, UIStyle.TEXT))
	return box


func _ready_tile(title: String, slot_id: String, action: Callable, verb: String) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIStyle.flat(Color(FellowshipUI.READY_COLOR, 0.12), Color.TRANSPARENT, 8, 16))
	box.custom_minimum_size.x = 320
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(words)
	var l := UIStyle.label(title, 19, UIStyle.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(l)
	if slot_id != "" and slot_id != "tier" and slot_id != "research":
		words.add_child(UIStyle.label(slot_name(slot_id), 15, UIStyle.TEXT_DIM))
	var b := _button(verb, action, "primary")
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(b)
	return box


func _hint_tile(title: String, text: String, action: Callable) -> Control:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(300, 110)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var c := cat(title.to_lower())
	b.pressed.connect(action)
	b.draw.connect(func() -> void:
		var hover := b.is_hovered()
		b.draw_style_box(UIStyle.flat(Color(c.color, 0.16 if hover else 0.08), Color.TRANSPARENT, 8, 0), Rect2(Vector2.ZERO, b.size))
		b.draw_rect(Rect2(0, 0, 4, b.size.y), c.color)
		b.draw_string(UIStyle.heading_font(), Vector2(18, 38), title.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, c.color)
		b.draw_multiline_string(UIStyle.font(), Vector2(18, 66), text, HORIZONTAL_ALIGNMENT_LEFT, b.size.x - 30, 16, 2, UIStyle.TEXT_DIM))
	b.mouse_entered.connect(b.queue_redraw)
	b.mouse_exited.connect(b.queue_redraw)
	return b


# --- Shop -------------------------------------------------------------------------------------

func _shop() -> void:
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	_content.add_child(chips)
	for f: Array in SHOP_FILTERS:
		var b := _chip(f[1], shop_filter == f[0], cat("shop").color)
		b.pressed.connect(func() -> void:
			shop_filter = f[0]
			_dirty = true)
		chips.add_child(b)
	var ids: Array = FellowshipCatalog.constructions().keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		var ta := int(FellowshipCatalog.construction(a).get("tier", 1))
		var tb := int(FellowshipCatalog.construction(b).get("tier", 1))
		return ta < tb if ta != tb else int(FellowshipCatalog.level(a, 1).get("cost", {}).get("dots", 0)) < int(FellowshipCatalog.level(b, 1).get("cost", {}).get("dots", 0)))
	# Grouped by the house tier each needs, a divider in the tier's colour over each.
	var flow: HFlowContainer = null
	var shown_tier := 0
	var shown := 0
	for id: String in ids:
		var def := FellowshipCatalog.construction(id)
		if def.get("fixed", false) or str(def.get("kind", "")) == "pet_yard" or not _in_filter(def): continue
		var t := int(def.get("tier", 1))
		if t != shown_tier:
			shown_tier = t
			_content.add_child(_tier_divider(t, "TIER", "Your house" if t == FellowshipClient.tier() else "Upgrade the house first" if t > FellowshipClient.tier() else ""))
			flow = _flow()
		flow.add_child(_shop_card(id, def))
		shown += 1
	if shown == 0: _content.add_child(_line("Nothing here."))


func _in_filter(def: Dictionary) -> bool:
	var kind := str(def.get("kind", ""))
	var outdoor := str(def.get("area", "inside")) == "yard"
	match shop_filter:
		"work": return kind in ["crafter", "soulforge", "research"] and (not outdoor or kind == "soulforge")
		"storage": return kind == "storage"
		"decor": return kind in ["decor", "display"] and not outdoor
		"outdoor": return outdoor
	return true


## Why construction `id` can't be bought at all now ("" when it can).
func _shop_block(id: String, def: Dictionary) -> String:
	var tier := FellowshipClient.tier()
	if int(def.get("tier", 1)) > tier: return "Needs house tier %d" % int(def.get("tier", 1))
	if FellowshipClient.count_built(id) >= FellowshipCatalog.max_count(id, tier):
		return "Your house has all it can hold"
	if FellowshipCatalog.free_slot(FellowshipClient.data(), id) == "":
		return "No free spot %s" % ("in the yard" if str(def.get("area", "inside")) == "yard" else "indoors")
	if not FellowshipClient.can("build"): return "Officers and the leader buy"
	return ""


## A card of fixed size so the grid lines up: picture, name and place, what
## it is, then the cost and the button at the foot.
func _shop_card(id: String, def: Dictionary) -> Control:
	var color: Color = cat("shop").color
	var block := _shop_block(id, def)
	var level := FellowshipCatalog.level(id, 1)
	var column := _fixed_card(Vector2(CARD_W, CARD_H))
	var pic := Thumb.new(thumb(id), color)
	pic.custom_minimum_size = Vector2(0, 150)
	pic.dim = int(def.get("tier", 1)) > FellowshipClient.tier()
	column.add_child(pic)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	column.add_child(top)
	var title := UIStyle.heading(str(def.get("name", id)).to_upper(), 24, UIStyle.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	top.add_child(title)
	top.add_child(_tag(_where(def), color))
	var blurb := UIStyle.label(str(def.get("blurb", _default_blurb(def))), 15, UIStyle.TEXT_DIM)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.max_lines_visible = 3
	column.add_child(blurb)
	var p := perks(level)
	if p != "": column.add_child(UIStyle.label(p, 15, color))
	var have := FellowshipClient.count_built(id)
	if have > 0: column.add_child(UIStyle.label("You have %d" % have, 15, UIStyle.TEXT_DIM))
	_spacer(column)
	column.add_child(_cost_chips(level.get("cost", {}), 16))
	_foot(column, build_time(_build_seconds(float(level.get("time", 0)))), block, "Buy", func() -> void: _buy("build", id), level.get("cost", {}))
	if block.begins_with("Needs"): column.get_parent().modulate.a = 0.7
	return column.get_parent()


## A framed card of a fixed size; returns its column.
func _fixed_card(min_size: Vector2) -> VBoxContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIStyle.framed(16))
	box.custom_minimum_size = min_size
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	box.add_child(column)
	return column


func _spacer(column: Control) -> void:
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(gap)


## A card's foot: how long it takes, and the button, or why not.
func _foot(column: Control, time_text: String, block: String, verb: String, action: Callable, cost: Dictionary) -> void:
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	column.add_child(foot)
	var problem := _cost_problem(cost) if block == "" else ""
	var left := UIStyle.label(problem if problem != "" else time_text, 15, UIStyle.BAD if problem != "" else FellowshipUI.BUILD_COLOR)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(left)
	var lock := _lock_text(block)
	if lock != "":
		# Locked by a tier or level: the time stays, the button turns grey with a padlock.
		foot.add_child(FellowshipUI.lock_button(lock))
		(foot.get_child(-1) as Control).tooltip_text = block
		return
	if block != "":
		left.text = block
		left.add_theme_color_override("font_color", UIStyle.TEXT_DIM)
		left.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return
	var b := _button(verb, action, "primary", problem == "", problem)
	b.custom_minimum_size.x = 120
	foot.add_child(b)


## A lock's short label for a tier or level block ("Tier 3", "Desk lvl 2"), else "".
static func _lock_text(block: String) -> String:
	var n := block.right(1)
	if not n.is_valid_int(): n = ""
	for word: String in block.split(" "):
		if word.is_valid_int(): n = word
	if block.begins_with("Needs house tier"): return "Tier " + n
	if block.ends_with("Pet Yard") and block.begins_with("Needs a level"): return "Yard lvl " + n
	if block.ends_with("desk") and block.begins_with("Needs a level"): return "Desk lvl " + n
	return ""


const BLURBS := {armchair = "A deep chair by the fire for reading and resting.", dining_table = "A long table for fellowship dinners.",
		crystal_lamp = "A glowing crystal that lights a corner.", potted_tree = "A small silver tree that glows at night.",
		garden_bed = "Flowers for the yard.", lantern_post = "A rune lantern that lights the path.",
		wizard_statue = "A stone wizard watching over the yard.", fountain = "A moonlit fountain for the yard."}


static func _default_blurb(def: Dictionary) -> String:
	for id: String in BLURBS:
		if FellowshipCatalog.construction(id) == def: return BLURBS[id]
	match str(def.get("kind", "")):
		"decor": return "Something nice for the house."
		"storage": return "Shared storage for the fellowship."
	return ""


# --- Upgrades ---------------------------------------------------------------------------------

func _upgrades() -> void:
	var color: Color = cat("upgrades").color
	var tier := FellowshipClient.tier()
	var d := FellowshipClient.data()
	_content.add_child(_section("THE HOUSE", color))
	var card := _card(color)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	card.add_child(row)
	if tier < FellowshipCatalog.max_tier():
		var next := FellowshipCatalog.tier(tier + 1)
		var pics := HBoxContainer.new()
		pics.add_theme_constant_override("separation", 6)
		row.add_child(pics)
		for n: int in [tier, tier + 1]:
			var pic := TextureRect.new()
			pic.texture = house_picture(n)
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pic.custom_minimum_size = Vector2(160 if n == tier else 230, 170)
			pic.modulate = Color(1, 1, 1, 0.5) if n == tier else Color.WHITE
			pics.add_child(pic)
			if n == tier:
				var arrow := UIStyle.heading(">", 40, color)
				arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				pics.add_child(arrow)
		var info := VBoxContainer.new()
		info.add_theme_constant_override("separation", 8)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 12)
		info.add_child(head)
		head.add_child(UIStyle.heading(str(next.get("name", "")).to_upper(), 30, UIStyle.TEXT))
		head.add_child(_tag("TIER %d" % (tier + 1), color))
		for line: String in _unlocks(tier + 1):
			info.add_child(UIStyle.label("+   " + line, 17, UIStyle.TEXT))
		var tp: Variant = d.get("tier_project")
		if tp is Dictionary:
			info.add_child(_project_row("tier", tp, "Upgrading to tier %d" % (tier + 1)))
		else:
			info.add_child(_cost_chips(next.get("cost", {}), 17))
			var block := "" if FellowshipClient.can("build") else "Officers and the leader upgrade"
			var foot := VBoxContainer.new()
			info.add_child(foot)
			_foot(foot, build_time(_build_seconds(float(next.get("time", 0)))), block, "Upgrade the house", func() -> void: _buy("tier", tier + 1), next.get("cost", {}))
	else:
		row.add_child(UIStyle.heading("THE GRAND WIZARD ESTATE IS AS GRAND AS HOUSES GET.", 26, UIStyle.TEXT))
	# Every construction that can grow.
	var slots: Dictionary = d.get("slots", {})
	var keys: Array = slots.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return FellowshipCatalog.slot_tier(a) < FellowshipCatalog.slot_tier(b) if FellowshipCatalog.slot_tier(a) != FellowshipCatalog.slot_tier(b) else a < b)
	_content.add_child(_section("IN THE HOUSE", color))
	var flow := _flow()
	for slot_id: String in keys:
		var here: Dictionary = slots[slot_id]
		var c := str(here.get("c", ""))
		if FellowshipCatalog.max_level(c) <= 1 and here.get("project") == null and int(here.get("lvl", 0)) >= 1: continue
		if c == "pet_yard": continue  # on the Pets page
		flow.add_child(_upgrade_card(slot_id, here, color))
	if flow.get_child_count() == 0: flow.add_child(_line("Nothing here can be upgraded yet. Buy a workshop or a chest in the Shop."))


func _upgrade_card(slot_id: String, here: Dictionary, color: Color) -> Control:
	var c := str(here.get("c", ""))
	var lvl := int(here.get("lvl", 0))
	var def := FellowshipCatalog.construction(c)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIStyle.framed(16))
	box.custom_minimum_size = Vector2(460, 210)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var pic := Thumb.new(thumb(c, maxi(lvl, 1)), color)
	pic.custom_minimum_size = Vector2(120, 120)
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(pic)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	column.add_child(top)
	var title := UIStyle.heading(str(def.get("name", c)).to_upper(), 24, UIStyle.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	top.add_child(title)
	if lvl > 0: top.add_child(_tag("LEVEL %d / %d" % [lvl, FellowshipCatalog.max_level(c)], color))
	var project: Variant = here.get("project")
	if project is Dictionary:
		_spacer(column)
		column.add_child(_project_row(slot_id, project, "Building" if lvl == 0 else "To level %d" % (lvl + 1)))
		return box
	if lvl >= FellowshipCatalog.max_level(c):
		column.add_child(UIStyle.label("Fully upgraded.", 16, color))
		return box
	var next := FellowshipCatalog.level(c, lvl + 1)
	var cap := int(FellowshipCatalog.tier(FellowshipClient.tier()).get("max_level", 1))
	var block := ""
	if int(next.get("tier", 1)) > FellowshipClient.tier(): block = "Needs house tier %d" % int(next.get("tier", 1))
	elif lvl + 1 > cap:
		var need := FellowshipClient.tier()
		while need < FellowshipCatalog.max_tier() and int(FellowshipCatalog.tier(need).get("max_level", 1)) < lvl + 1: need += 1
		block = "Needs house tier %d" % need
	elif not FellowshipClient.can("build"): block = "Officers and the leader upgrade"
	var p := perks(next)
	var gain := UIStyle.label("Next: %s" % (p if p != "" else "finer and faster"), 16, color)
	gain.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(gain)
	_spacer(column)
	column.add_child(_cost_chips(next.get("cost", {}), 15))
	_foot(column, build_time(_build_seconds(float(next.get("time", 0)))), block, "Upgrade", func() -> void: _buy("upgrade", c, slot_id), next.get("cost", {}))
	return box


## What reaching tier `n` brings, as short lines.
func _unlocks(n: int) -> Array[String]:
	var out: Array[String] = []
	var t := FellowshipCatalog.tier(n)
	var inside := 0
	var yard := 0
	for s: String in t.get("slots", []):
		if not FellowshipCatalog.is_spot(s): continue
		if str(FellowshipCatalog.slot(s).get("area", "")) == "yard": yard += 1
		else: inside += 1
	if n == 3: out.append("A second floor")
	if inside > 0: out.append("%d more spot%s inside" % [inside, "" if inside == 1 else "s"])
	if yard > 0: out.append("%d more spot%s in the yard" % [yard, "" if yard == 1 else "s"])
	out.append("Workshops up to level %d" % int(t.get("max_level", 1)))
	out.append("Up to %d chests" % int(t.get("chests", 2)))
	var fresh: Array[String] = []
	for id: String in FellowshipCatalog.constructions():
		if int(FellowshipCatalog.construction(id).get("tier", 1)) == n: fresh.append(str(FellowshipCatalog.construction(id).get("name", id)))
	if not fresh.is_empty(): out.append("New in the Shop: " + ", ".join(fresh))
	return out


# --- Planner ----------------------------------------------------------------------------------

func _planner_page() -> void:
	for c in _wide.get_children():
		_wide.remove_child(c)
		c.queue_free()
	var color: Color = cat("planner").color
	var tier := FellowshipClient.tier()
	var floors := HBoxContainer.new()
	floors.add_theme_constant_override("separation", 8)
	_wide.add_child(floors)
	var options := [["ground", "Ground floor"]]
	if tier >= 3: options.append(["upper", "Upper floor"])
	options.append(["yard", "The yard"])
	if _planner_floor == "upper" and tier < 3: _planner_floor = "ground"
	for f: Array in options:
		var b := _chip(f[1], _planner_floor == f[0], color)
		b.pressed.connect(func() -> void:
			_planner_floor = f[0]
			_planner_pick = ""
			_dirty = true)
		floors.add_child(b)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	floors.add_child(spacer)
	if house:
		var view := _button("View in 3D", func() -> void:
			var h := house
			_close()
			HouseEditMode.start(h), "stone")
		floors.add_child(view)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 18)
	_wide.add_child(row)
	_planner = HousePlanner.new()
	_planner.floor_name = _planner_floor
	_planner.tier = tier
	_planner.picked = _planner_pick
	_planner.accent = color
	_planner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_planner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_planner.selected.connect(func(slot_id: String) -> void:
		_planner_pick = slot_id
		_dirty = true)
	_planner.move_requested.connect(func(from: String, to: String) -> void:
		if not FellowshipClient.can("decorate"):
			say("Only officers and the leader rearrange the house.", UIStyle.BAD)
			return
		_planner_pick = to
		_send("move", {from_slot = from, to_slot = to})
		GameAudio.play("ui.confirm", Vector3.INF, {cooldown = 0.1}))
	row.add_child(_planner)
	var side := PanelContainer.new()
	side.add_theme_stylebox_override("panel", UIStyle.framed(18))
	side.custom_minimum_size.x = 340
	row.add_child(side)
	var side_scroll := ScrollContainer.new()
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(side_scroll)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_scroll.add_child(column)
	_planner_side(column, color)


func _planner_side(column: VBoxContainer, color: Color) -> void:
	if _planner_pick == "":
		column.add_child(UIStyle.heading("PICK A SPOT", 26, color))
		column.add_child(_line("Click a piece or an empty spot. Drag a piece to move it."))
		return
	var d := FellowshipClient.data()
	var here: Dictionary = d.get("slots", {}).get(_planner_pick, {})
	var s := FellowshipCatalog.slot(_planner_pick)
	column.add_child(UIStyle.label(slot_name(_planner_pick).to_upper(), 14, UIStyle.TEXT_DIM))
	var c := str(here.get("c", ""))
	if c == "":
		column.add_child(UIStyle.heading("EMPTY", 30, UIStyle.TEXT))
		column.add_child(_line("Anything for %s fits here." % ("the yard" if str(s.get("area", "")) == "yard" else "indoors")))
		column.add_child(_button("Open the Shop", func() -> void:
			shop_filter = "outdoor" if str(s.get("area", "")) == "yard" else "all"
			show_page("shop"), "primary"))
		return
	var def := FellowshipCatalog.construction(c)
	var lvl := int(here.get("lvl", 0))
	var pic := Thumb.new(thumb(c, maxi(1, lvl)), color)
	pic.custom_minimum_size = Vector2(0, 140)
	column.add_child(pic)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	column.add_child(head)
	var title := UIStyle.heading(str(def.get("name", c)).to_upper(), 26, UIStyle.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(title)
	if lvl > 0 and FellowshipCatalog.max_level(c) > 1: head.add_child(_tag("LEVEL %d" % lvl, color))
	if lvl == 0: column.add_child(UIStyle.label("Being built", 16, FellowshipUI.BUILD_COLOR))
	if def.has("blurb"): column.add_child(_line(str(def.blurb)))
	var p := perks(FellowshipCatalog.level(c, lvl))
	if str(def.get("kind", "")) == "storage" and lvl > 0: _chest_settings(column, color)
	elif p != "": column.add_child(UIStyle.label(p, 16, color))
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 8)
	column.add_child(actions)
	if lvl > 0 and lvl < FellowshipCatalog.max_level(c) and here.get("project") == null:
		actions.add_child(_button("Upgrade", func() -> void: show_page("upgrades"), "primary"))
	if not def.get("fixed", false):
		var slot_id := _planner_pick
		actions.add_child(_button("Take down", func() -> void: _confirm("Take down %s?" % def.get("name", c),
				"It is gone for good and nothing is refunded. A chest must be empty first.",
				func() -> void:
					_planner_pick = ""
					_send("remove", {slot = slot_id})), "red", FellowshipClient.can("build"), "Only officers and the leader take things down."))


## A chest's name and who may open it (the account service's chest_settings).
func _chest_settings(column: VBoxContainer, color: Color) -> void:
	var slot_id := _planner_pick
	var chest := {}
	for c: Dictionary in FellowshipClient.view.get("chests", []):
		if str(c.get("slot", "")) == slot_id: chest = c
	if chest.is_empty(): return
	column.add_child(UIStyle.label("%d of %d places used" % [int(chest.get("used", 0)), int(chest.get("capacity", 0))], 15, UIStyle.TEXT_DIM))
	var allowed := FellowshipClient.can("chest_settings")
	var name := LineEdit.new()
	name.placeholder_text = "Give it a name"
	name.text = str(chest.get("name", ""))
	name.max_length = 18
	name.editable = allowed
	name.custom_minimum_size.y = 40
	FellowshipUI.bind_typing(name)
	column.add_child(name)
	column.add_child(UIStyle.label("WHO MAY OPEN IT", 13, UIStyle.TEXT_DIM))
	var ranks := HBoxContainer.new()
	ranks.add_theme_constant_override("separation", 6)
	column.add_child(ranks)
	var pick := [str(chest.get("min_rank", "member"))]
	var buttons: Array[Button] = []
	for r: Array in [["member", "Everyone"], ["officer", "Officers"], ["leader", "Leader"]]:
		var b := _chip(r[1], pick[0] == r[0], color)
		b.disabled = not allowed
		buttons.append(b)
		ranks.add_child(b)
	for i in buttons.size():
		var rank: String = ["member", "officer", "leader"][i]
		buttons[i].pressed.connect(func() -> void:
			pick[0] = rank
			for k in buttons.size(): buttons[k].set_pressed_no_signal(k == i))
	var save := _button("Save chest", func() -> void:
		_send("chest_settings", {slot = slot_id, name = name.text.strip_edges(), min_rank = pick[0]})
		say("Saved.", UIStyle.ACCENT), "primary", allowed, "Only officers and the leader change chests.")
	save.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(save)


# --- Research ---------------------------------------------------------------------------------

func _research() -> void:
	var color: Color = cat("research").color
	var d := FellowshipClient.data()
	var desk := 0
	for slot_id: String in d.get("slots", {}):
		if str(d.slots[slot_id].get("c", "")) == "research_desk": desk = maxi(desk, int(d.slots[slot_id].get("lvl", 0)))
	if desk == 0:
		var card := _card(color)
		card.add_child(UIStyle.heading("NO RESEARCH DESK YET", 28, UIStyle.TEXT))
		card.add_child(_line("Studies need an Arcane Research Desk. It comes with house tier 3, in the Shop."))
		var b := _button("Open the Shop", func() -> void:
			shop_filter = "work"
			show_page("shop"), "primary")
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		card.add_child(b)
		return
	var running: Variant = d.get("research_project")
	if running is Dictionary:
		_content.add_child(_section("STUDYING NOW", color))
		_content.add_child(_project_row("research", running))
	var ids: Array = FellowshipCatalog.research_defs().keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return int(FellowshipCatalog.research_defs()[a].get("desk", 1)) < int(FellowshipCatalog.research_defs()[b].get("desk", 1)))
	var flow: HFlowContainer = null
	var shown_desk := 0
	for id: String in ids:
		var r: Dictionary = FellowshipCatalog.research_defs()[id]
		var need_desk := int(r.get("desk", 1))
		if need_desk != shown_desk:
			shown_desk = need_desk
			_content.add_child(_tier_divider(need_desk, "TIER", "Your desk" if need_desk == desk else "Upgrade the desk first" if need_desk > desk else ""))
			flow = _flow()
		var have := int(d.get("research", {}).get(id, 0))
		var levels: Array = r.get("levels", [])
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", UIStyle.framed(16))
		box.custom_minimum_size = Vector2(460, 200)
		flow.add_child(box)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 8)
		box.add_child(column)
		var top := HBoxContainer.new()
		column.add_child(top)
		var t := UIStyle.heading(("%s %s" % [r.get("name", id), FellowshipUI.roman(have) if have > 0 else ""]).to_upper(), 24, UIStyle.TEXT)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(t)
		top.add_child(_tag("%d / %d" % [have, levels.size()], color))
		column.add_child(_line(str(r.get("blurb", ""))))
		if have >= levels.size():
			column.add_child(UIStyle.label("Fully studied.", 16, color))
			continue
		var next: Dictionary = levels[have]
		_spacer(column)
		column.add_child(_cost_chips(next.get("cost", {}), 15))
		var block := ""
		if int(r.get("desk", 1)) > desk: block = "Needs a level %d desk" % int(r.get("desk", 1))
		elif int(next.get("tier", 1)) > FellowshipClient.tier(): block = "Needs house tier %d" % int(next.get("tier", 1))
		elif running is Dictionary: block = "The desk is busy"
		elif not FellowshipClient.can("build"): block = "Officers and the leader study"
		_foot(column, "Takes " + FellowshipCatalog.duration_text(float(next.get("time", 0))), block, "Study", func() -> void: _buy("research", id), next.get("cost", {}))


# --- Pets ------------------------------------------------------------------------------------

func _pets() -> void:
	var color: Color = cat("pets").color
	var d := FellowshipClient.data()
	var yard_slot := ""
	for slot_id: String in d.get("slots", {}):
		if str(d.slots[slot_id].get("c", "")) == "pet_yard": yard_slot = slot_id
	_content.add_child(_section("THE PET YARD", color))
	if yard_slot == "":
		var def := FellowshipCatalog.construction("pet_yard")
		var card := _card(color)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 22)
		card.add_child(row)
		var pic := Thumb.new(thumb("pet_yard"), color)
		pic.custom_minimum_size = Vector2(170, 150)
		row.add_child(pic)
		var info := VBoxContainer.new()
		info.add_theme_constant_override("separation", 8)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		info.add_child(UIStyle.heading("NO PET YARD YET", 30, UIStyle.TEXT))
		info.add_child(_line(str(def.get("blurb", ""))))
		var level := FellowshipCatalog.level("pet_yard", 1)
		info.add_child(_cost_chips(level.get("cost", {}), 16))
		var foot := VBoxContainer.new()
		info.add_child(foot)
		_foot(foot, build_time(_build_seconds(float(level.get("time", 0)))), _shop_block("pet_yard", def), "Build the Pet Yard",
				func() -> void: _buy("build", "pet_yard"), level.get("cost", {}))
	else:
		var here: Dictionary = d.slots[yard_slot]
		_flow().add_child(_upgrade_card(yard_slot, here, color))
		var lvl := int(here.get("lvl", 0))
		if lvl > 0:
			_content.add_child(_line("Room for %d pets. %d training post%s." % [int(FellowshipCatalog.level("pet_yard", lvl).get("pets", 2)), lvl - 1, "" if lvl - 1 == 1 else "s"]))
		# Who lives there now.
		var living: Array = house.wire.get("pets", []) if is_instance_valid(house) else []
		if not living.is_empty():
			_content.add_child(_section("LIVING THERE", color))
			var flow := _flow()
			for pet: Dictionary in living:
				var box := PanelContainer.new()
				box.add_theme_stylebox_override("panel", UIStyle.framed(14))
				box.custom_minimum_size.x = 260
				var column := VBoxContainer.new()
				column.add_theme_constant_override("separation", 2)
				box.add_child(column)
				column.add_child(UIStyle.heading(str(pet.get("name", "Pet")).to_upper(), 22, UIStyle.TEXT))
				column.add_child(UIStyle.label("Level %d %s" % [int(pet.get("level", 1)), str(pet.get("rarity", "common")).capitalize()], 15, color))
				column.add_child(UIStyle.label(str(pet.get("owner_name", "")), 15, UIStyle.TEXT_DIM))
				flow.add_child(box)
	# The add-ons.
	_content.add_child(_section("ADD-ONS", color))
	var owned: Array = d.get("pet_addons", [])
	var yard_lvl := int(d.get("slots", {}).get(yard_slot, {}).get("lvl", 0)) if yard_slot != "" else 0
	var addon_ids: Array = FellowshipCatalog.data().get("pet_addons", {}).keys()
	addon_ids.sort_custom(func(a: String, b: String) -> bool: return int(FellowshipCatalog.data().pet_addons[a].get("yard_level", 1)) < int(FellowshipCatalog.data().pet_addons[b].get("yard_level", 1)))
	var flow2: HFlowContainer = null
	var shown_level := 0
	for id: String in addon_ids:
		var def: Dictionary = FellowshipCatalog.data().pet_addons[id]
		var need := int(def.get("yard_level", 1))
		if need != shown_level:
			shown_level = need
			_content.add_child(_tier_divider(need, "YARD LEVEL", "Your yard" if need == yard_lvl else "Upgrade the yard first" if need > yard_lvl else ""))
			flow2 = _flow()
		var column := _fixed_card(Vector2(CARD_W, 420))
		flow2.add_child(column.get_parent())
		var pic := Thumb.new(thumb(id), color)
		pic.custom_minimum_size = Vector2(0, 140)
		pic.dim = yard_lvl < int(def.get("yard_level", 1))
		column.add_child(pic)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		column.add_child(top)
		var title := UIStyle.heading(str(def.get("name", id)).to_upper(), 24, UIStyle.TEXT)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.clip_text = true
		top.add_child(title)
		if id in owned: top.add_child(_tag("IN THE YARD", color))
		var blurb := UIStyle.label(str(def.get("blurb", "")), 15, UIStyle.TEXT_DIM)
		blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(blurb)
		_spacer(column)
		if id in owned:
			column.add_child(UIStyle.label("Standing in the Pet Yard.", 15, color))
			continue
		var block := ""
		if yard_lvl <= 0: block = "Build the Pet Yard first"
		elif yard_lvl < int(def.get("yard_level", 1)): block = "Needs a level %d Pet Yard" % int(def.get("yard_level", 1))
		elif not FellowshipClient.can("build"): block = "Officers and the leader buy"
		column.add_child(_cost_chips(def.get("cost", {}), 16))
		_foot(column, "Ready at once", block, "Buy", func() -> void: _buy_addon(id, def), def.get("cost", {}))
		if block != "": column.get_parent().modulate.a = 0.7


func _buy_addon(id: String, def: Dictionary) -> void:
	_pay_sheet(str(def.get("name", id)), "It goes straight into the Pet Yard. " + str(def.get("blurb", "")), thumb(id), def.get("cost", {}), "Ready at once", "Buy",
			func(payment: Dictionary) -> void: _send("pet_addon", {id = id}.merged(payment)))


# --- Style ------------------------------------------------------------------------------------

func _style() -> void:
	var color: Color = cat("style").color
	var d := FellowshipClient.data()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	_content.add_child(row)
	var parts := VBoxContainer.new()
	parts.add_theme_constant_override("separation", 6)
	parts.custom_minimum_size.x = 200
	row.add_child(parts)
	for part: String in FellowshipCatalog.PARTS:
		var b := _chip(str(FellowshipCatalog.PART_NAMES.get(part, part)), part == style_part, color)
		b.custom_minimum_size = Vector2(200, 42)
		b.pressed.connect(func() -> void:
			style_part = part
			_dirty = true)
		parts.add_child(b)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 14)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	right.add_child(UIStyle.heading(str(FellowshipCatalog.PART_NAMES.get(style_part, style_part)).to_upper(), 30, UIStyle.TEXT))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 12)
	flow.add_theme_constant_override("v_separation", 12)
	right.add_child(flow)
	var owned: Array = d.get("owned_cosmetics", [])
	var chosen := str(d.get("cosmetics", {}).get(style_part, ""))
	for c: Dictionary in FellowshipCatalog.cosmetics(style_part):
		var have := owned.has("%s:%s" % [style_part, c.id]) or int(c.get("cost", 0)) == 0
		var open := int(c.get("tier", 1)) <= FellowshipClient.tier()
		var sw := Swatch.new(c, chosen == str(c.id), have, open)
		var part := style_part
		sw.pressed.connect(func() -> void: _pick_cosmetic(part, c, have))
		flow.add_child(sw)
	if house:
		var b := _button("See the house from outside", func() -> void:
			var h := house
			_close()
			HouseEditMode.start(h)
			if is_instance_valid(HouseEditMode.current): HouseEditMode.current._set_view("outside"), "stone")
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		right.add_child(b)


func _pick_cosmetic(part: String, c: Dictionary, have: bool) -> void:
	if str(FellowshipClient.data().get("cosmetics", {}).get(part, "")) == str(c.id): return
	if not FellowshipClient.can("decorate"):
		say("Only officers and the leader change the house's look.", UIStyle.BAD)
		return
	if have:
		_send("cosmetic", {part = part, id = str(c.id)})
		GameAudio.play("fellowship.cosmetic", Vector3.INF, {cooldown = 0.2})
		return
	_pay_sheet("Buy %s?" % c.get("name", ""), "It stays the fellowship's for good.", null,
			{dots = int(c.get("cost", 0))}, "Ready at once", "Buy", func(payment: Dictionary) -> void:
				_send("cosmetic", {part = part, id = str(c.id)}.merged(payment))
				GameAudio.play("fellowship.cosmetic", Vector3.INF, {cooldown = 0.2}))


class Swatch:
	extends Button
	var def := {}
	var current := false
	var owned := false
	var open := true
	func _init(p_def: Dictionary, p_current: bool, p_owned: bool, p_open: bool) -> void:
		def = p_def
		current = p_current
		owned = p_owned
		open = p_open
		custom_minimum_size = Vector2(170, 116)
		focus_mode = Control.FOCUS_NONE
		flat = true
		disabled = not open or (not owned and not FellowshipUI.can_afford(int(def.get("cost", 0))))
		if not open:
			var lock := FellowshipUI.lock_button("Tier %d" % int(def.get("tier", 1)))
			lock.custom_minimum_size = Vector2(146, 28)
			lock.position = Vector2(12, 86)
			lock.size = lock.custom_minimum_size
			lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(lock)
		elif not owned and not current:
			var price := FellowshipUI.dots_chip(int(def.get("cost", 0)), 14)
			price.position = Vector2(12, 90)
			add_child(price)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
	func _draw() -> void:
		var hover := is_hovered() and not disabled
		draw_style_box(UIStyle.flat(Color(1, 1, 1, 0.1 if hover else 0.05), Color.TRANSPARENT, 8, 0), Rect2(Vector2.ZERO, size))
		var color := Color.html(str(def.get("color", "#ffffff")))
		var sw := Rect2(12, 12, size.x - 24, 50)
		if color.a < 0.05:
			draw_style_box(UIStyle.flat(Color(1, 1, 1, 0.08), Color.TRANSPARENT, 6, 0), sw)
			draw_line(sw.position, sw.end, Color(1, 1, 1, 0.3), 2.0)
		else:
			draw_style_box(UIStyle.flat(color if not disabled else Color(color, 0.35), Color.TRANSPARENT, 6, 0), sw)
		if current: draw_rect(sw.grow(4), UIStyle.FELLOWSHIP, false, 3.0)
		draw_string(UIStyle.font(), Vector2(12, 84), str(def.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, size.x - 24, 16, UIStyle.TEXT if not disabled else UIStyle.TEXT_DIM)
		if open and (current or owned):
			draw_string(UIStyle.font(), Vector2(12, 104), "In use" if current else "Owned", HORIZONTAL_ALIGNMENT_LEFT, size.x - 24, 14, UIStyle.FELLOWSHIP if current else UIStyle.TEXT_DIM)
