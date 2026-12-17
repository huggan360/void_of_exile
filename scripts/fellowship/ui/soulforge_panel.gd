class_name SoulforgePanel
extends Control
## The Soulforge (docs/FELLOWSHIP.md, 6), a construction in the fellowship
## house: pick a piece of gear (worn or carried) and an essence you carry, see
## what the infusion gives against what it has now, and infuse. Item +
## essence = infused item; infusing again replaces the old essence. The game
## server checks the forge's level against the essence's grade and spends the
## essences and Dots.

var stats: PlayerStats
var forge_level := 1
var _anchor: Node3D
var _gear_grid := GridContainer.new()
var _essence_grid := GridContainer.new()
var _gear_slot := ItemSlot.new()
var _essence_slot := ItemSlot.new()
var _preview := RichTextLabel.new()
var _cost := HBoxContainer.new()
var _button := Button.new()
var _status := UIStyle.label("", 16, UIStyle.TEXT_DIM)
var _altar := Altar.new()
var _tooltip := ItemTooltip.new()
var _place := {}
var _essence := ""
var _dirty := true
var _waiting := 0.0


static func open(host: Node, p_stats: PlayerStats, level: int, anchor: Node3D) -> SoulforgePanel:
	for old: Node in host.get_tree().get_nodes_in_group("soulforge_panel"): old.queue_free()
	var p := SoulforgePanel.new()
	p.stats = p_stats
	p.forge_level = level
	p._anchor = anchor
	var layer := CanvasLayer.new()
	layer.layer = 30
	layer.add_child(p)
	host.add_child(layer)
	p.tree_exited.connect(layer.queue_free)
	return p


func _ready() -> void:
	add_to_group("soulforge_panel")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIStyle.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.03, 0.02, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.ornament_panel())
	panel.custom_minimum_size = Vector2(1180, 640)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_child(UIStyle.heading("THE SOULFORGE", 38, Color("7dffa8")))
	titles.add_child(UIStyle.label("Level %d  /  takes essences up to grade %d" % [forge_level, forge_level], 17, UIStyle.TEXT_DIM))
	head.add_child(titles)
	var close := UIStyle.button("Close  [Esc]")
	close.custom_minimum_size = Vector2(160, 42)
	close.focus_mode = Control.FOCUS_NONE
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close.pressed.connect(queue_free)
	head.add_child(close)
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 24)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(split)
	split.add_child(_picker("YOUR GEAR", _gear_grid))
	# The altar in the middle: gear + essence, the preview and the button.
	var middle := VBoxContainer.new()
	middle.custom_minimum_size.x = 380
	middle.add_theme_constant_override("separation", 10)
	split.add_child(middle)
	_altar.custom_minimum_size = Vector2(380, 190)
	middle.add_child(_altar)
	for s: ItemSlot in [_gear_slot, _essence_slot]:
		s.custom_minimum_size *= 1.2
		s.hovered.connect(func(_x: ItemSlot, it: Item) -> void: _tooltip.show_item(it))
		s.unhovered.connect(_tooltip.hide)
		_altar.add_child(s)
	_preview.bbcode_enabled = true
	_preview.fit_content = true
	_preview.scroll_active = false
	_preview.custom_minimum_size = Vector2(380, 110)
	_preview.add_theme_font_override("normal_font", UIStyle.font())
	_preview.add_theme_font_override("bold_font", UIStyle.bold())
	_preview.add_theme_font_size_override("normal_font_size", 17)
	_preview.add_theme_font_size_override("bold_font_size", 18)
	middle.add_child(_preview)
	_cost.add_theme_constant_override("separation", 14)
	_cost.alignment = BoxContainer.ALIGNMENT_CENTER
	middle.add_child(_cost)
	_button.text = "Infuse"
	UIStyle.button_styles(_button, "green")
	_button.custom_minimum_size = Vector2(240, 50)
	_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_button.focus_mode = Control.FOCUS_NONE
	_button.pressed.connect(_infuse)
	middle.add_child(_button)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(_status)
	split.add_child(_picker("YOUR ESSENCES", _essence_grid))
	_tooltip.stats = stats
	add_child(_tooltip)
	stats.changed.connect(func() -> void: _dirty = true)
	FellowshipClient.events.failed.connect(func(op: String, text: String) -> void:
		if op != "infuse": return
		_waiting = 0.0
		_status.text = text
		_status.add_theme_color_override("font_color", UIStyle.BAD))
	FellowshipClient.events.fx.connect(_on_fx)
	UIStyle.reveal(panel)
	GameAudio.play("ui.open", Vector3.INF, {cooldown = 0.2})


