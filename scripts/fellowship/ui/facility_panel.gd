class_name FacilityPanel
extends GameScreen
## One screen for every crafting facility in a fellowship house (Refinery,
## Cooking Station, Alchemy Table, Greenhouse), full screen like the House
## screen: its recipes as cards (what you carry against what they need, how
## long, the button) and what is at work, with Collect when it is done. Jobs
## run on the account service's clock, also while you are away; only the
## member who started a job collects it.

const VERBS := {refinery = "Refine", cooking = "Cook", alchemy = "Brew", greenhouse = "Plant"}
const COLORS := {refinery = Color("ff9f5a"), cooking = Color("ffd166"), alchemy = Color("d38cff"), greenhouse = Color("7ee08a")}
const ICONS := {refinery = "upgrades", cooking = "home", alchemy = "research", greenhouse = "style"}

var slot_id := ""
var _tooltip := ItemTooltip.new()
var _signature := ""
var _tick := 0.0


static func open(host: Node, p_stats: PlayerStats, p_slot: String, anchor: Node3D) -> FacilityPanel:
	for old: Node in host.get_tree().get_nodes_in_group("facility_panel"): old.queue_free()
	var p := FacilityPanel.new()
	p.stats = p_stats
	p.slot_id = p_slot
	p._anchor = anchor
	p._setup()
	var layer := CanvasLayer.new()
	layer.layer = 30
	layer.add_child(p)
	host.add_child(layer)
	p.tree_exited.connect(layer.queue_free)
	return p


static func _output_name(r: Dictionary) -> String:
	var parts: Array[String] = []
	for id: String in r.get("output", {}):
		var item := Items.make(id) if Items.exists(id) else null
		parts.append("%d %s" % [int(r.output[id]), item.item_name if item else id])
	return ", ".join(parts)


func _facility() -> Dictionary:
	var here: Dictionary = FellowshipClient.data().get("slots", {}).get(slot_id, {})
	return FellowshipCatalog.construction(str(here.get("c", "")))


func _setup() -> void:
	var facility := str(_facility().get("facility", ""))
	var color: Color = COLORS.get(facility, UIStyle.ACCENT)
	var verb := str(VERBS.get(facility, "Craft"))
	cats = [
		{id = "craft", name = verb, color = color, icon = ICONS.get(facility, "home"), blurb = "Pick a recipe. What it needs comes from your backpack; the result is yours to collect."},
		{id = "work", name = "At work", color = FellowshipUI.BUILD_COLOR, icon = "upgrades", blurb = "What this %s is making now. It keeps going while you are away." % str(_facility().get("name", "facility")).to_lower()},
	]
	page = "craft"
	emblem_icon = ICONS.get(facility, "home")
	reach = 6.0


func _ready() -> void:
	add_to_group("facility_panel")
	super._ready()
	_tooltip.stats = stats
	add_child(_tooltip)
	FellowshipClient.events.changed.connect(refresh)
	if stats: stats.changed.connect(refresh)
	FellowshipClient.events.failed.connect(func(_op: String, text: String) -> void: say(text, UIStyle.BAD))
	FellowshipClient.events.fx.connect(func(ev: Array) -> void:
		if ev.size() >= 2 and str(ev[0]) in ["craft", "collect"]:
			var r: Dictionary = FellowshipCatalog.recipes().get(str(ev[1]), {})
			say(("Started: %s." if str(ev[0]) == "craft" else "Collected: %s.") % _output_name(r), UIStyle.ACCENT)
			GameAudio.play("fellowship.craft_start" if str(ev[0]) == "craft" else "fellowship.collect", Vector3.INF, {cooldown = 0.2}))


func _should_close() -> bool:
	return not FellowshipClient.member() or str(FellowshipClient.data().get("slots", {}).get(slot_id, {}).get("c", "")) == ""


func _process(delta: float) -> void:
	super._process(delta)
	# A job finishing changes what shows; the bars move on their own.
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.0
		var sig := _jobs_signature()
		if sig != _signature:
			_signature = sig
			refresh()


func _jobs_signature() -> String:
	var parts: Array[String] = []
	for j: Dictionary in FellowshipClient.jobs_in(slot_id):
		parts.append("%s:%s" % [j.get("id", 0), float(j.get("ends", 0.0)) <= FellowshipClient.now()])
	return ",".join(parts)


func _badge(id: String) -> int:
	if id != "work": return 0
	var mine := int(FellowshipClient.me.get("account_id", -1))
	return FellowshipClient.jobs_in(slot_id).filter(func(j: Dictionary) -> bool:
		return int(j.get("account", 0)) == mine and float(j.get("ends", 0.0)) <= FellowshipClient.now()).size()


func _rail_tip() -> String:
	return "Upgrade this in the House screen for more at a time and faster work."


func _level() -> Dictionary:
	var here: Dictionary = FellowshipClient.data().get("slots", {}).get(slot_id, {})
	return FellowshipCatalog.level(str(here.get("c", "")), int(here.get("lvl", 0)))


func _speed() -> float:
	return float(_level().get("speed", 1.0)) * (1.0 - FellowshipCatalog.research_effect(FellowshipClient.data(), "craft_speed"))


