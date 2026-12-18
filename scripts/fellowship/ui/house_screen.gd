class_name HouseScreen
extends GameScreen
## The fellowship house's management screen (the House Bench), full screen.
## A rail of simple categories, each with its own colour: Home (what is ready,
## what is being built), Shop (buy things; they appear in the house with a
## green marker), Upgrades (the house tier and every construction's level),
## Planner (each floor from above; drag things between spots), Research,
## Treasury (shared Dots, members, recent activity) and Style (colours).
## Every card says what it costs, how long it takes and why it is locked.
## Rebuilds wait for the next frame, never inside a button's own signal.

const CATS := [
	{id = "home", name = "Home", color = UIStyle.FELLOWSHIP, blurb = "Your house at a glance: what is ready and what is being built."},
	{id = "shop", name = "Shop", color = Color("ffb35c"), blurb = "Buy workshops, storage and decorations. New things appear in the house with a green marker."},
	{id = "upgrades", name = "Upgrades", color = Color("6cc8ff"), blurb = "Grow the house and level up what stands in it."},
	{id = "planner", name = "Planner", color = Color("5fe3c0"), blurb = "Every floor from above. Drag a piece onto another spot to move it. In the house, hold the interact key on a piece to carry it."},
	{id = "research", name = "Research", color = Color("b48cff"), blurb = "Studies that make the whole house better. They need an Arcane Research Desk."},
	{id = "treasury", name = "Treasury", color = Color("f2cf63"), blurb = "The fellowship's shared Dots, its members and what happened lately."},
	{id = "style", name = "Style", color = Color("ff8fc8"), blurb = "Colours for the house. Bought once from the treasury, kept for good."},
]
const SHOP_FILTERS := [["all", "Everything"], ["work", "Workshops"], ["storage", "Storage"], ["decor", "Decor"], ["outdoor", "Outdoor"]]
const SIZE_NAMES := {S = "Small", M = "Medium", L = "Large", XL = "Great", bench = "Bench", yard = "Yard", spot = "", vault = "Vault", wall = "Wall"}


## Where a construction goes: its own place, or any spot indoors or outdoors.
static func _where(def: Dictionary) -> String:
	match str(def.get("size", "")):
		"bench": return "BENCH"
		"vault": return "VAULT ROOM"
		"wall": return "ROUND THE PLOT"
		"yard": return "OWN YARD"
	return "OUTDOORS" if str(def.get("area", "inside")) == "yard" else "INDOORS"
const THUMBS := "res://props/fellowship/thumbs/"

var house: FellowshipHouse
var shop_filter := "all"
var style_part := "wall"
var _treasury := DotsCounter.amount(0, 22)
var _mine := DotsCounter.amount(0, 22)
var _log: Array = []
var _planner: HousePlanner
var _planner_floor := "ground"
var _planner_pick := ""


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
	FellowshipClient.events.changed.connect(_on_changed)
	FellowshipClient.events.failed.connect(_on_failed)
	FellowshipClient.events.fx.connect(_on_fx)


func _rail_tip() -> String:
	return "Hold %s on anything in the house to pick it up and move it." % AppSettings.binding_text("interact")


func _should_close() -> bool:
	return not FellowshipClient.member()


func _is_wide(id: String) -> bool:
	return id == "planner"


func show_page(which: String) -> void:
	if which == "treasury": FellowshipClient.send("log", {limit = 30})
	super.show_page(which)


func _refresh_top() -> void:
	var tier := FellowshipClient.tier()
	_title.text = "[%s]" % FellowshipClient.name()
	_subtitle.text = "%s   -   tier %d of %d" % [FellowshipCatalog.tier(tier).get("name", ""), tier, FellowshipCatalog.max_tier()]
	DotsCounter.set_amount(_treasury, int(FellowshipClient.view.get("treasury", 0)))
	DotsCounter.set_amount(_mine, Account.dots())


func _render(id: String) -> void:
	match id:
		"home": _home()
		"shop": _shop()
		"upgrades": _upgrades()
		"planner": _planner_page()
		"research": _research()
		"treasury": _treasury_page()
		"style": _style()


func _on_changed() -> void:
	if FellowshipClient.last_op == "log":
		var log: Variant = FellowshipClient.last_result.get("log")
		if log is Array: _log = log
	_dirty = true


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
				say("%s %s. Look for the green marker: %s." % [title, "is in place" if done else "is on its way", slot_name(slot_id).to_lower()], UIStyle.ACCENT)
			elif kind == "tier":
				say("The house upgrade has begun.", UIStyle.FELLOWSHIP)
			else:
				say("Started.", UIStyle.FELLOWSHIP)
			GameAudio.play("fellowship.build_start", Vector3.INF, {cooldown = 0.3})
		"claim":
			GameAudio.play("fellowship.claim", Vector3.INF, {cooldown = 0.3})
			var finished: Array = FellowshipClient.data().get("completed", [])
			if not finished.is_empty():
				var last: Dictionary = finished[-1]
				FellowshipCelebration.play(get_tree().root, FellowshipUI.project_title(str(last.get("slot", "")), last).to_upper(), "[%s] built it together." % FellowshipClient.name())


