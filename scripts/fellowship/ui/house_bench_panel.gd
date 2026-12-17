class_name HouseBenchPanel
extends Control
## The House Bench (docs/FELLOWSHIP.md, 7): the fellowship house's management
## desk. Tabs: Overview (the tier, the next tier and what it brings, the
## projects), Rooms (every slot on every floor: build, upgrade, remove),
## Research, Appearance (cosmetics) and Edit house (the camera mode).
## Everything shows what is locked and why, what it costs and how long it
## takes; your rank decides which buttons work.

signal edit_requested

const TABS := [["overview", "Overview"], ["rooms", "Rooms"], ["research", "Research"], ["look", "Appearance"]]

var stats: PlayerStats
var tab := "overview"
var _nav := {}
var _content := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _title := UIStyle.heading("", 40, UIStyle.ACCENT)
var _subtitle := UIStyle.label("", 18, UIStyle.TEXT_DIM)
var _treasury := DotsCounter.amount(0, 22)
var _status := UIStyle.label("", 16, UIStyle.TEXT_DIM)
var _floor := "ground"
var _dirty := false
var _anchor: Node3D


static func open(host: Node, p_stats: PlayerStats, anchor: Node3D) -> HouseBenchPanel:
	for old: Node in host.get_tree().get_nodes_in_group("house_bench_panel"): old.queue_free()
	var p := HouseBenchPanel.new()
	p.stats = p_stats
	p._anchor = anchor
	var layer := CanvasLayer.new()
	layer.layer = 30
	layer.add_child(p)
	host.add_child(layer)
	p.tree_exited.connect(layer.queue_free)
	return p


func _ready() -> void:
	add_to_group("house_bench_panel")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIStyle.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.03, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.ornament_panel())
	panel.custom_minimum_size = Vector2(1120, 720)
	center.add_child(panel)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 22)
	panel.add_child(columns)
	# Left: the fellowship and the tabs.
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 250
	left.add_theme_constant_override("separation", 10)
	columns.add_child(left)
	left.add_child(UIStyle.label("HOUSE BENCH", 16, UIStyle.TEXT_DIM))
	_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	left.add_child(_title)
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_subtitle)
	var money := HBoxContainer.new()
	money.add_theme_constant_override("separation", 8)
	money.add_child(UIStyle.label("Treasury", 16, UIStyle.TEXT_DIM))
	money.add_child(_treasury)
	left.add_child(money)
	var gap := Control.new()
	gap.custom_minimum_size.y = 12
	left.add_child(gap)
	for t: Array in TABS:
		var b := UIStyle.button(t[1])
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(230, 46)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void: _select(t[0]))
		left.add_child(b)
		_nav[t[0]] = b
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(fill)
	var edit := UIStyle.button("Edit house")
	edit.custom_minimum_size = Vector2(230, 46)
	edit.focus_mode = Control.FOCUS_NONE
	UIStyle.button_styles(edit, "green")
	edit.tooltip_text = "Move constructions between rooms, look into every floor."
	edit.pressed.connect(func() -> void:
		edit_requested.emit()
		_close())
	left.add_child(edit)
	var close := UIStyle.button("Close  [Esc]")
	close.custom_minimum_size = Vector2(230, 42)
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(_close)
	left.add_child(close)
	# Right: the tab.
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	columns.add_child(right)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(_scroll)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 12)
	_scroll.add_child(_content)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_status)
	FellowshipClient.events.changed.connect(func() -> void: _dirty = true)
	FellowshipClient.events.failed.connect(func(_op: String, text: String) -> void:
		_status.text = text
		_status.add_theme_color_override("font_color", UIStyle.BAD))
	FellowshipClient.events.fx.connect(_on_fx)
	UIStyle.reveal(panel)
	GameAudio.play("ui.open", Vector3.INF, {cooldown = 0.2})
	_select("overview")


func _close() -> void:
	GameAudio.play("ui.close", Vector3.INF, {cooldown = 0.12})
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("menu") or event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close()


