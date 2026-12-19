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
var _last_jobs := ""
var _tick := 0.0


static func open(host: Node, p_stats: PlayerStats, p_slot: String, anchor: Node3D) -> FacilityPanel:
	for old: Node in host.get_tree().get_nodes_in_group("facility_panel"): old.queue_free()
	var p := FacilityPanel.new()
	p.stats = p_stats
	p.slot_id = p_slot
	p._anchor = anchor
	p._setup()
	GameScreen.mount(host, p, 30)
	return p


static func _output_name(r: Dictionary) -> String:
	var parts: Array[String] = []
	for id: String in r.get("output", {}):
		var item := Items.make(id) if Items.exists(id) else null
		var n := int(r.output[id])
		parts.append(("%s x%d" % [item.item_name if item else id, n]) if n > 1 else (item.item_name if item else id))
	return ", ".join(parts)


func _facility() -> Dictionary:
	var here: Dictionary = FellowshipClient.data().get("slots", {}).get(slot_id, {})
	return FellowshipCatalog.construction(str(here.get("c", "")))


func _setup() -> void:
	var facility := str(_facility().get("facility", ""))
	var color: Color = COLORS.get(facility, UIStyle.ACCENT)
	cats = [{id = "craft", name = str(VERBS.get(facility, "Craft")), color = color, icon = ICONS.get(facility, "home")}]
	page = "craft"
	fellowship = true
	emblem_icon = ICONS.get(facility, "home")
	reach = 6.0


func _ready() -> void:
	add_to_group("facility_panel")
	super._ready()
	_tooltip.stats = stats
	add_child(_tooltip)
	FellowshipClient.events.changed.connect(refresh)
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
		if sig != _last_jobs:
			_last_jobs = sig
			refresh()


func _jobs_signature() -> String:
	var parts: Array[String] = []
	for j: Dictionary in FellowshipClient.jobs_in(slot_id):
		parts.append("%s:%s" % [j.get("id", 0), float(j.get("ends", 0.0)) <= FellowshipClient.now()])
	return ",".join(parts)


func _signature() -> String:
	return JSON.stringify([FellowshipClient.data().get("slots", {}).get(slot_id, {}), FellowshipClient.jobs_in(slot_id), FellowshipClient.view.get("treasury", 0),
			Account.dots(), FellowshipUI.carried(stats), FellowshipClient.data().get("research", {}), FellowshipClient.my_rank(), FellowshipClient.view.get("permissions", {}), _jobs_signature(), Net.is_client()])


func _help(_id: String) -> Array:
	return [
		"Pick a recipe. What it needs comes from your [b]bags[/b].",
		"It keeps working while you are away. Come back and [b]Collect[/b] it here or on the House screen's Home page.",
		"Only the one who started a job collects it.",
		"Upgrade this in the House screen's [b]Upgrades[/b] for more at a time and faster work."]


func _level() -> Dictionary:
	var here: Dictionary = FellowshipClient.data().get("slots", {}).get(slot_id, {})
	return FellowshipCatalog.level(str(here.get("c", "")), int(here.get("lvl", 0)))


func _speed() -> float:
	return float(_level().get("speed", 1.0)) * (1.0 - FellowshipCatalog.research_effect(FellowshipClient.data(), "craft_speed"))


func _refresh_top() -> void:
	var here: Dictionary = FellowshipClient.data().get("slots", {}).get(slot_id, {})
	var speed := _speed()
	_title.text = str(_facility().get("name", "Facility")).to_upper()
	_subtitle.text = "Level %d" % int(here.get("lvl", 0))
	for c in _subtitle_row.get_children():
		if c != _subtitle: c.queue_free()
	var color: Color = cat("craft").color
	_subtitle_row.add_child(_tag("%d AT A TIME" % int(_level().get("queue", 1)), color))
	if speed < 0.999: _subtitle_row.add_child(_tag("%d%% FASTER" % roundi((1.0 - speed) * 100.0), color))


func _render(_id: String) -> void:
	_tooltip.hide()
	_work()
	_craft()


func _craft() -> void:
	var facility := str(_facility().get("facility", ""))
	var color: Color = cat("craft").color
	var here: Dictionary = FellowshipClient.data().get("slots", {}).get(slot_id, {})
	var lvl := int(here.get("lvl", 0))
	var full := FellowshipClient.jobs_in(slot_id).size() >= int(_level().get("queue", 1))
	var carried := FellowshipUI.carried(stats)
	var rids := FellowshipCatalog.recipes_for(facility)
	rids.sort_custom(func(a: String, b: String) -> bool: return int(FellowshipCatalog.recipes()[a].get("level", 1)) < int(FellowshipCatalog.recipes()[b].get("level", 1)))
	# Grouped by the workshop level each needs, a divider in the tier's colour over each.
	var flow: HFlowContainer = null
	var shown := 0
	for rid: String in rids:
		var r: Dictionary = FellowshipCatalog.recipes()[rid]
		var need := int(r.get("level", 1))
		if need != shown:
			shown = need
			_content.add_child(_tier_divider(need, "TIER", "Your %s" % str(_facility().get("name", "workshop")) if need == lvl else "Upgrade it first" if need > lvl else ""))
			flow = _flow()
		var lock := ""
		if need > lvl: lock = "Lvl %d" % need
		elif not FellowshipCatalog.recipe_unlocked(FellowshipClient.data(), rid): lock = "Research"
		var missing := false
		for item_id: String in r.get("inputs", {}):
			if int(carried.get(item_id, 0)) < int(r.inputs[item_id]): missing = true
		flow.add_child(_recipe_card(rid, r, carried, lock, missing, full, color))
	if shown == 0: _content.add_child(_line("No recipes here."))


