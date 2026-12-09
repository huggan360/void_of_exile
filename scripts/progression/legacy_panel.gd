class_name LegacyPanel
extends VBoxContainer
var _branch := "combat"
var _picked := ""
var _balance := UIStyle.heading("", 23)
var _canvas := TreeCanvas.new()
var _title := UIStyle.heading("Choose a constellation", 25)
var _description := UIStyle.rich("", 18)
var _requirements := UIStyle.rich("", 16)
var _purchase := UIStyle.button("Inspect a perk")
var _status := UIStyle.label("", 16, UIStyle.BAD)
var _ability := OptionButton.new()
var _ability_ids: Array[String] = []
var _branch_buttons: Dictionary = {}
var _cards: Dictionary = {}

class TreeCanvas extends Control:
	var branch := "combat"
	var selected: Array = []
	var tint := UIStyle.BAD
	func step() -> float: return maxf(202.0, (size.x - 206.0) / 4.0)
	func _draw() -> void:
		for tier in 4:
			var chosen := LegacyDefs.selected_at(selected, branch, tier + 1)
			var rows := LegacyDefs.branch_nodes(branch, tier + 1)
			for i in rows.size():
				if chosen != "" and str(rows[i].id) != chosen: continue
				var start := Vector2(32 + tier * step() + 142, 64 + i * 184 + 67)
				for j in 3:
					var end := Vector2(32 + (tier + 1) * step(), 64 + j * 184 + 67)
					var points := PackedVector2Array([start, Vector2(start.x + 30, start.y), Vector2(start.x + 30, end.y), end])
					var next := LegacyDefs.selected_at(selected, branch, tier + 2)
					var lit := chosen != "" and next != "" and str(LegacyDefs.branch_nodes(branch, tier + 2)[j].id) == next
					draw_polyline(points, Color(tint, .65 if lit else .16), 5.0 if lit else 2.0, false)
					if lit: draw_polyline(points, Color(tint.lightened(.5), .7), 1.0, false)

class PerkCard extends Button:
	var perk: Dictionary = {}
	var chosen := false
	var locked := false
	var _art := TextureRect.new()
	var _caption := Label.new()
	var _state := Label.new()
	func _ready() -> void:
		custom_minimum_size = Vector2(142, 168)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 3)
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		column.offset_left = 5
		column.offset_right = -5
		column.offset_top = 5
		_art.texture = LegacyArt.perk(perk)
		_art.custom_minimum_size = Vector2(112, 112)
		_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(_art)
		UIStyle.text(_caption, 15, UIStyle.TEXT)
		_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_caption.text = str(perk.name)
		column.add_child(_caption)
		UIStyle.text(_state, 13, UIStyle.TEXT_DIM)
		_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_state.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(_state)
		add_child(column)
		refresh()
	func refresh() -> void:
		var normal := UIStyle._skin_box("stone", Color.WHITE if chosen else Color(.6, .6, .6), 4)
		add_theme_stylebox_override("normal", normal)
		add_theme_stylebox_override("hover", UIStyle._skin_box("stone", Color(1.3,1.3,1.3), 4))
		add_theme_stylebox_override("pressed", UIStyle._skin_box("stone_pressed", Color.WHITE, 4))
		_art.modulate = Color.WHITE if chosen else Color(.44,.44,.49) if locked else Color(.8,.8,.85)
		_state.text = "Chosen - locked" if chosen and locked else "Chosen - changeable" if chosen else "Locked" if locked else "%d point%s" % [int(perk.cost), "" if int(perk.cost) == 1 else "s"]
		_state.add_theme_color_override("font_color", UIStyle.GOLD if chosen else UIStyle.TEXT_DIM)
	func _make_custom_tooltip(_text: String) -> Object:
		var panel := PanelContainer.new()
		panel.custom_minimum_size.x = 340
		panel.add_theme_stylebox_override("panel", UIStyle.popup_panel())
		var box := VBoxContainer.new()
		box.custom_minimum_size.x = 300
		box.add_theme_constant_override("separation", 10)
		box.add_child(UIStyle.heading(str(perk.name), 21))
		var text := UIStyle.rich(str(perk.description), 17)
		text.custom_minimum_size.x = 300
		box.add_child(text)
		box.add_child(UIStyle.label("Tier %d - %d Legacy Points" % [int(perk.tier), int(perk.cost)], 15, UIStyle.GOLD))
		panel.add_child(box)
		return panel