## A line under the page that fades after a while.
func _badge(id: String) -> int:
	match id:
		"home":
			var n := 0
			for e: Array in FellowshipClient.projects():
				if FellowshipClient.project_state(e[1]) == "ready": n += 1
			for j: Dictionary in FellowshipClient.data().get("jobs", []):
				if int(j.get("account", 0)) == int(FellowshipClient.me.get("account_id", -1)) and float(j.get("ends", 0.0)) <= FellowshipClient.now(): n += 1
			return n
	return 0


# --- Home -------------------------------------------------------------------------------------

func _home() -> void:
	var d := FellowshipClient.data()
	var tier := FellowshipClient.tier()
	# The house itself.
	var hero := _card(cat("home").color)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	hero.add_child(row)
	var pic := TextureRect.new()
	pic.texture = house_picture(tier)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(300, 220)
	row.add_child(pic)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 10)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	info.add_child(UIStyle.heading(str(FellowshipCatalog.tier(tier).get("name", "")).to_upper(), 36, UIStyle.TEXT))
	info.add_child(FellowshipTab.TierPips.new(tier))
	var facts := HFlowContainer.new()
	facts.add_theme_constant_override("h_separation", 10)
	facts.add_theme_constant_override("v_separation", 10)
	info.add_child(facts)
	var open := FellowshipCatalog.slots_at(tier)
	var used := 0
	open = open.filter(func(s: String) -> bool: return FellowshipCatalog.is_spot(s))
	for s: String in open:
		if d.get("slots", {}).has(s): used += 1
	var online := 0
	var members: Array = FellowshipClient.view.get("members", [])
	for m: Dictionary in members:
		if m.get("online", false): online += 1
	facts.add_child(_fact("SPOTS IN USE", "%d / %d" % [used, open.size()]))
	facts.add_child(_fact("FACILITY LEVELS", "up to %d" % int(FellowshipCatalog.tier(tier).get("max_level", 1))))
	facts.add_child(_fact("CHESTS", "%d / %d" % [FellowshipClient.count_built("chest") + FellowshipClient.count_built("potion_cabinet") + FellowshipClient.count_built("vault"), int(FellowshipCatalog.tier(tier).get("chests", 2))]))
	facts.add_child(_fact("MEMBERS ONLINE", "%d / %d" % [online, members.size()]))
	var tp: Variant = d.get("tier_project")
	if tp is Dictionary:
		info.add_child(_project_card("tier", tp, false))
	elif tier < FellowshipCatalog.max_tier():
		var go := _button("See the next tier", func() -> void: show_page("upgrades"), "primary")
		go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		info.add_child(go)
	# Ready to claim.
	var ready: Array = []
	var running: Array = []
	for e: Array in FellowshipClient.projects():
		if str(e[0]) == "tier": continue
		if FellowshipClient.project_state(e[1]) == "ready": ready.append(e)
		else: running.append(e)
	var mine := int(FellowshipClient.me.get("account_id", -1))
	var my_jobs: Array = (d.get("jobs", []) as Array).filter(func(j: Dictionary) -> bool: return int(j.get("account", 0)) == mine)
	var jobs_ready := my_jobs.filter(func(j: Dictionary) -> bool: return float(j.get("ends", 0.0)) <= FellowshipClient.now())
	if not ready.is_empty() or not jobs_ready.is_empty():
		_content.add_child(_section("READY", FellowshipUI.READY_COLOR))
		var flow := _flow()
		for e: Array in ready:
			flow.add_child(_ready_tile(FellowshipUI.project_title(str(e[0]), e[1]), str(e[0]), func() -> void: _send("claim", {project = str(e[0])}), "Claim"))
		for j: Dictionary in jobs_ready:
			var r: Dictionary = FellowshipCatalog.recipes().get(str(j.get("recipe", "")), {})
			flow.add_child(_ready_tile(FacilityPanel._output_name(r), str(j.get("slot", "")), func() -> void: _send("collect", {job = int(j.get("id", 0))}), "Collect"))
	# Working now.
	var jobs_running := my_jobs.filter(func(j: Dictionary) -> bool: return float(j.get("ends", 0.0)) > FellowshipClient.now())
	if not running.is_empty() or not jobs_running.is_empty():
		_content.add_child(_section("WORKING NOW", FellowshipUI.BUILD_COLOR))
		for e: Array in running:
			_content.add_child(_project_card(str(e[0]), e[1], true))
		for j: Dictionary in jobs_running:
			var r: Dictionary = FellowshipCatalog.recipes().get(str(j.get("recipe", "")), {})
			var rowj := ProjectRow.new("", {started = float(j.get("started", 0.0)), ends = float(j.get("ends", 0.0)), needs = {}, paid = {}})
			rowj._title.text = "%s   -   %s" % [FacilityPanel._output_name(r), slot_name(str(j.get("slot", "")))]
			_content.add_child(rowj)
	if ready.is_empty() and running.is_empty() and my_jobs.is_empty():
		_content.add_child(_section("NOTHING IS BEING BUILT", UIStyle.TEXT_DIM))
		var hint := _flow()
		hint.add_child(_hint_tile("Shop", "Buy a workshop, a chest or something nice for the rooms.", func() -> void: show_page("shop")))
		hint.add_child(_hint_tile("Upgrades", "Grow the house for more rooms and better workshops.", func() -> void: show_page("upgrades")))
		hint.add_child(_hint_tile("Planner", "Move things around, floor by floor.", func() -> void: show_page("planner")))