## What a made thing is for, in a few words.
static func _what_it_does(id: String) -> String:
	if BrewedPotions.DEFINITIONS.has(id): return str(BrewedPotions.DEFINITIONS[id].description)
	if id.begins_with("F_"): return "Feed it to a pet in the Pet Yard."
	var used := Materials.used_in(id)
	return used.replace("Used in: ", "For ") if used != "" else ""


func _recipe_card(rid: String, r: Dictionary, carried: Dictionary, lock: String, missing: bool, full: bool, color: Color) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIStyle.framed(16))
	box.custom_minimum_size = Vector2(400, 250)
	if lock != "": box.modulate.a = 0.7
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	box.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	column.add_child(top)
	var out: Dictionary = r.get("output", {})
	var out_id := str(out.keys()[0]) if not out.is_empty() else ""
	var made := Items.make(out_id) if Items.exists(out_id) else null
	var icon := ItemSlot.new()
	if made:
		var shown := Items.make(out_id)
		shown.count = int(out[out_id])
		icon.set_item(shown)
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	icon.hovered.connect(func(_s: ItemSlot, it: Item) -> void: if it: _tooltip.show_item(it))
	icon.unhovered.connect(_tooltip.hide)
	top.add_child(icon)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 4)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(names)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	names.add_child(head)
	var title := UIStyle.heading((made.item_name if made else out_id).to_upper(), 24, UIStyle.TEXT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var does := _what_it_does(out_id)
	if does != "":
		var l := UIStyle.label(does, 15, color)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		names.add_child(l)
	_spacer(column)
	column.add_child(UIStyle.label("NEEDS", 13, UIStyle.TEXT_DIM))
	column.add_child(FellowshipUI.cost_chips({dots = int(r.get("dots", 0)), items = r.get("inputs", {})}, carried, 16))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	column.add_child(foot)
	# Dots come from the treasury first, then your own: only both together short is "Not enough Dots".
	var dots := int(r.get("dots", 0))
	var reason := "" if lock != "" else "Every place is busy" if full else "Not enough Dots" if not FellowshipUI.can_afford(dots) \
			else "Missing ingredients" if missing else "Your rank can't craft here" if not FellowshipClient.can("craft") else ""
	var left := UIStyle.label(reason if reason != "" else "Takes " + FellowshipCatalog.duration_text(float(r.get("time", 0)) * _speed()), 15,
			UIStyle.BAD if reason != "" else FellowshipUI.BUILD_COLOR)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(left)
	if lock != "":
		foot.add_child(FellowshipUI.lock_button(lock))
		return box
	var verb := str(VERBS.get(str(r.get("facility", "")), "Craft"))
	var b := _button(verb, func() -> void:
		FellowshipUI.pay_for(self, dots, func(payment: Dictionary) -> void:
			GameAudio.play("ui.confirm", Vector3.INF, {cooldown = 0.2})
			_send_op("craft", {slot = slot_id, recipe = rid}.merged(payment))), "primary", reason == "" and Net.is_client(), reason)
	b.custom_minimum_size.x = 120
	foot.add_child(b)
	return box


func _spacer(column: Control) -> void:
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(gap)


## Every place of the facility: a job with its bar (Collect when done), or free.
func _work() -> void:
	var jobs := FellowshipClient.jobs_in(slot_id)
	var places := int(_level().get("queue", 1))
	_content.add_child(_section("AT WORK", FellowshipUI.BUILD_COLOR))
	var flow := _flow()
	var mine_id := int(FellowshipClient.me.get("account_id", -1))
	for i in places:
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", UIStyle.framed(14))
		box.custom_minimum_size = Vector2(400, 96)
		flow.add_child(box)
		if i >= jobs.size():
			var free := UIStyle.label("Free place", 17, UIStyle.TEXT_DIM)
			free.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			box.add_child(free)
			continue
		var j: Dictionary = jobs[i]
		var r: Dictionary = FellowshipCatalog.recipes().get(str(j.get("recipe", "")), {})
		var mine := int(j.get("account", 0)) == mine_id
		var project := {started = float(j.get("started", 0.0)), ends = float(j.get("ends", 0.0)), needs = {}, paid = {}}
		var row := ProjectRow.new("", project)
		row.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		row._title.text = _output_name(r) if mine else "%s for %s" % [_output_name(r), FellowshipClient.username_of(int(j.get("account", 0)))]
		if mine and FellowshipClient.project_state(project) == "ready":
			row.actions.add_child(_button("Collect", func() -> void: _send_op("collect", {job = int(j.get("id", 0))}), "primary", Net.is_client()))
		box.add_child(row)