class UnlockBurst extends Control:
	var age := 0.0
	var tint := UIStyle.GOLD
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 20
	func _process(delta: float) -> void:
		age += delta
		if age > .8: queue_free(); return
		queue_redraw()
	func _draw() -> void:
		var t := age / .8
		for i in 28:
			var a := TAU * float(i) / 28.0
			var at := Vector2.from_angle(a) * (12 + 120 * (1.0-pow(1.0-t, 3.0)))
			var width := 5.0 if i % 3 == 0 else 3.0
			draw_rect(Rect2(at - Vector2.ONE * width * .5, Vector2.ONE * width), Color(tint.lightened(.4), 1.0-t))
		draw_arc(Vector2.ZERO, 12 + t*98, 0, TAU, 48, Color(tint, (1.0-t)*.65), 3.0)

func _ready() -> void:
	add_theme_constant_override("separation", 18)
	var heading := HBoxContainer.new()
	heading.add_child(_balance)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(space)
	heading.add_child(UIStyle.label("Account-wide  |  One choice per tier  |  Latest tier can be changed", 16, UIStyle.TEXT_DIM))
	add_child(heading)
	var ribbon := HBoxContainer.new()
	ribbon.add_theme_constant_override("separation", 12)
	for branch: Dictionary in LegacyDefs.data().branches:
		var button := UIStyle.button(str(branch.name))
		button.custom_minimum_size.y = 54
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_color_override("font_color", Color(str(branch.color)))
		button.pressed.connect(func() -> void: show_branch(str(branch.id)))
		ribbon.add_child(button)
		_branch_buttons[branch.id] = button
	add_child(ribbon)
	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 28)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.custom_minimum_size = Vector2(1030, 620)
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.resized.connect(_layout_tree)
	scroll.add_child(_canvas)
	content.add_child(scroll)
	var detail := PanelContainer.new()
	detail.custom_minimum_size.x = 330
	detail.add_theme_stylebox_override("panel", UIStyle.content_panel(18))
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 18)
	details.add_child(_title)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.custom_minimum_size.x = 294
	details.add_child(_description)
	details.add_child(_requirements)
	_purchase.pressed.connect(func() -> void:
		if _picked != "": Legacy.request("choose", {node = _picked}))
	details.add_child(_purchase)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(_status)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.add_child(gap)
	details.add_child(UIStyle.heading("Equipped ability", 21, UIStyle.SOULBOUND))
	_ability.custom_minimum_size.y = 48
	_ability.item_selected.connect(func(index: int) -> void:
		if index < _ability_ids.size(): Legacy.request("equip", {ability = _ability_ids[index]}))
	details.add_child(_ability)
	var hint := UIStyle.rich("One active ability on %s.\nVoid Step uses %s separately.\nCooldowns follow your account." % [AppSettings.binding_text("legacy_ability"), AppSettings.binding_text("legacy_dash")], 15)
	details.add_child(hint)
	detail.add_child(details)
	content.add_child(detail)
	add_child(content)
	Legacy.changed.connect(refresh)
	Legacy.unlocked.connect(_unlocked)
	show_branch(_branch)