func _process(_delta: float) -> void:
	# Walked away (or left the fellowship): close.
	var player := get_tree().get_first_node_in_group("local_player") as Node3D
	if not FellowshipClient.member() or (is_instance_valid(_anchor) and player and player.global_position.distance_to(_anchor.global_position) > 7.0):
		_close()
		return
	if _dirty:
		_dirty = false
		_rebuild()


func _select(which: String) -> void:
	tab = which
	for k: String in _nav: (_nav[k] as Button).set_pressed_no_signal(k == tab)
	_status.text = ""
	_rebuild()
	_scroll.scroll_vertical = 0


func _rebuild() -> void:
	var keep := _scroll.scroll_vertical
	for c in _content.get_children(): c.free()
	var tier := FellowshipClient.tier()
	_title.text = "[%s]" % FellowshipClient.name()
	_subtitle.text = "%s  /  Tier %d of %d" % [FellowshipCatalog.tier(tier).get("name", ""), tier, FellowshipCatalog.max_tier()]
	DotsCounter.set_amount(_treasury, int(FellowshipClient.view.get("treasury", 0)))
	match tab:
		"overview": _overview()
		"rooms": _rooms()
		"research": _research()
		"look": _look()
	_restore.call_deferred(keep)


func _restore(v: int) -> void:
	if is_inside_tree(): _scroll.scroll_vertical = v


# --- Overview ----------------------------------------------------------------------------

func _overview() -> void:
	var tier := FellowshipClient.tier()
	var d := FellowshipClient.data()
	_content.add_child(_section("THE HOUSE"))
	var card := _card()
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	card.add_child(top)
	top.add_child(FellowshipTab.TierPips.new(tier))
	var name := UIStyle.heading(str(FellowshipCatalog.tier(tier).get("name", "")).to_upper(), 30, UIStyle.TEXT)
	top.add_child(name)
	var open := FellowshipCatalog.slots_at(tier)
	var used := 0
	for s: String in open:
		if d.get("slots", {}).has(s): used += 1
	card.add_child(_line("%d of %d rooms in use  /  facilities up to level %d  /  up to %d chests" % [used, open.size(),
			int(FellowshipCatalog.tier(tier).get("max_level", 1)), int(FellowshipCatalog.tier(tier).get("chests", 2))]))
	# The next tier: what it brings and its project.
	if tier < FellowshipCatalog.max_tier():
		var next := FellowshipCatalog.tier(tier + 1)
		_content.add_child(_section("NEXT: TIER %d  /  %s" % [tier + 1, str(next.get("name", "")).to_upper()]))
		var nc := _card()
		for line: String in _unlocks(tier + 1):
			nc.add_child(_bullet(line))
		var project: Variant = d.get("tier_project")
		if project is Dictionary:
			nc.add_child(_project_row("tier", project))
		else:
			nc.add_child(_cost_line(next.get("cost", {}), float(next.get("time", 0))))
			var row := _actions(nc)
			_button(row, "Start the upgrade", FellowshipClient.send.bind("start", {kind = "tier", target = tier + 1}),
					FellowshipClient.can("build"), "Only officers and the leader start building.", true)
	else:
		_content.add_child(_section("THE GRAND WIZARD ESTATE"))
		_content.add_child(_line("Your house is as grand as houses get. For now."))
	# Everything being built.
	var projects := FellowshipClient.projects().filter(func(e: Array) -> bool: return str(e[0]) != "tier")
	if not projects.is_empty():
		_content.add_child(_section("BUILDING"))
		for e: Array in projects:
			_content.add_child(_project_row(str(e[0]), e[1]))
	var done: Array = d.get("completed", [])
	if not done.is_empty():
		_content.add_child(_section("RECENTLY FINISHED"))
		for i in range(done.size() - 1, maxi(-1, done.size() - 6), -1):
			var c: Dictionary = done[i]
			_content.add_child(_line("%s  /  claimed by %s" % [FellowshipUI.project_title(str(c.get("slot", "")), c), FellowshipClient.username_of(int(c.get("by", 0)))]))