func _picker(title: String, grid: GridContainer) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	box.add_child(UIStyle.label(title, 16, UIStyle.ACCENT))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	return box


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("menu") or event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		queue_free()


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("local_player") as Node3D
	if not FellowshipClient.member() or (is_instance_valid(_anchor) and player and player.global_position.distance_to(_anchor.global_position) > 6.0):
		queue_free()
		return
	_waiting = maxf(0.0, _waiting - delta)
	if _dirty:
		_dirty = false
		_rebuild()
	_altar.charge = move_toward(_altar.charge, 1.0 if _gear_slot.item and _essence_slot.item else 0.0, delta * 2.0)


## Every gear piece worn or carried, and every essence carried.
func _rebuild() -> void:
	for c in _gear_grid.get_children(): c.free()
	for c in _essence_grid.get_children(): c.free()
	var places: Array = []
	for slot: String in PlayerStats.GEAR_SLOTS:
		if stats.gear.get(slot): places.append({kind = "gear", key = slot})
	for i in stats.backpack.size():
		var it: Item = stats.backpack[i]
		if it and Essences.can_infuse(it, "E_fungal") == "": places.append({kind = "pack", key = i})
	for place: Dictionary in places:
		var it := stats.item_at(place)
		if it == null or Essences.can_infuse(it, "E_fungal") != "": continue
		_gear_grid.add_child(_choice(it, place == _place, func() -> void:
			_place = place
			_dirty = true))
	var seen := {}
	for inventory: Array in [stats.backpack, stats.quick]:
		for it: Item in inventory:
			if it and Essences.is_essence(it.id) and not seen.has(it.id):
				seen[it.id] = true
				var shown := Items.make(it.id)
				shown.count = FellowshipServer.count_of(stats, it.id)
				var id := it.id
				_essence_grid.add_child(_choice(shown, id == _essence, func() -> void:
					_essence = id
					_dirty = true, Essences.grade(id) > forge_level))
	if _gear_grid.get_child_count() == 0: _gear_grid.add_child(UIStyle.label("No gear to infuse.", 16, UIStyle.TEXT_DIM))
	if _essence_grid.get_child_count() == 0: _essence_grid.add_child(UIStyle.label("Essences drop from enemies and bosses.", 16, UIStyle.TEXT_DIM))
	var gear := stats.item_at(_place) if not _place.is_empty() else null
	if gear == null: _place = {}
	if not seen.has(_essence): _essence = ""
	_gear_slot.set_item(gear)
	_essence_slot.set_item(Items.make(_essence) if _essence != "" else null)
	_altar.color = Essences.family_color(_essence) if _essence != "" else Color("7dffa8")
	_refresh_preview(gear)


func _choice(item: Item, selected: bool, pick: Callable, locked := false) -> ItemSlot:
	var slot := ItemSlot.new()
	slot.set_item(item)
	slot.modulate = Color(1.3, 1.3, 1.1) if selected else Color(1, 1, 1, 0.45) if locked else Color.WHITE
	slot.hovered.connect(func(_s: ItemSlot, it: Item) -> void: _tooltip.show_item(it))
	slot.unhovered.connect(_tooltip.hide)
	slot.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			GameAudio.play("ui.click", Vector3.INF, {cooldown = 0.05})
			pick.call())
	if locked: slot.tooltip_text = "Needs a level %d Soulforge." % Essences.grade(item.id)
	return slot