func show_branch(branch_id: String) -> void:
	_branch = branch_id
	_picked = ""
	for child in _canvas.get_children():
		_canvas.remove_child(child)
		child.queue_free()
	_cards.clear()
	var branch: Dictionary = LegacyDefs.data().branches.filter(func(b: Dictionary) -> bool: return b.id == _branch)[0]
	_canvas.branch = _branch
	_canvas.tint = Color(str(branch.color))
	for tier in range(1, 6):
		var title := UIStyle.heading("Tier %s" % ["I", "II", "III", "IV", "V"][tier-1], 21, _canvas.tint)
		title.position = Vector2(32 + (tier-1)*202, 12)
		_canvas.add_child(title)
		title.set_meta("legacy_tier", tier)
		var nodes := LegacyDefs.branch_nodes(_branch, tier)
		for i in nodes.size():
			var n: Dictionary = nodes[i]
			var card := PerkCard.new()
			card.perk = n
			card.position = Vector2(32 + (tier-1)*202, 64+i*184)
			card.size = Vector2(142,168)
			card.tooltip_text = str(n.description)
			card.mouse_entered.connect(func() -> void: inspect(str(n.id)))
			card.focus_entered.connect(func() -> void: inspect(str(n.id)))
			card.pressed.connect(func() -> void: inspect(str(n.id)))
			_canvas.add_child(card)
			_cards[n.id] = card
	_layout_tree.call_deferred()
	_title.text = str(branch.name)
	_description.text = str(branch.motto)
	refresh()

func inspect(id: String) -> void:
	_picked = id
	var n := LegacyDefs.node(id)
	_title.text = str(n.name)
	_description.text = str(n.description)
	_refresh_detail()

func refresh() -> void:
	if not is_node_ready(): return
	var state := Legacy.state
	_balance.text = "%d Legacy Points available    %d / %d allocated" % [Legacy.available(), int(state.get("spent", 0)), int(LegacyDefs.data().maximum)]
	var selected: Array = state.get("selected", [])
	_canvas.selected = selected
	_canvas.queue_redraw()
	for id: String in _cards:
		var card: PerkCard = _cards[id]
		card.chosen = selected.has(id)
		card.locked = LegacyDefs.selected_at(selected, _branch, int(card.perk.tier)+1) != "" or (not card.chosen and LegacyDefs.choice_error(selected, id, Legacy.available()) != "")
		card.refresh()
	for id: String in _branch_buttons:
		_branch_buttons[id].modulate = Color.WHITE if id == _branch else Color(.68, .68, .68)
	_ability.clear()
	_ability_ids = [""]
	_ability.add_item("None equipped")
	for ability: String in LegacyRules.unlocked_abilities(selected):
		_ability_ids.append(ability)
		_ability.add_item(str(LegacyDefs.data().abilities[ability].name))
	_ability.select(maxi(0, _ability_ids.find(str(state.get("active", "")))))
	_ability.disabled = Legacy.busy or _ability_ids.size() <= 1
	_refresh_detail()

func _refresh_detail() -> void:
	_status.text = Legacy.problem
	_purchase.disabled = true
	if _picked == "":
		_purchase.text = "Inspect a perk"
		_requirements.text = "Choose one perk per tier. Buying the next tier locks the earlier choice."
		return
	var selected: Array = Legacy.state.get("selected", [])
	var n := LegacyDefs.node(_picked)
	var problem := LegacyDefs.choice_error(selected, _picked, Legacy.available())
	var replacing := LegacyDefs.selected_at(selected, n.branch, int(n.tier)) != ""
	_purchase.text = "Chosen" if selected.has(_picked) else "Change choice - free" if replacing else "Unlock - %d point%s" % [int(n.cost), "" if int(n.cost) == 1 else "s"]
	_purchase.disabled = Legacy.busy or problem != ""
	_requirements.text = "Tier %d  /  %d Legacy Points\n%s" % [int(n.tier), int(n.cost), problem if problem != "" else "This is your latest tier, so you can change this choice until you buy its child." if replacing else "Requires the previous tier in this branch." if int(n.tier) > 1 else "Available to every character on your account."]

func _unlocked(id: String) -> void:
	if not is_visible_in_tree() or not _cards.has(id): return
	var card: PerkCard = _cards[id]
	var burst := UnlockBurst.new()
	burst.position = card.position + Vector2(71, 61)
	burst.tint = _canvas.tint
	_canvas.add_child(burst)


func _layout_tree() -> void:
	var step := _canvas.step()
	for child in _canvas.get_children():
		if child is PerkCard:
			child.position.x = 32 + (int(child.perk.tier)-1)*step
		elif child.has_meta("legacy_tier"):
			child.position.x = 32 + (int(child.get_meta("legacy_tier"))-1)*step
	_canvas.queue_redraw()