func _refresh_top() -> void:
	var here: Dictionary = FellowshipClient.data().get("slots", {}).get(slot_id, {})
	var speed := _speed()
	_title.text = str(_facility().get("name", "Facility")).to_upper()
	_subtitle.text = "Level %d   -   %d at a time   -   %s" % [int(here.get("lvl", 0)), int(_level().get("queue", 1)),
			"normal speed" if speed >= 0.999 else "%d%% faster" % roundi((1.0 - speed) * 100.0)]


func _render(id: String) -> void:
	_tooltip.hide()
	if id == "work": _work()
	else: _craft()


func _craft() -> void:
	var facility := str(_facility().get("facility", ""))
	var color: Color = cat("craft").color
	var here: Dictionary = FellowshipClient.data().get("slots", {}).get(slot_id, {})
	var lvl := int(here.get("lvl", 0))
	var full := FellowshipClient.jobs_in(slot_id).size() >= int(_level().get("queue", 1))
	if full:
		var note := _line("Every place is busy. See At work.")
		note.add_theme_color_override("font_color", FellowshipUI.BUILD_COLOR)
		_content.add_child(note)
	var carried := FellowshipUI.carried(stats)
	var flow := _flow()
	for rid: String in FellowshipCatalog.recipes_for(facility):
		var r: Dictionary = FellowshipCatalog.recipes()[rid]
		var why := ""
		if int(r.get("level", 1)) > lvl: why = "Needs level %d" % int(r.get("level", 1))
		elif not FellowshipCatalog.recipe_unlocked(FellowshipClient.data(), rid): why = "Learn it at the Research Desk"
		var short := false
		for item_id: String in r.get("inputs", {}):
			if int(carried.get(item_id, 0)) < int(r.inputs[item_id]): short = true
		if Account.dots() < int(r.get("dots", 0)): short = true
		flow.add_child(_recipe_card(rid, r, carried, why, short, full, color))
	if flow.get_child_count() == 0: flow.add_child(_line("No recipes here."))


func _recipe_card(rid: String, r: Dictionary, carried: Dictionary, why: String, short: bool, full: bool, color: Color) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIStyle.framed(16))
	box.custom_minimum_size = Vector2(380, 0)
	if why != "": box.modulate.a = 0.6
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	box.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	column.add_child(top)
	var out_id := str((r.get("output", {}) as Dictionary).keys()[0]) if not (r.get("output", {}) as Dictionary).is_empty() else ""
	var icon := ItemSlot.new()
	if Items.exists(out_id):
		var item := Items.make(out_id)
		item.count = int(r.output[out_id])
		icon.set_item(item)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.hovered.connect(func(_s: ItemSlot, it: Item) -> void: if it: _tooltip.show_item(it))
	icon.unhovered.connect(_tooltip.hide)
	top.add_child(icon)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 2)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(names)
	var title := UIStyle.heading(_output_name(r).to_upper(), 24, UIStyle.TEXT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.add_child(title)
	var made := Items.make(out_id) if Items.exists(out_id) else null
	if made and made.kind != "": names.add_child(UIStyle.label(made.kind, 15, UIStyle.TEXT_DIM))
	column.add_child(UIStyle.label("NEEDS", 13, UIStyle.TEXT_DIM))
	column.add_child(FellowshipUI.cost_chips({dots = int(r.get("dots", 0)), items = r.get("inputs", {})}, carried, 16))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	column.add_child(foot)
	var time := UIStyle.label(FellowshipCatalog.duration_text(float(r.get("time", 0)) * _speed()), 16, FellowshipUI.BUILD_COLOR)
	time.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(time)
	if why != "":
		foot.add_child(UIStyle.label(why, 15, UIStyle.TEXT_DIM))
		return box
	var verb := str(VERBS.get(str(r.get("facility", "")), "Craft"))
	var reason := "Every place is busy." if full else "You don't carry everything it needs." if short else "Only some ranks may craft here." if not FellowshipClient.can("craft") else ""
	foot.add_child(_button(verb, func() -> void:
		GameAudio.play("ui.confirm", Vector3.INF, {cooldown = 0.2})
		FellowshipClient.send("craft", {slot = slot_id, recipe = rid}), "primary", reason == "" and Net.is_client(), reason))
	return box


func _work() -> void:
	var jobs := FellowshipClient.jobs_in(slot_id)
	var places := int(_level().get("queue", 1))
	_content.add_child(_section("%d OF %d PLACES IN USE" % [jobs.size(), places], cat("work").color))
	if jobs.is_empty():
		_content.add_child(_line("Nothing at work. Start something on the %s page." % str(cat("craft").name)))
		return
	var mine_id := int(FellowshipClient.me.get("account_id", -1))
	for j: Dictionary in jobs:
		var r: Dictionary = FellowshipCatalog.recipes().get(str(j.get("recipe", "")), {})
		var mine := int(j.get("account", 0)) == mine_id
		var project := {started = float(j.get("started", 0.0)), ends = float(j.get("ends", 0.0)), needs = {}, paid = {}}
		var row := ProjectRow.new("", project)
		row._title.text = "%s   -   %s" % [_output_name(r), "yours" if mine else "started by " + FellowshipClient.username_of(int(j.get("account", 0)))]
		if mine and FellowshipClient.project_state(project) == "ready":
			row.actions.add_child(_button("Collect", func() -> void: FellowshipClient.send("collect", {job = int(j.get("id", 0))}), "primary", Net.is_client()))
		_content.add_child(row)
