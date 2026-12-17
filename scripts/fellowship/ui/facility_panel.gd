class_name FacilityPanel
extends Control
## One panel for every crafting facility in a fellowship house (Refinery,
## Cooking Station, Alchemy Table, Greenhouse): its recipes with what you carry
## against what they need, and its queue. Jobs run on the account service's
## clock, also while you're away; only the member who started a job collects it.

const VERBS := {refinery = "Refine", cooking = "Cook", alchemy = "Brew", greenhouse = "Plant"}

var stats: PlayerStats
var slot_id := ""
var _anchor: Node3D
var _recipes := VBoxContainer.new()
var _queue := VBoxContainer.new()
var _title := UIStyle.heading("", 34, UIStyle.ACCENT)
var _subtitle := UIStyle.label("", 17, UIStyle.TEXT_DIM)
var _status := UIStyle.label("", 16, UIStyle.TEXT_DIM)
var _dirty := true
var _tick := 0.0
var _tooltip := ItemTooltip.new()


static func open(host: Node, p_stats: PlayerStats, p_slot: String, anchor: Node3D) -> FacilityPanel:
	for old: Node in host.get_tree().get_nodes_in_group("facility_panel"): old.queue_free()
	var p := FacilityPanel.new()
	p.stats = p_stats
	p.slot_id = p_slot
	p._anchor = anchor
	var layer := CanvasLayer.new()
	layer.layer = 30
	layer.add_child(p)
	host.add_child(layer)
	p.tree_exited.connect(layer.queue_free)
	return p


func _ready() -> void:
	add_to_group("facility_panel")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIStyle.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.03, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.ornament_panel())
	panel.custom_minimum_size = Vector2(1060, 660)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_child(_title)
	titles.add_child(_subtitle)
	head.add_child(titles)
	var close := UIStyle.button("Close  [Esc]")
	close.custom_minimum_size = Vector2(160, 42)
	close.focus_mode = Control.FOCUS_NONE
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close.pressed.connect(queue_free)
	head.add_child(close)
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 20)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(split)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.6
	split.add_child(left)
	left.add_child(UIStyle.label("RECIPES", 16, UIStyle.ACCENT))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	_recipes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_recipes.add_theme_constant_override("separation", 10)
	scroll.add_child(_recipes)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(right)
	right.add_child(UIStyle.label("AT WORK", 16, UIStyle.ACCENT))
	_queue.add_theme_constant_override("separation", 10)
	right.add_child(_queue)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	FellowshipClient.events.changed.connect(func() -> void: _dirty = true)
	stats.changed.connect(func() -> void: _dirty = true)
	FellowshipClient.events.failed.connect(func(_op: String, text: String) -> void:
		_status.text = text
		_status.add_theme_color_override("font_color", UIStyle.BAD))
	FellowshipClient.events.fx.connect(func(ev: Array) -> void:
		if ev.size() >= 2 and str(ev[0]) in ["craft", "collect"]:
			var r: Dictionary = FellowshipCatalog.recipes().get(str(ev[1]), {})
			_status.text = ("Started: %s." if str(ev[0]) == "craft" else "Collected: %s.") % _output_name(r)
			_status.add_theme_color_override("font_color", UIStyle.ACCENT))
	_tooltip.stats = stats
	add_child(_tooltip)
	UIStyle.reveal(panel)
	GameAudio.play("ui.open", Vector3.INF, {cooldown = 0.2})


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("menu") or event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		queue_free()


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("local_player") as Node3D
	if not FellowshipClient.member() or (is_instance_valid(_anchor) and player and player.global_position.distance_to(_anchor.global_position) > 6.0):
		queue_free()
		return
	_tick -= delta
	if _dirty or _tick <= 0.0:
		_tick = 1.0
		_dirty = false
		_rebuild()


func _facility() -> Dictionary:
	var here: Dictionary = FellowshipClient.data().get("slots", {}).get(slot_id, {})
	return FellowshipCatalog.construction(str(here.get("c", "")))