func _refresh_preview(gear: Item) -> void:
	for c in _cost.get_children(): c.free()
	var lines: Array[String] = []
	var ok := gear != null and _essence != ""
	if gear == null: lines.append("[center][color=#a5b0aa]Pick a piece of gear on the left.[/color][/center]")
	elif _essence == "": lines.append("[center][color=#a5b0aa]Pick an essence on the right.[/color][/center]")
	if ok:
		var reason := Essences.can_infuse(gear, _essence)
		var name := Essences.item_name(_essence)
		lines.append("[center][b]%s[/b] + [b][color=#%s]%s[/color][/b][/center]" % [gear.item_name, Essences.family_color(_essence).to_html(false), name])
		var gain := Essences.stats(_essence)
		var old := Essences.stats(gear.infusion) if gear.infusion != "" else {}
		var parts: Array[String] = []
		for stat: String in gain:
			parts.append("[color=#7dffa8]%s[/color]" % UIStyle.stat_text(stat, int(gain[stat])))
		lines.append("[center]%s[/center]" % "   ".join(parts))
		if gear.infusion != "":
			var gone: Array[String] = []
			for stat: String in old: gone.append(UIStyle.stat_text(stat, int(old[stat])))
			lines.append("[center][color=#ff9b9b]Replaces %s (%s)[/color][/center]" % [Essences.item_name(gear.infusion), ", ".join(gone)])
		var saving := int(FellowshipCatalog.research_effect(FellowshipClient.data(), "essence_saving")) if not _essence.begins_with("EB_") else 0
		var need := Essences.count_needed(_essence, saving)
		var have := FellowshipServer.count_of(stats, _essence)
		_cost.add_child(FellowshipUI.item_chip(_essence, need, have, 18))
		var dots := Essences.infuse_cost(_essence)
		if dots > 0: _cost.add_child(DotsCounter.amount(dots, 20))
		if reason != "": lines.append("[center][color=#ff9b9b]%s[/color][/center]" % reason)
		elif Essences.grade(_essence) > forge_level:
			lines.append("[center][color=#ff9b9b]This essence needs a level %d Soulforge.[/color][/center]" % Essences.grade(_essence))
			ok = false
		ok = ok and reason == "" and have >= need and Account.dots() >= dots
	_preview.text = "\n".join(lines)
	_button.disabled = not ok or _waiting > 0.0 or not Net.is_client()
	_button.text = "Infusing..." if _waiting > 0.0 else ("Infuse again" if gear and gear.infusion != "" else "Infuse")


func _infuse() -> void:
	if _button.disabled: return
	_waiting = 2.0
	_status.text = ""
	_altar.flare = 1.0
	GameAudio.play("forge", Vector3.INF, {cooldown = 0.5, volume_db = -6})
	FellowshipClient.send("infuse", {place = _place, essence = _essence})
	_dirty = true


func _on_fx(ev: Array) -> void:
	if ev.is_empty() or str(ev[0]) != "infused": return
	_waiting = 0.0
	_altar.flare = 1.6
	var item := Items.make(str(ev[1])) if ev.size() > 1 and Items.exists(str(ev[1])) else null
	FellowshipCelebration.play(get_tree().root, "INFUSED", "%s now carries %s." % [item.item_name if item else "Your gear", Essences.item_name(str(ev[2]) if ev.size() > 2 else "")], Color("7dffa8"))
	_dirty = true


## The altar: a dark stone ring with a soul flame that brightens when gear and
## essence are both on it, and flares when they are bound.
class Altar:
	extends Control
	var color := Color("7dffa8")
	var charge := 0.0
	var flare := 0.0
	var _t := 0.0
	func _process(delta: float) -> void:
		_t += delta
		flare = maxf(0.0, flare - delta * 1.2)
		queue_redraw()
		var children := get_children()
		if children.size() >= 2:
			var s: Vector2 = (children[0] as Control).custom_minimum_size
			(children[0] as Control).position = Vector2(size.x * 0.25, size.y * 0.5) - s * 0.5
			(children[1] as Control).position = Vector2(size.x * 0.75, size.y * 0.5) - s * 0.5
	func _draw() -> void:
		var c := size * 0.5
		var glow := 0.25 + charge * 0.5 + flare * 0.6
		draw_circle(c, 70.0, Color(0.05, 0.08, 0.07, 0.9))
		for i in 3:
			draw_arc(c, 62.0 + i * 7.0, _t * (0.6 + i * 0.3) * (1 if i % 2 == 0 else -1), _t * (0.6 + i * 0.3) * (1 if i % 2 == 0 else -1) + TAU * 0.7, 48, Color(color, glow * (0.6 - i * 0.15)), 2.0)
		for k in 12:
			var a := TAU * k / 12.0 + _t * 0.4
			var p := c + Vector2(cos(a), sin(a)) * 54.0
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color(color, glow * 0.8))
		# The soul flame between the two slots.
		var h := 26.0 + charge * 20.0 + flare * 30.0
		for i in 6:
			var w := (6 - i) * 4.0
			var y := c.y + 10 - i * h / 6.0 + sin(_t * 6.0 + i) * 2.0
			draw_rect(Rect2(Vector2(c.x - w * 0.5 + sin(_t * 4.0 + i * 1.7) * 2.0, y), Vector2(w, h / 6.0 + 1)), Color(color.lerp(Color.WHITE, i / 8.0), (0.35 + charge * 0.4 + flare * 0.3) * (1.0 - i / 7.0)))
		# Threads from the slots to the flame.
		if charge > 0.01:
			for side in [-1.0, 1.0]:
				draw_line(c + Vector2(side * size.x * 0.17, 0), c + Vector2(side * 14.0, 0), Color(color, charge * 0.7), 2.0)