func _fact(title: String, value: String) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIStyle.flat(Color(1, 1, 1, 0.05), Color.TRANSPARENT, 6, 10))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", -2)
	box.add_child(column)
	column.add_child(UIStyle.label(title, 13, UIStyle.TEXT_DIM))
	column.add_child(UIStyle.heading(value, 26, UIStyle.TEXT))
	return box


func _ready_tile(title: String, slot_id: String, action: Callable, verb: String) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIStyle.flat(Color(FellowshipUI.READY_COLOR, 0.12), Color.TRANSPARENT, 8, 14))
	box.custom_minimum_size.x = 300
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	box.add_child(column)
	var l := UIStyle.label(title, 20, UIStyle.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(l)
	if slot_id != "" and slot_id != "tier" and slot_id != "research":
		column.add_child(UIStyle.label(slot_name(slot_id), 15, UIStyle.TEXT_DIM))
	var b := _button(verb, action, "primary")
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	column.add_child(b)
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


## A project with its bar, and Contribute / Claim / Cancel as fits.
func _project_card(key: String, project: Dictionary, with_title: bool) -> ProjectRow:
	var row := ProjectRow.new(key, project)
	if not with_title: row._title.text = "Upgrading to tier %d" % int(project.get("to_level", 0)) if key == "tier" else row._title.text
	var state := FellowshipClient.project_state(project)
	if state == "funding":
		row.actions.add_child(_button("Chip in", func() -> void: FundDialog.open(self, key, stats), "primary", FellowshipClient.can("fund")))
		row.actions.add_child(_button("Cancel", func() -> void: _confirm("Cancel this?", "What was paid goes back: Dots to the treasury, materials to a chest.",
				func() -> void: _send("cancel", {project = key})), "red", FellowshipClient.can("build"), "Only officers and the leader cancel."))
		var needs := FellowshipUI.cost_chips(_still_needed(project), FellowshipUI.carried(stats), 15)
		(row.get_child(0) as VBoxContainer).add_child(needs)
	elif state == "ready":
		row.actions.add_child(_button("Claim", func() -> void: _send("claim", {project = key}), "primary"))
	return row


static func _still_needed(project: Dictionary) -> Dictionary:
	var needs: Dictionary = project.get("needs", {})
	var paid: Dictionary = project.get("paid", {})
	var items := {}
	for id: String in needs.get("items", {}):
		var left := int(needs.items[id]) - int(paid.get("items", {}).get(id, 0))
		if left > 0: items[id] = left
	return {dots = maxi(0, int(needs.get("dots", 0)) - int(paid.get("dots", 0))), items = items}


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
	var flow := _flow()
	var ids: Array = FellowshipCatalog.constructions().keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		var ta := int(FellowshipCatalog.construction(a).get("tier", 1))
		var tb := int(FellowshipCatalog.construction(b).get("tier", 1))
		return ta < tb if ta != tb else int(FellowshipCatalog.level(a, 1).get("cost", {}).get("dots", 0)) < int(FellowshipCatalog.level(b, 1).get("cost", {}).get("dots", 0)))
	var shown := 0
	for id: String in ids:
		var def := FellowshipCatalog.construction(id)
		if def.get("fixed", false) or not _in_filter(def): continue
		flow.add_child(_shop_card(id, def))
		shown += 1
	if shown == 0: _content.add_child(_line("Nothing here."))


func _in_filter(def: Dictionary) -> bool:
	var kind := str(def.get("kind", ""))
	var outdoor := str(def.get("area", "inside")) == "yard"
	match shop_filter:
		"work": return kind in ["crafter", "soulforge", "research"] and not outdoor
		"storage": return kind == "storage"
		"decor": return kind in ["decor", "display"] and not outdoor
		"outdoor": return outdoor
	return true


## Why construction `id` can't be bought now ("" when it can).
func _shop_block(id: String, def: Dictionary) -> String:
	var tier := FellowshipClient.tier()
	if int(def.get("tier", 1)) > tier: return "Needs house tier %d" % int(def.get("tier", 1))
	if FellowshipClient.count_built(id) >= FellowshipCatalog.max_count(id, tier):
		return "Your house has all it can hold (%d)" % FellowshipCatalog.max_count(id, tier)
	if FellowshipCatalog.free_slot(FellowshipClient.data(), id) == "":
		return "No free spot %s" % ("in the yard" if str(def.get("area", "inside")) == "yard" else "indoors")
	if not FellowshipClient.can("build"): return "Only officers and the leader buy"
	return ""