func _rebuild() -> void:
	var here: Dictionary = FellowshipClient.data().get("slots", {}).get(slot_id, {})
	var def := _facility()
	var facility := str(def.get("facility", ""))
	var lvl := int(here.get("lvl", 0))
	var level := FellowshipCatalog.level(str(here.get("c", "")), lvl)
	var speed := float(level.get("speed", 1.0)) * (1.0 - FellowshipCatalog.research_effect(FellowshipClient.data(), "craft_speed"))
	_title.text = str(def.get("name", "Facility")).to_upper()
	_subtitle.text = "Level %d  /  %d at a time  /  %s" % [lvl, int(level.get("queue", 1)),
			"normal speed" if speed >= 0.999 else "%d%% faster" % roundi((1.0 - speed) * 100.0)]
	var jobs := FellowshipClient.jobs_in(slot_id)
	var full := jobs.size() >= int(level.get("queue", 1))
	# Recipes.
	for c in _recipes.get_children(): c.free()
	var carried := FellowshipUI.carried(stats)
	for rid: String in FellowshipCatalog.recipes_for(facility):
		var r: Dictionary = FellowshipCatalog.recipes()[rid]
		var why := ""
		if int(r.get("level", 1)) > lvl: why = "Needs level %d." % int(r.get("level", 1))
		elif not FellowshipCatalog.recipe_unlocked(FellowshipClient.data(), rid): why = "Learn it at the Research Desk."
		var short := false
		for id: String in r.get("inputs", {}):
			if int(carried.get(id, 0)) < int(r.inputs[id]): short = true
		if Account.dots() < int(r.get("dots", 0)): short = true
		_recipes.add_child(_recipe_card(rid, r, carried, why, short, full, speed))
	if _recipes.get_child_count() == 0: _recipes.add_child(UIStyle.label("No recipes here.", 16, UIStyle.TEXT_DIM))
	# Queue.
	for c in _queue.get_children(): c.free()
	if jobs.is_empty(): _queue.add_child(UIStyle.label("Idle. Start something on the left.", 16, UIStyle.TEXT_DIM))
	for j: Dictionary in jobs:
		_queue.add_child(_job_card(j))
	for i in int(level.get("queue", 1)) - jobs.size():
		if jobs.is_empty(): break
		_queue.add_child(UIStyle.label("A free place.", 15, UIStyle.TEXT_DIM))


func _recipe_card(rid: String, r: Dictionary, carried: Dictionary, why: String, short: bool, full: bool, speed: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.framed(12))
	if why != "": panel.modulate.a = 0.55
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	var out_id := str((r.get("output", {}) as Dictionary).keys()[0]) if not (r.get("output", {}) as Dictionary).is_empty() else ""
	var icon := ItemSlot.new()
	if Items.exists(out_id):
		var item := Items.make(out_id)
		item.count = int(r.output[out_id])
		icon.set_item(item)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.hovered.connect(func(_s: ItemSlot, it: Item) -> void: _tooltip.show_item(it))
	icon.unhovered.connect(_tooltip.hide)
	row.add_child(icon)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 4)
	row.add_child(column)
	column.add_child(UIStyle.label(_output_name(r), 19, UIStyle.TEXT))
	var cost := HBoxContainer.new()
	cost.add_theme_constant_override("separation", 12)
	var chips := FellowshipUI.cost_chips({dots = int(r.get("dots", 0)), items = r.get("inputs", {})}, carried, 15)
	cost.add_child(chips)
	cost.add_child(UIStyle.label(FellowshipCatalog.duration_text(float(r.get("time", 0)) * speed), 15, FellowshipUI.BUILD_COLOR))
	column.add_child(cost)
	if why != "": column.add_child(UIStyle.label(why, 15, UIStyle.BAD))
	var b := UIStyle.button(VERBS.get(str(r.get("facility", "")), "Craft"))
	UIStyle.button_styles(b, "primary")
	b.custom_minimum_size = Vector2(110, 42)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = why != "" or short or full or not FellowshipClient.can("craft") or not Net.is_client()
	b.tooltip_text = "Every place is busy." if full else "You don't carry everything it needs." if short else ""
	b.pressed.connect(func() -> void:
		GameAudio.play("ui.confirm", Vector3.INF, {cooldown = 0.2})
		FellowshipClient.send("craft", {slot = slot_id, recipe = rid}))
	row.add_child(b)
	return panel


func _job_card(j: Dictionary) -> PanelContainer:
	var r: Dictionary = FellowshipCatalog.recipes().get(str(j.get("recipe", "")), {})
	var mine := int(j.get("account", 0)) == int(FellowshipClient.me.get("account_id", -1))
	var project := {started = float(j.get("started", 0.0)), ends = float(j.get("ends", 0.0)), needs = {}, paid = {}}
	var row := ProjectRow.new("", project)
	row._title.text = "%s  /  %s" % [_output_name(r), "yours" if mine else FellowshipClient.username_of(int(j.get("account", 0)))]
	if mine and FellowshipClient.project_state(project) == "ready":
		var b := UIStyle.button("Collect")
		UIStyle.button_styles(b, "green")
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(120, 38)
		b.pressed.connect(func() -> void: FellowshipClient.send("collect", {job = int(j.get("id", 0))}))
		row.actions.add_child(b)
	return row


static func _output_name(r: Dictionary) -> String:
	var parts: Array[String] = []
	for id: String in r.get("output", {}):
		var item := Items.make(id) if Items.exists(id) else null
		parts.append("%d %s" % [int(r.output[id]), item.item_name if item else id])
	return ", ".join(parts)
