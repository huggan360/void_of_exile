class_name BuildPicker
extends UIModal
## Pick what to build in an empty spot: every construction that fits it,
## what it does, what level 1 costs and takes, and why the locked ones are
## locked (house tier, how many the house may hold).

var slot_id := ""


static func open(host: Node, p_slot: String) -> BuildPicker:
	var d := BuildPicker.new("BUILD  /  %s" % HouseBenchPanel._slot_name(p_slot).to_upper(), 760)
	d.slot_id = p_slot
	d.z_index = 125
	host.add_child(d)
	return d


func _ready() -> void:
	super._ready()
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(720, 480)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	var tier := FellowshipClient.tier()
	var fits: Array[String] = []
	for id: String in FellowshipCatalog.constructions():
		if FellowshipCatalog.fits(id, slot_id) and not FellowshipCatalog.construction(id).get("fixed", false): fits.append(id)
	fits.sort_custom(func(a: String, b: String) -> bool:
		var la := _reason(a, tier) != ""
		var lb := _reason(b, tier) != ""
		if la != lb: return lb
		var ta := int(FellowshipCatalog.construction(a).get("tier", 1))
		var tb := int(FellowshipCatalog.construction(b).get("tier", 1))
		return ta < tb if ta != tb else a < b)
	if fits.is_empty(): list.add_child(UIStyle.label("Nothing fits this spot yet.", 18, UIStyle.TEXT_DIM))
	var carried := FellowshipUI.carried(get_tree().get_first_node_in_group("local_player").get("stats") if get_tree().get_first_node_in_group("local_player") else null)
	for id: String in fits:
		var def := FellowshipCatalog.construction(id)
		var why := _reason(id, tier)
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UIStyle.framed(14))
		if why != "": panel.modulate.a = 0.55
		list.add_child(panel)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		panel.add_child(row)
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 4)
		row.add_child(column)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 10)
		column.add_child(head)
		head.add_child(UIStyle.label(str(def.get("name", id)), 20, UIStyle.TEXT))
		head.add_child(UIStyle.label(str(def.get("kind", "")).replace("_", " ").to_upper(), 13, UIStyle.TEXT_DIM))
		if def.has("blurb"):
			var blurb := UIStyle.label(str(def.blurb), 16, UIStyle.TEXT_DIM)
			blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			column.add_child(blurb)
		var lvl := FellowshipCatalog.level(id, 1)
		var cost := HBoxContainer.new()
		cost.add_theme_constant_override("separation", 14)
		cost.add_child(FellowshipUI.cost_chips(lvl.get("cost", {}), carried, 15))
		if float(lvl.get("time", 0)) > 0.0:
			cost.add_child(UIStyle.label(FellowshipCatalog.duration_text(float(lvl.time)), 15, FellowshipUI.BUILD_COLOR))
		column.add_child(cost)
		var perks := HouseBenchPanel._perks(lvl)
		if perks != "": column.add_child(UIStyle.label(perks, 15, UIStyle.ACCENT))
		if why != "": column.add_child(UIStyle.label(why, 15, UIStyle.BAD))
		var b := UIStyle.button("Build")
		UIStyle.button_styles(b, "primary")
		b.custom_minimum_size = Vector2(120, 42)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.focus_mode = Control.FOCUS_NONE
		b.disabled = why != "" or not FellowshipClient.can("build")
		b.pressed.connect(func() -> void:
			FellowshipClient.send("start", {kind = "build", target = id, slot = slot_id})
			close())
		row.add_child(b)
	buttons([UIModal.button("Close", close)])


static func _reason(id: String, tier: int) -> String:
	var def := FellowshipCatalog.construction(id)
	if int(def.get("tier", 1)) > tier: return "Needs house tier %d." % int(def.get("tier", 1))
	var cap := FellowshipCatalog.max_count(id, tier)
	if FellowshipClient.count_built(id) >= cap:
		return "This house holds %d; a bigger house holds more." % cap if cap > 0 else "Not at this house tier."
	return ""


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