## What reaching tier `n` brings, as short lines.
func _unlocks(n: int) -> Array[String]:
	var out: Array[String] = []
	var t := FellowshipCatalog.tier(n)
	var inside := 0
	var yard := 0
	for s: String in t.get("slots", []):
		if str(FellowshipCatalog.slot(s).get("area", "")) == "yard": yard += 1
		else: inside += 1
	if inside > 0: out.append("%d more room%s inside" % [inside, "" if inside == 1 else "s"])
	if yard > 0: out.append("%d more yard spot%s" % [yard, "" if yard == 1 else "s"])
	if n == 3: out.append("A second floor")
	out.append("Facilities up to level %d, up to %d chests" % [int(t.get("max_level", 1)), int(t.get("chests", 2))])
	var new_ones: Array[String] = []
	for id: String in FellowshipCatalog.constructions():
		if int(FellowshipCatalog.construction(id).get("tier", 1)) == n: new_ones.append(str(FellowshipCatalog.construction(id).get("name", id)))
	if not new_ones.is_empty(): out.append("New: " + ", ".join(new_ones))
	return out


# --- Rooms ---------------------------------------------------------------------------------

func _rooms() -> void:
	var tier := FellowshipClient.tier()
	var floors := HBoxContainer.new()
	floors.add_theme_constant_override("separation", 8)
	_content.add_child(floors)
	for f: Array in [["ground", "Ground floor"], ["upper", "Upper floor"], ["yard", "The yard"]]:
		var b := UIStyle.button(f[1])
		b.toggle_mode = true
		b.button_pressed = _floor == f[0]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(170, 40)
		b.pressed.connect(func() -> void:
			_floor = f[0]
			_rebuild())
		floors.add_child(b)
	var d := FellowshipClient.data()
	var any := false
	for n in FellowshipCatalog.max_tier():
		for slot_id: String in FellowshipCatalog.tier(n + 1).get("slots", []):
			var s := FellowshipCatalog.slot(slot_id)
			var where := "yard" if str(s.get("area", "")) == "yard" else "upper" if int(s.get("floor", 0)) == 1 else "ground"
			if where != _floor: continue
			any = true
			_slot_card(slot_id, s, n + 1 <= tier, n + 1, d.get("slots", {}).get(slot_id, {}))
	if not any: _content.add_child(_line("Nothing here yet."))