func _shop_card(id: String, def: Dictionary) -> Control:
	var color: Color = cat("shop").color
	var block := _shop_block(id, def)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIStyle.framed(14))
	box.custom_minimum_size = Vector2(300, 0)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	box.add_child(column)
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
	blurb.custom_minimum_size = Vector2(270, 40)
	column.add_child(blurb)
	var level := FellowshipCatalog.level(id, 1)
	var p := perks(level)
	if p != "": column.add_child(UIStyle.label(p, 15, color))
	column.add_child(FellowshipUI.cost_chips(level.get("cost", {}), FellowshipUI.carried(stats), 15))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	column.add_child(foot)
	var t := float(level.get("time", 0))
	var when := UIStyle.label("Ready at once" if t <= 0.0 else "Takes " + FellowshipCatalog.duration_text(t * (1.0 - FellowshipCatalog.research_effect(FellowshipClient.data(), "build_speed"))), 15, FellowshipUI.BUILD_COLOR)
	when.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	when.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(when)
	var have := FellowshipClient.count_built(id)
	if have > 0: foot.add_child(UIStyle.label("Have %d" % have, 15, UIStyle.TEXT_DIM))
	if block != "":
		var why := UIStyle.label(block, 15, UIStyle.BAD if not block.begins_with("Needs") else UIStyle.TEXT_DIM)
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(why)
		box.modulate.a = 0.7
	else:
		var b := _button("Buy", func() -> void: _buy("build", id), "primary")
		column.add_child(b)
	return box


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


# --- Buying (a construction, an upgrade, the next tier, a study) -------------------------------

func _buy(kind: String, target: Variant, slot_id := "") -> void:
	var d := FellowshipClient.data()
	if kind == "build": slot_id = FellowshipCatalog.free_slot(d, str(target))
	var cost := FellowshipCatalog.project_cost(d, kind, target, slot_id)
	var carried := FellowshipUI.carried(stats)
	var title := ""
	var where := ""
	var picture: Texture2D
	var seconds := 0.0
	match kind:
		"build":
			var def := FellowshipCatalog.construction(str(target))
			title = "Buy %s" % def.get("name", target)
			where = "It goes to %s. You can move it any time: hold %s on it in the house, or drag it in the Planner." % [slot_name(slot_id).to_lower(), AppSettings.binding_text("interact")]
			picture = thumb(str(target))
			seconds = float(FellowshipCatalog.level(str(target), 1).get("time", 0))
		"upgrade":
			var here: Dictionary = d.get("slots", {}).get(slot_id, {})
			var c := str(here.get("c", ""))
			var next := FellowshipCatalog.level(c, int(here.get("lvl", 0)) + 1)
			title = "Upgrade %s" % FellowshipCatalog.construction(c).get("name", c)
			where = "Level %d. %s" % [int(here.get("lvl", 0)) + 1, perks(next)]
			picture = thumb(c, int(here.get("lvl", 0)) + 1)
			seconds = float(next.get("time", 0))
		"tier":
			var t := FellowshipCatalog.tier(int(target))
			title = "Upgrade the house"
			where = "To tier %d, the %s." % [int(target), t.get("name", "")]
			picture = house_picture(int(target))
			seconds = float(t.get("time", 0))
		"research":
			var r: Dictionary = FellowshipCatalog.research_defs().get(str(target), {})
			var have := int(d.get("research", {}).get(str(target), 0))
			title = "Study %s %s" % [r.get("name", target), FellowshipUI.roman(have + 1)]
			where = str(r.get("blurb", ""))
			seconds = float((r.get("levels", []) as Array)[have].get("time", 0)) if have < (r.get("levels", []) as Array).size() else 0.0
	if kind != "research": seconds *= 1.0 - FellowshipCatalog.research_effect(d, "build_speed")
	var sheet := _modal(title.to_upper(), 640)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	sheet.body.add_child(row)
	if picture:
		var pic := TextureRect.new()
		pic.texture = picture
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(140, 120)
		row.add_child(pic)
	var text := UIStyle.label(where, 17, UIStyle.TEXT)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = 420
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text)
	sheet.body.add_child(UIStyle.label("COST", 14, UIStyle.TEXT_DIM))
	sheet.body.add_child(FellowshipUI.cost_chips(cost, carried, 17))
	sheet.body.add_child(UIStyle.label("Ready at once" if seconds <= 0.0 else "Takes %s once it is paid for." % FellowshipCatalog.duration_text(seconds), 16, FellowshipUI.BUILD_COLOR))
	# Who pays the Dots.
	var dots := int(cost.get("dots", 0))
	var from_treasury := [false]
	var pay := HBoxContainer.new()
	pay.add_theme_constant_override("separation", 8)
	var mine_b := _chip("My Dots  (%s)" % Dots.format(Account.dots()), true, UIStyle.ACCENT)
	var bank_b := _chip("Treasury  (%s)" % Dots.format(int(FellowshipClient.view.get("treasury", 0))), false, UIStyle.ACCENT)
	bank_b.disabled = not FellowshipClient.can("bank_withdraw")
	if bank_b.disabled: bank_b.tooltip_text = "Only officers and the leader spend the treasury."
	mine_b.pressed.connect(func() -> void:
		from_treasury[0] = false
		mine_b.set_pressed_no_signal(true)
		bank_b.set_pressed_no_signal(false))
	bank_b.pressed.connect(func() -> void:
		from_treasury[0] = true
		bank_b.set_pressed_no_signal(true)
		mine_b.set_pressed_no_signal(false))
	if dots > 0:
		sheet.body.add_child(UIStyle.label("PAY THE DOTS FROM", 14, UIStyle.TEXT_DIM))
		pay.add_child(mine_b)
		pay.add_child(bank_b)
		sheet.body.add_child(pay)
	# What is missing.
	var missing: Array[String] = []
	var items := {}
	for id: String in cost.get("items", {}):
		var need := int(cost.items[id])
		var has := int(carried.get(id, 0))
		if has > 0: items[id] = mini(need, has)
		if has < need: missing.append("%d %s" % [need - has, _item_name(id)])
	if not missing.is_empty():
		var warn := UIStyle.label("You are missing %s. You can start it now and anyone in the fellowship can add the rest from Home." % ", ".join(missing), 16, UIStyle.BAD)
		warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		warn.custom_minimum_size.x = 580
		sheet.body.add_child(warn)
	var go := UIModal.button("Buy" if missing.is_empty() else "Start it", func() -> void:
		var budget := int(FellowshipClient.view.get("treasury", 0)) if from_treasury[0] else Account.dots()
		sheet.close()
		_send("buy", {kind = kind, target = target, slot = slot_id, dots = mini(dots, budget), items = items, from_treasury = from_treasury[0]})
		GameAudio.play("ui.purchase", Vector3.INF, {cooldown = 0.3}), 200)
	UIStyle.button_styles(go, "fellowship")
	sheet.buttons([UIModal.button("Cancel", sheet.close), go])
	add_child(sheet)


static func _item_name(id: String) -> String:
	var item := Items.make(id) if Items.exists(id) else null
	return item.item_name if item else id


func _send(op: String, args: Dictionary) -> void:
	if not Net.is_client():
		say("The house only works online.", UIStyle.BAD)
		return
	FellowshipClient.send(op, args)


# --- Upgrades ---------------------------------------------------------------------------------

func _upgrades() -> void:
	var color: Color = cat("upgrades").color
	var tier := FellowshipClient.tier()
	var d := FellowshipClient.data()
	# The house tier first.
	_content.add_child(_section("THE HOUSE", color))
	var card := _card(color)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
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
			pic.custom_minimum_size = Vector2(170 if n == tier else 230, 170)
			pic.modulate = Color(1, 1, 1, 0.55) if n == tier else Color.WHITE
			pics.add_child(pic)
			if n == tier:
				var arrow := UIStyle.heading(">", 40, color)
				arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				pics.add_child(arrow)
		var info := VBoxContainer.new()
		info.add_theme_constant_override("separation", 8)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		info.add_child(UIStyle.heading("TIER %d: %s" % [tier + 1, str(next.get("name", "")).to_upper()], 30, UIStyle.TEXT))
		for line: String in _unlocks(tier + 1):
			info.add_child(UIStyle.label("+   " + line, 17, UIStyle.TEXT))
		var tp: Variant = d.get("tier_project")
		if tp is Dictionary:
			info.add_child(_project_card("tier", tp, false))
		else:
			info.add_child(FellowshipUI.cost_chips(next.get("cost", {}), FellowshipUI.carried(stats), 16))
			info.add_child(UIStyle.label("Takes %s" % FellowshipCatalog.duration_text(float(next.get("time", 0)) * (1.0 - FellowshipCatalog.research_effect(d, "build_speed"))), 15, FellowshipUI.BUILD_COLOR))
			var b := _button("Upgrade the house", func() -> void: _buy("tier", tier + 1), "primary", FellowshipClient.can("build"), "Only officers and the leader start upgrades.")
			b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			info.add_child(b)
	else:
		row.add_child(UIStyle.heading("THE GRAND WIZARD ESTATE IS AS GRAND AS HOUSES GET.", 26, UIStyle.TEXT))
	# Every construction.
	var slots: Dictionary = d.get("slots", {})
	var keys: Array = slots.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return FellowshipCatalog.slot_tier(a) < FellowshipCatalog.slot_tier(b) if FellowshipCatalog.slot_tier(a) != FellowshipCatalog.slot_tier(b) else a < b)
	_content.add_child(_section("IN THE HOUSE", color))
	var flow := _flow()
	for slot_id: String in keys:
		var here: Dictionary = slots[slot_id]
		var c := str(here.get("c", ""))
		if FellowshipCatalog.max_level(c) <= 1 and here.get("project") == null and int(here.get("lvl", 0)) >= 1: continue
		flow.add_child(_upgrade_card(slot_id, here, color))
	if flow.get_child_count() == 0: flow.add_child(_line("Nothing here can be upgraded yet. Buy a workshop or a chest in the Shop."))