func _slot_card(slot_id: String, s: Dictionary, open: bool, opens_at: int, here: Dictionary) -> void:
	var card := _card()
	if not open: card.get_parent().modulate.a = 0.5
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	card.add_child(top)
	var size_name := str({S = "small", M = "medium", L = "large", XL = "great", bench = "bench", yard = "pet yard"}.get(str(s.get("size", "S")), ""))
	var title := UIStyle.label(_slot_name(slot_id), 20, UIStyle.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(UIStyle.label(size_name.to_upper() + " SPOT", 14, UIStyle.TEXT_DIM))
	if not open:
		card.add_child(_line("Opens at tier %d (%s)." % [opens_at, FellowshipCatalog.tier(opens_at).get("name", "")]))
		return
	var c := str(here.get("c", ""))
	var lvl := int(here.get("lvl", 0))
	var project: Variant = here.get("project")
	if c == "":
		card.add_child(_line("Empty."))
		var row := _actions(card)
		_button(row, "Build here...", func() -> void: BuildPicker.open(self, slot_id), FellowshipClient.can("build"), "Only officers and the leader start building.", true)
		return
	var def := FellowshipCatalog.construction(c)
	var info := UIStyle.label("%s%s" % [def.get("name", c), "  /  level %d of %d" % [lvl, FellowshipCatalog.max_level(c)] if lvl > 0 else "  /  being built"], 18, UIStyle.ACCENT if lvl > 0 else FellowshipUI.BUILD_COLOR)
	card.add_child(info)
	if def.has("blurb"): card.add_child(_line(str(def.blurb)))
	var level := FellowshipCatalog.level(c, lvl)
	var perks := _perks(level)
	if perks != "": card.add_child(_line(perks))
	if project is Dictionary:
		card.add_child(_project_row(slot_id, project))
		return
	var row := _actions(card)
	if lvl < FellowshipCatalog.max_level(c):
		var next := FellowshipCatalog.level(c, lvl + 1)
		var cap := int(FellowshipCatalog.tier(FellowshipClient.tier()).get("max_level", 1))
		var why := ""
		if int(next.get("tier", 1)) > FellowshipClient.tier(): why = "Needs house tier %d." % int(next.get("tier", 1))
		elif lvl + 1 > cap: why = "This house allows level %d; upgrade the house first." % cap
		card.add_child(_line("Level %d: %s" % [lvl + 1, _perks(next) if _perks(next) != "" else "finer and faster"]))
		card.add_child(_cost_line(next.get("cost", {}), float(next.get("time", 0))))
		_button(row, "Upgrade", FellowshipClient.send.bind("start", {kind = "upgrade", slot = slot_id}),
				why == "" and FellowshipClient.can("build"), why if why != "" else "Only officers and the leader start building.", true)
	if not def.get("fixed", false):
		_button(row, "Remove", func() -> void: _confirm("Remove %s?" % def.get("name", c),
				"It is taken down for good. Nothing is refunded. Storage must be empty first.",
				FellowshipClient.send.bind("remove", {slot = slot_id})), FellowshipClient.can("build"), "", false, true)


static func _slot_name(slot_id: String) -> String:
	if slot_id == "bench": return "The House Bench"
	if slot_id == "vault": return "The Vault Room"
	if slot_id == "pet_yard": return "The Pet Yard"
	var n := slot_id.substr(1)
	match slot_id[0]:
		"i": return "Ground floor, spot %s" % n
		"u": return "Upper floor, spot %s" % n
		"y": return "Yard, spot %s" % n
	return slot_id


## What a construction level gives, in words.
static func _perks(level: Dictionary) -> String:
	var out: Array[String] = []
	if level.has("capacity"): out.append("holds %d" % int(level.capacity))
	if level.has("queue"): out.append("%d at a time" % int(level.queue))
	if level.has("speed") and float(level.speed) < 1.0: out.append("%d%% faster" % roundi((1.0 - float(level.speed)) * 100.0))
	if level.has("grade"): out.append("essences up to grade %d" % int(level.grade))
	if level.has("research"): out.append("research up to tier %d" % int(level.research))
	if level.has("pets"): out.append("%d pets" % int(level.pets))
	if level.has("research_speed"): out.append("research %d%% faster" % roundi(float(level.research_speed) * 100.0))
	if out.is_empty(): return ""
	var text := ", ".join(out)
	return text.left(1).to_upper() + text.substr(1)


# --- Research --------------------------------------------------------------------------------

func _research() -> void:
	var d := FellowshipClient.data()
	var desk := 0
	for slot_id: String in d.get("slots", {}):
		if str(d.slots[slot_id].get("c", "")) == "research_desk": desk = maxi(desk, int(d.slots[slot_id].get("lvl", 0)))
	if desk == 0:
		_content.add_child(_section("RESEARCH"))
		_content.add_child(_line("Build an Arcane Research Desk (house tier 3) to research improvements for the whole house."))
		return
	var running: Variant = d.get("research_project")
	if running is Dictionary:
		_content.add_child(_section("RESEARCHING"))
		_content.add_child(_project_row("research", running))
	_content.add_child(_section("STUDIES  /  DESK LEVEL %d" % desk))
	for id: String in FellowshipCatalog.research_defs():
		var r: Dictionary = FellowshipCatalog.research_defs()[id]
		var have := int(d.get("research", {}).get(id, 0))
		var levels: Array = r.get("levels", [])
		var card := _card()
		var top := HBoxContainer.new()
		card.add_child(top)
		var t := UIStyle.label("%s %s" % [r.get("name", id), FellowshipUI.roman(have) if have > 0 else ""], 20, UIStyle.TEXT)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(t)
		top.add_child(UIStyle.label("%d / %d" % [have, levels.size()], 16, UIStyle.ACCENT if have > 0 else UIStyle.TEXT_DIM))
		card.add_child(_line(str(r.get("blurb", ""))))
		if have >= levels.size():
			card.add_child(_line("Fully studied."))
			continue
		var next: Dictionary = levels[have]
		card.add_child(_cost_line(next.get("cost", {}), float(next.get("time", 0))))
		var why := ""
		if int(r.get("desk", 1)) > desk: why = "Needs a level %d desk." % int(r.get("desk", 1))
		elif int(next.get("tier", 1)) > FellowshipClient.tier(): why = "Needs house tier %d." % int(next.get("tier", 1))
		elif running is Dictionary: why = "The desk is busy with another study."
		_button(_actions(card), "Study", FellowshipClient.send.bind("start", {kind = "research", target = id}),
				why == "" and FellowshipClient.can("build"), why if why != "" else "Only officers and the leader start research.", true)


# --- Appearance ----------------------------------------------------------------------------

func _look() -> void:
	var d := FellowshipClient.data()
	var owned: Array = d.get("owned_cosmetics", [])
	var tier := FellowshipClient.tier()
	_content.add_child(_line("Click a colour to use it. New ones are bought once from the treasury and stay yours."))
	for part: String in FellowshipCatalog.PARTS:
		_content.add_child(_section(str(FellowshipCatalog.PART_NAMES.get(part, part)).to_upper()))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 10)
		flow.add_theme_constant_override("v_separation", 10)
		_content.add_child(flow)
		var chosen := str(d.get("cosmetics", {}).get(part, ""))
		for c: Dictionary in FellowshipCatalog.cosmetics(part):
			var key := "%s:%s" % [part, c.id]
			flow.add_child(Swatch.new(part, c, chosen == str(c.id), owned.has(key) or int(c.get("cost", 0)) == 0, int(c.get("tier", 1)) <= tier, self))