func _upgrade_card(slot_id: String, here: Dictionary, color: Color) -> Control:
	var c := str(here.get("c", ""))
	var lvl := int(here.get("lvl", 0))
	var def := FellowshipCatalog.construction(c)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIStyle.framed(14))
	box.custom_minimum_size = Vector2(440, 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var pic := Thumb.new(thumb(c, maxi(lvl, 1)), color)
	pic.custom_minimum_size = Vector2(110, 110)
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(pic)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	column.add_child(UIStyle.heading(str(def.get("name", c)).to_upper(), 24, UIStyle.TEXT))
	column.add_child(UIStyle.label("%s   -   %s" % ["Level %d of %d" % [lvl, FellowshipCatalog.max_level(c)] if lvl > 0 else "Being built", slot_name(slot_id)], 15, UIStyle.TEXT_DIM))
	var project: Variant = here.get("project")
	if project is Dictionary:
		column.add_child(_project_card(slot_id, project, false))
		return box
	if lvl >= FellowshipCatalog.max_level(c):
		column.add_child(UIStyle.label("Fully upgraded.", 16, color))
		return box
	var next := FellowshipCatalog.level(c, lvl + 1)
	var cap := int(FellowshipCatalog.tier(FellowshipClient.tier()).get("max_level", 1))
	var why := ""
	if int(next.get("tier", 1)) > FellowshipClient.tier(): why = "Needs house tier %d" % int(next.get("tier", 1))
	elif lvl + 1 > cap: why = "Upgrade the house first (this tier allows level %d)" % cap
	var p := perks(next)
	column.add_child(UIStyle.label("Level %d: %s" % [lvl + 1, p if p != "" else "finer and faster"], 16, color))
	column.add_child(FellowshipUI.cost_chips(next.get("cost", {}), FellowshipUI.carried(stats), 15))
	if why != "":
		column.add_child(UIStyle.label(why, 15, UIStyle.TEXT_DIM))
	else:
		var foot := HBoxContainer.new()
		foot.add_theme_constant_override("separation", 10)
		column.add_child(foot)
		var t := UIStyle.label(FellowshipCatalog.duration_text(float(next.get("time", 0)) * (1.0 - FellowshipCatalog.research_effect(FellowshipClient.data(), "build_speed"))), 15, FellowshipUI.BUILD_COLOR)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		foot.add_child(t)
		foot.add_child(_button("Upgrade", func() -> void: _buy("upgrade", c, slot_id), "primary", FellowshipClient.can("build"), "Only officers and the leader start upgrades."))
	return box


## What reaching tier `n` brings, as short lines.
func _unlocks(n: int) -> Array[String]:
	var out: Array[String] = []
	var t := FellowshipCatalog.tier(n)
	var inside := 0
	var yard := 0
	for s: String in t.get("slots", []):
		if str(FellowshipCatalog.slot(s).get("area", "")) == "yard": yard += 1
		else: inside += 1
	if n == 3: out.append("A second floor")
	if inside > 0: out.append("%d more spot%s inside" % [inside, "" if inside == 1 else "s"])
	if yard > 0: out.append("%d more spot%s in the yard" % [yard, "" if yard == 1 else "s"])
	out.append("Workshops up to level %d, up to %d chests" % [int(t.get("max_level", 1)), int(t.get("chests", 2))])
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
	side.add_theme_stylebox_override("panel", UIStyle.framed(16))
	side.custom_minimum_size.x = 340
	row.add_child(side)
	var side_scroll := ScrollContainer.new()
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(side_scroll)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_scroll.add_child(column)
	_planner_side(column, color)


func _planner_side(column: VBoxContainer, color: Color) -> void:
	if _planner_pick == "":
		column.add_child(UIStyle.heading("PICK A SPOT", 26, color))
		for line: String in ["Click a piece or an empty spot to see it here.", "Drag a piece onto another spot to move it there. If something stands there, they swap.",
				"In the house: hold %s on a piece to carry it yourself." % AppSettings.binding_text("interact")]:
			column.add_child(_line(line))
		return
	var d := FellowshipClient.data()
	var here: Dictionary = d.get("slots", {}).get(_planner_pick, {})
	var s := FellowshipCatalog.slot(_planner_pick)
	column.add_child(UIStyle.label(slot_name(_planner_pick).to_upper(), 14, UIStyle.TEXT_DIM))
	column.add_child(_tag("YARD SPOT" if str(s.get("area", "inside")) == "yard" else "INDOOR SPOT", color))
	var c := str(here.get("c", ""))
	if c == "":
		column.add_child(UIStyle.heading("EMPTY", 30, UIStyle.TEXT))
		column.add_child(_line("Things that fit here are in the Shop."))
		column.add_child(_button("Open the Shop", func() -> void:
			shop_filter = "outdoor" if str(s.get("area", "")) == "yard" else "all"
			show_page("shop"), "primary"))
		return
	var def := FellowshipCatalog.construction(c)
	var lvl := int(here.get("lvl", 0))
	var pic := Thumb.new(thumb(c, maxi(1, lvl)), color)
	pic.custom_minimum_size = Vector2(0, 130)
	column.add_child(pic)
	column.add_child(UIStyle.heading(str(def.get("name", c)).to_upper(), 28, UIStyle.TEXT))
	column.add_child(UIStyle.label("Level %d of %d" % [lvl, FellowshipCatalog.max_level(c)] if lvl > 0 else "Being built", 16, color))
	if def.has("blurb"): column.add_child(_line(str(def.blurb)))
	var p := perks(FellowshipCatalog.level(c, lvl))
	if str(def.get("kind", "")) == "storage" and lvl > 0: _chest_settings(column, color)
	elif p != "": column.add_child(_line(p))
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 8)
	column.add_child(actions)
	if lvl > 0 and lvl < FellowshipCatalog.max_level(c) and here.get("project") == null:
		actions.add_child(_button("Upgrade", func() -> void: show_page("upgrades"), "primary"))
	if not def.get("fixed", false):
		var slot_id := _planner_pick
		actions.add_child(_button("Remove", func() -> void: _confirm("Remove %s?" % def.get("name", c),
				"It is taken down for good. Nothing is refunded. Storage must be empty first.",
				func() -> void:
					_planner_pick = ""
					_send("remove", {slot = slot_id})), "red", FellowshipClient.can("build"), "Only officers and the leader remove things."))
	else:
		column.add_child(_line("The House Bench stays where it is."))


## A chest's name and who may open it (the account service's chest_settings).
func _chest_settings(column: VBoxContainer, color: Color) -> void:
	var slot_id := _planner_pick
	var chest := {}
	for c: Dictionary in FellowshipClient.view.get("chests", []):
		if str(c.get("slot", "")) == slot_id: chest = c
	if chest.is_empty(): return
	column.add_child(UIStyle.label("Holds %d of %d" % [int(chest.get("used", 0)), int(chest.get("capacity", 0))], 15, UIStyle.TEXT_DIM))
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
		_content.add_child(_project_card("research", running, true))
	_content.add_child(_section("STUDIES   -   DESK LEVEL %d" % desk, color))
	var flow := _flow()
	for id: String in FellowshipCatalog.research_defs():
		var r: Dictionary = FellowshipCatalog.research_defs()[id]
		var have := int(d.get("research", {}).get(id, 0))
		var levels: Array = r.get("levels", [])
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", UIStyle.framed(14))
		box.custom_minimum_size = Vector2(440, 0)
		flow.add_child(box)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 6)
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
		column.add_child(FellowshipUI.cost_chips(next.get("cost", {}), FellowshipUI.carried(stats), 15))
		var why := ""
		if int(r.get("desk", 1)) > desk: why = "Needs a level %d desk" % int(r.get("desk", 1))
		elif int(next.get("tier", 1)) > FellowshipClient.tier(): why = "Needs house tier %d" % int(next.get("tier", 1))
		elif running is Dictionary: why = "The desk is busy with another study"
		var foot := HBoxContainer.new()
		column.add_child(foot)
		var time := UIStyle.label(FellowshipCatalog.duration_text(float(next.get("time", 0))), 15, FellowshipUI.BUILD_COLOR)
		time.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		foot.add_child(time)
		if why != "": foot.add_child(UIStyle.label(why, 15, UIStyle.TEXT_DIM))
		else: foot.add_child(_button("Study", func() -> void: _buy("research", id), "primary", FellowshipClient.can("build"), "Only officers and the leader start studies."))


# --- Treasury ---------------------------------------------------------------------------------