func buy_cosmetic(part: String, c: Dictionary, owned: bool) -> void:
	if not FellowshipClient.can("decorate"):
		_status.text = "Only officers and the leader change the house's look."
		return
	if owned:
		FellowshipClient.send("cosmetic", {part = part, id = str(c.id)})
		return
	_confirm("Buy %s?" % c.get("name", ""), "%s Dots from the treasury. It stays the fellowship's for good." % Dots.format(int(c.get("cost", 0))),
			FellowshipClient.send.bind("cosmetic", {part = part, id = str(c.id)}))


## A colour chip with its name and price or lock.
class Swatch:
	extends Button
	var part := ""
	var def := {}
	var owned := false
	var unlocked := true
	var current := false
	var panel: HouseBenchPanel
	func _init(p_part: String, p_def: Dictionary, p_current: bool, p_owned: bool, p_unlocked: bool, p_panel: HouseBenchPanel) -> void:
		part = p_part
		def = p_def
		current = p_current
		owned = p_owned
		unlocked = p_unlocked
		panel = p_panel
		custom_minimum_size = Vector2(150, 92)
		focus_mode = Control.FOCUS_NONE
		flat = true
		disabled = not unlocked
		tooltip_text = str(def.get("name", "")) + ("" if unlocked else "  (house tier %d)" % int(def.get("tier", 1)))
		pressed.connect(func() -> void: if not current: panel.buy_cosmetic(part, def, owned))
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
	func _draw() -> void:
		var hovered := is_hovered() and unlocked
		draw_style_box(UIStyle.flat(Color(1, 1, 1, 0.1 if hovered else 0.05), Color.TRANSPARENT, 6, 0), Rect2(Vector2.ZERO, size))
		var color := Color.html(str(def.get("color", "#ffffff")))
		var sw := Rect2(10, 10, size.x - 20, 34)
		if color.a < 0.05:
			draw_style_box(UIStyle.flat(Color(1, 1, 1, 0.08), Color.TRANSPARENT, 5, 0), sw)
			draw_line(sw.position, sw.end, Color(1, 1, 1, 0.3), 2.0)
		else:
			draw_style_box(UIStyle.flat(color, Color.TRANSPARENT, 5, 0), sw)
		if current:
			draw_style_box(UIStyle.flat(Color.TRANSPARENT, Color.TRANSPARENT, 6, 0), sw)
			draw_rect(sw.grow(3), UIStyle.ACCENT, false, 3.0)
		var font := UIStyle.font()
		draw_string(font, Vector2(10, 64), str(def.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, size.x - 20, 16, UIStyle.TEXT if unlocked else UIStyle.TEXT_DIM)
		var note := "In use" if current else "Owned" if owned else ("Tier %d" % int(def.get("tier", 1)) if not unlocked else Dots.format(int(def.get("cost", 0))) + " Dots")
		draw_string(font, Vector2(10, 83), note, HORIZONTAL_ALIGNMENT_LEFT, size.x - 20, 14, UIStyle.ACCENT if current else UIStyle.TEXT_DIM)


# --- Small builders ------------------------------------------------------------------------

func _project_row(key: String, project: Dictionary) -> ProjectRow:
	var row := ProjectRow.new(key, project)
	var state := FellowshipClient.project_state(project)
	if state == "funding":
		_button(row.actions, "Contribute", func() -> void: FundDialog.open(self, key, stats), FellowshipClient.can("fund"), "", true)
		_button(row.actions, "Cancel", func() -> void: _confirm("Cancel the project?", "What was paid goes back: Dots to the treasury, materials to a chest.",
				FellowshipClient.send.bind("cancel", {project = key})), FellowshipClient.can("build"), "Only officers and the leader cancel projects.", false, true)
	elif state == "ready":
		_button(row.actions, "Claim", FellowshipClient.send.bind("claim", {project = key}), true, "", true)
	var needs := FellowshipUI.cost_chips(_still_needed(project), FellowshipUI.carried(stats), 15) if state == "funding" else null
	if needs: (row.get_child(0) as VBoxContainer).add_child(needs)
	return row


static func _still_needed(project: Dictionary) -> Dictionary:
	var needs: Dictionary = project.get("needs", {})
	var paid: Dictionary = project.get("paid", {})
	var items := {}
	for id: String in needs.get("items", {}):
		var left := int(needs.items[id]) - int(paid.get("items", {}).get(id, 0))
		if left > 0: items[id] = left
	return {dots = maxi(0, int(needs.get("dots", 0)) - int(paid.get("dots", 0))), items = items}


func _cost_line(cost: Dictionary, seconds: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var chips := FellowshipUI.cost_chips(cost, FellowshipUI.carried(stats))
	chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(chips)
	if seconds > 0.0:
		var speed := FellowshipCatalog.research_effect(FellowshipClient.data(), "build_speed")
		row.add_child(UIStyle.label(FellowshipCatalog.duration_text(seconds * (1.0 - speed)), 16, FellowshipUI.BUILD_COLOR))
	return row


func _section(text: String) -> Label:
	return UIStyle.label(text, 16, UIStyle.ACCENT)


func _line(text: String) -> Label:
	var l := UIStyle.label(text, 16, UIStyle.TEXT_DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _bullet(text: String) -> Label:
	var l := UIStyle.label("+  " + text, 17, UIStyle.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _card() -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.framed(14))
	_content.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	return column


func _actions(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_END
	parent.add_child(row)
	return row


func _button(parent: Control, caption: String, action: Callable, enabled := true, reason := "", primary := false, danger := false) -> Button:
	var b := UIStyle.button(caption)
	b.custom_minimum_size = Vector2(maxf(120, caption.length() * 11 + 40), 38)
	b.focus_mode = Control.FOCUS_NONE
	if primary or danger: UIStyle.button_styles(b, "primary" if primary else "red")
	b.disabled = not enabled or not Net.is_client()
	b.tooltip_text = reason if not enabled else ""
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _confirm(title: String, message: String, action: Callable) -> void:
	var d := UIModal.new(title, 520)
	d.z_index = 130
	var l := UIStyle.label(message, 18)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 480
	d.body.add_child(l)
	d.buttons([UIModal.button("Cancel", d.close), UIModal.button("Confirm", func() -> void:
		d.close()
		action.call())])
	add_child(d)


func _on_fx(ev: Array) -> void:
	if ev.is_empty(): return
	if str(ev[0]) == "claim":
		var done: Array = FellowshipClient.data().get("completed", [])
		if done.is_empty(): return
		var last: Dictionary = done[-1]
		var title := FellowshipUI.project_title(str(last.get("slot", "")), last)
		FellowshipCelebration.play(get_tree().root, title.to_upper(), "[%s] built it together." % FellowshipClient.name())