func _treasury_page() -> void:
	var color: Color = cat("treasury").color
	var card := _card(color)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	card.add_child(row)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	left.add_child(UIStyle.label("IN THE TREASURY", 14, UIStyle.TEXT_DIM))
	left.add_child(DotsCounter.amount(int(FellowshipClient.view.get("treasury", 0)), 44))
	left.add_child(_line("Anyone can put Dots in. Officers and the leader spend them on the house."))
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	row.add_child(buttons)
	buttons.add_child(_button("Put Dots in", func() -> void: DotsAmountDialog.ask(self, "Put Dots in", "From your own Dots into the fellowship's treasury.",
			Account.dots(), func(n: int) -> void:
				_send("deposit", {dots = n})
				GameAudio.play("fellowship.coins", Vector3.INF, {cooldown = 0.2})), "primary"))
	buttons.add_child(_button("Take Dots out", func() -> void: DotsAmountDialog.ask(self, "Take Dots out", "From the treasury into your own Dots.",
			int(FellowshipClient.view.get("treasury", 0)), func(n: int) -> void: _send("withdraw", {dots = n})), "stone",
			FellowshipClient.can("bank_withdraw"), "Only officers and the leader take Dots out."))
	# Members.
	_content.add_child(_section("MEMBERS", color))
	var members := _flow()
	for m: Dictionary in FellowshipClient.view.get("members", []):
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", UIStyle.framed(12))
		box.custom_minimum_size.x = 260
		members.add_child(box)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 2)
		box.add_child(column)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		column.add_child(top)
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(10, 10)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.color = UIStyle.FELLOWSHIP if m.get("online", false) else Color(UIStyle.TEXT_DIM, 0.4)
		top.add_child(dot)
		top.add_child(UIStyle.label(str(m.get("username", "?")), 20, UIStyle.TEXT))
		column.add_child(UIStyle.label(str(m.get("rank", "member")).capitalize(), 15, color))
		column.add_child(UIStyle.label("Gave %s" % Dots.format(int(m.get("contributed", 0))), 15, UIStyle.TEXT_DIM))
	# Recent activity.
	_content.add_child(_section("LATELY", color))
	if _log.is_empty():
		_content.add_child(_line("Nothing yet."))
	for e: Dictionary in _log.slice(0, 20):
		var line := _log_text(e)
		if line == "": continue
		var row2 := HBoxContainer.new()
		row2.add_theme_constant_override("separation", 12)
		_content.add_child(row2)
		var when := UIStyle.label(_ago(float(e.get("at", e.get("created", 0.0)))), 15, UIStyle.TEXT_DIM)
		when.custom_minimum_size.x = 110
		row2.add_child(when)
		var l := UIStyle.label(line, 16, UIStyle.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row2.add_child(l)


func _log_text(e: Dictionary) -> String:
	var who := FellowshipClient.username_of(int(e.get("account_id", e.get("account", 0))))
	var detail: Dictionary = e.get("detail", {}) if e.get("detail") is Dictionary else {}
	var what := ""
	match str(e.get("kind", "")):
		"create": what = "founded the fellowship"
		"join": what = "joined"
		"deposit": what = "put in %s Dots" % Dots.format(int(detail.get("dots", 0)))
		"withdraw": what = "took out %s Dots" % Dots.format(int(detail.get("dots", 0)))
		"buy", "start":
			var kind := str(detail.get("kind", ""))
			if kind == "tier": what = "started the house upgrade"
			elif kind == "build": what = "bought a %s" % FellowshipCatalog.construction(str(detail.get("target", ""))).get("name", "construction")
			elif kind == "upgrade": what = "started an upgrade"
			elif kind == "research": what = "started a study"
		"fund": what = "chipped in"
		"claim": what = "claimed a finished project"
		"move": what = "moved things around"
		"remove": what = "took something down"
		"cosmetic": what = "changed the house's colours"
		"craft": what = "started crafting"
		"store": what = "used a chest"
		"kick": what = "removed %s" % str(detail.get("username", "someone"))
		"leave": what = "left"
	return "" if what == "" else "%s %s." % [who, what]


static func _ago(t: float) -> String:
	if t <= 0.0: return ""
	var s := maxf(0.0, FellowshipClient.now() - t)
	if s < 60: return "just now"
	if s < 3600: return "%d min ago" % int(s / 60)
	if s < 86400: return "%d h ago" % int(s / 3600)
	return "1 day ago" if s < 172800 else "%d days ago" % int(s / 86400)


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
	right.add_theme_constant_override("separation", 12)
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
	_confirm("Buy %s?" % c.get("name", ""), "%s Dots from the treasury. It stays the fellowship's for good." % Dots.format(int(c.get("cost", 0))),
			func() -> void:
				_send("cosmetic", {part = part, id = str(c.id)})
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
		disabled = not open
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tooltip_text = str(def.get("name", "")) + ("" if open else "  (house tier %d)" % int(def.get("tier", 1)))
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
	func _draw() -> void:
		var hover := is_hovered() and open
		draw_style_box(UIStyle.flat(Color(1, 1, 1, 0.1 if hover else 0.05), Color.TRANSPARENT, 8, 0), Rect2(Vector2.ZERO, size))
		var color := Color.html(str(def.get("color", "#ffffff")))
		var sw := Rect2(12, 12, size.x - 24, 50)
		if color.a < 0.05:
			draw_style_box(UIStyle.flat(Color(1, 1, 1, 0.08), Color.TRANSPARENT, 6, 0), sw)
			draw_line(sw.position, sw.end, Color(1, 1, 1, 0.3), 2.0)
		else:
			draw_style_box(UIStyle.flat(color if open else Color(color, 0.35), Color.TRANSPARENT, 6, 0), sw)
		if current: draw_rect(sw.grow(4), UIStyle.FELLOWSHIP, false, 3.0)
		draw_string(UIStyle.font(), Vector2(12, 84), str(def.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, size.x - 24, 16, UIStyle.TEXT if open else UIStyle.TEXT_DIM)
		var note := "In use" if current else "Owned" if owned else ("House tier %d" % int(def.get("tier", 1)) if not open else Dots.format(int(def.get("cost", 0))) + " Dots")
		draw_string(UIStyle.font(), Vector2(12, 104), note, HORIZONTAL_ALIGNMENT_LEFT, size.x - 24, 14, UIStyle.FELLOWSHIP if current else UIStyle.TEXT_DIM)
