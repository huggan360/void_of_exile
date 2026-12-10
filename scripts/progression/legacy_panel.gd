class_name LegacyPanel
extends VBoxContainer
var _branch := "combat"
var _picked := ""
var _balance := UIStyle.heading("", 23, UIStyle.LEGACY)
var _canvas := TreeCanvas.new()
var _title := UIStyle.heading("Choose a constellation", 25)
var _description := UIStyle.rich("", 18)
var _requirements := UIStyle.rich("", 16)
var _purchase := UIStyle.button("")
var _purchase_label := UIStyle.heading("Inspect a perk", 21)
var _cost_icon := TextureRect.new()
var _cost := UIStyle.heading("", 30, UIStyle.LEGACY)
var _status := UIStyle.label("", 16, UIStyle.BAD)
var _ability_picker := HFlowContainer.new()
var _ability_hint := UIStyle.label("", 16, UIStyle.TEXT_DIM)
var _ability_ids: Array[String] = []
var _ability_buttons: Dictionary = {}
var _unequip := UIStyle.button("Clear")
var _branch_buttons: Dictionary = {}
var _cards: Dictionary = {}
var _detail_frame := PanelContainer.new()
var _ability_frame := PanelContainer.new()
var _detail_scroll := ScrollContainer.new()

class TreeCanvas extends Control:
	var branch := "combat"
	var selected: Array = []
	var tint := UIStyle.BAD
	func step() -> float: return maxf(202.0, (size.x - 192.0) / 4.0)
	func _path(points: PackedVector2Array, lit := false) -> void:
		draw_polyline(points, Color(tint, .75 if lit else .23), 4.0 if lit else 2.0, false)
		if lit: draw_polyline(points, Color(tint.lightened(.5), .7), 1.0, false)
	func _draw() -> void:
		# Three arms meet a shared spine, then split symmetrically to the next tier.
		for tier in 4:
			var start_x := 40 + tier * step() + 112
			var end_x := 40 + (tier + 1) * step()
			var merge_x := lerpf(start_x, end_x, .32)
			var split_x := lerpf(start_x, end_x, .68)
			var chosen := LegacyDefs.selected_at(selected, branch, tier + 1)
			var next := LegacyDefs.selected_at(selected, branch, tier + 2)
			var rows := LegacyDefs.branch_nodes(branch, tier + 1)
			var next_rows := LegacyDefs.branch_nodes(branch, tier + 2)
			_path(PackedVector2Array([Vector2(merge_x,160), Vector2(merge_x,528)]))
			_path(PackedVector2Array([Vector2(split_x,160), Vector2(split_x,528)]))
			_path(PackedVector2Array([Vector2(merge_x,344), Vector2(split_x,344)]), chosen != "")
			for i in 3:
				var y := 160.0 + i * 184
				_path(PackedVector2Array([Vector2(start_x,y),Vector2(merge_x,y)]))
				_path(PackedVector2Array([Vector2(split_x,y),Vector2(end_x,y)]))
				if str(rows[i].id) == chosen:
					_path(PackedVector2Array([Vector2(start_x,y),Vector2(merge_x,y),Vector2(merge_x,344)]), true)
				if str(next_rows[i].id) == next:
					_path(PackedVector2Array([Vector2(split_x,344),Vector2(split_x,y),Vector2(end_x,y)]), true)

class PerkCard extends Button:
	var perk: Dictionary = {}
	var chosen := false
	var inspected := false
	var muted := false
	var locked := false
	var pixels := 112
	var _rim: StyleBoxFlat
	var _hover_rim: StyleBoxFlat
	var _selected_rim: StyleBoxFlat
	var _art := TextureRect.new()
	var _lock := TextureRect.new()
	var _chosen := TextureRect.new()
	var _paint := ShaderMaterial.new()
	func _ready() -> void:
		custom_minimum_size = Vector2.ONE * pixels
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		# Retain the shared buttons' clipped corners without their stone centre.
		_rim = UIStyle.framed(0,3).duplicate() as StyleBoxFlat
		_rim.bg_color = UIStyle.SURFACE
		_rim.set_border_width_all(0)
		_hover_rim = _rim.duplicate() as StyleBoxFlat
		_hover_rim.bg_color = UIStyle.ACCENT
		_selected_rim = UIStyle.framed(0,6).duplicate() as StyleBoxFlat
		_selected_rim.bg_color = UIStyle.ACCENT
		_selected_rim.set_border_width_all(0)
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var shader := Shader.new()
		shader.code = "shader_type canvas_item; uniform float locked = 0.0; uniform float muted = 0.0; varying vec4 paint_tint; void vertex() { paint_tint = COLOR; } void fragment() { vec4 c = texture(TEXTURE, UV); float gray = dot(c.rgb, vec3(0.299,0.587,0.114)); COLOR = vec4(mix(mix(c.rgb, vec3(gray)*0.7, muted), vec3(gray)*0.55, locked), c.a) * paint_tint; }"
		_paint.shader = shader
		_art.texture = LegacyArt.perk(perk)
		_art.material = _paint
		_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_art.stretch_mode = TextureRect.STRETCH_SCALE
		_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_art.offset_left = 6
		_art.offset_top = 6
		_art.offset_right = -6
		_art.offset_bottom = -6
		_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_art)
		_lock.texture = LegacyArt.symbol("lock", UIStyle.TEXT_DIM)
		_lock.position = Vector2((pixels-24)*.5,-27)
		_lock.size = Vector2(24,24)
		_lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_lock)
		_chosen.texture = LegacyArt.symbol("check", UIStyle.GOLD)
		_chosen.position = Vector2(pixels-30,pixels-30)
		_chosen.size = Vector2(24,24)
		_chosen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_chosen.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_chosen)
		mouse_entered.connect(_highlight.bind(true))
		mouse_exited.connect(_highlight.bind(false))
		focus_entered.connect(_highlight.bind(true))
		focus_exited.connect(_highlight.bind(false))
		refresh()
	func _highlight(on: bool) -> void:
		_art.modulate = Color(1.3,1.3,1.3) if on else Color.WHITE
	func refresh() -> void:
		var rim := _selected_rim if inspected else _rim
		add_theme_stylebox_override("normal", rim)
		add_theme_stylebox_override("hover", _selected_rim if inspected else _hover_rim)
		add_theme_stylebox_override("pressed", rim)
		add_theme_stylebox_override("disabled", rim)
		_paint.set_shader_parameter("locked", 1.0 if locked else 0.0)
		_paint.set_shader_parameter("muted", .8 if muted else 0.0)
		_lock.visible = locked
		_chosen.visible = chosen
		tooltip_text = str(perk.name)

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
	heading.add_child(UIStyle.label("Your latest choice can be changed", 16, UIStyle.TEXT_DIM))
	add_child(heading)
	var ribbon := HBoxContainer.new()
	ribbon.add_theme_constant_override("separation", 12)
	for branch: Dictionary in LegacyDefs.data().branches:
		var button := UIStyle.button(str(branch.name))
		UIStyle.button_styles(button,"tab")
		button.toggle_mode=true
		button.custom_minimum_size.y = 54
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_color_override("font_color", UIStyle.TEXT)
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
	_canvas.custom_minimum_size = Vector2(1000, 620)
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.resized.connect(_layout_tree)
	scroll.add_child(_canvas)
	content.add_child(scroll)
	var sidebar := VBoxContainer.new()
	sidebar.custom_minimum_size.x = 340
	sidebar.add_theme_constant_override("separation", 20)
	_detail_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_frame.add_theme_stylebox_override("panel", UIStyle.framed(24,8))
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 18)
	_detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var text_body := VBoxContainer.new()
	text_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_body.add_theme_constant_override("separation", 18)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_body.add_child(_title)
	text_body.add_child(_description)
	text_body.add_child(_requirements)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_body.add_child(_status)
	_detail_scroll.add_child(text_body)
	details.add_child(_detail_scroll)
	_purchase.custom_minimum_size.y = 62
	var price := HBoxContainer.new()
	price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price.alignment = BoxContainer.ALIGNMENT_CENTER
	price.add_theme_constant_override("separation", 10)
	price.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for child in [_purchase_label, _cost_icon, _cost]: child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price.add_child(_purchase_label)
	_cost_icon.texture = LegacyArt.points_icon()
	_cost_icon.custom_minimum_size = Vector2(28,28)
	_cost_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cost_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	price.add_child(_cost_icon)
	price.add_child(_cost)
	_purchase.add_child(price)
	_purchase.pressed.connect(func() -> void:
		if _picked != "": Legacy.request("choose", {node = _picked}))
	var purchase_dock := Control.new()
	purchase_dock.custom_minimum_size.y = 62
	_purchase.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	purchase_dock.add_child(_purchase)
	details.add_child(purchase_dock)
	_detail_frame.add_child(details)
	sidebar.add_child(_detail_frame)
	# Reserve a stable bottom dock for the one-row ability picker, even when empty.
	_ability_frame.custom_minimum_size.y = 216
	_ability_frame.add_theme_stylebox_override("panel", UIStyle.framed(24,8))
	var abilities := VBoxContainer.new()
	abilities.add_theme_constant_override("separation", 14)
	var ability_heading := HBoxContainer.new()
	var label := UIStyle.heading("Equipped ability", 21, UIStyle.SOULBOUND)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ability_heading.add_child(label)
	_unequip.add_theme_font_size_override("font_size", 14)
	_unequip.tooltip_text = "Unequip active ability"
	_unequip.pressed.connect(func() -> void: Legacy.request("equip", {ability = ""}))
	ability_heading.add_child(_unequip)
	abilities.add_child(ability_heading)
	_ability_picker.add_theme_constant_override("h_separation", 12)
	_ability_picker.add_theme_constant_override("v_separation", 12)
	abilities.add_child(_ability_picker)
	abilities.add_child(_ability_hint)
	_ability_frame.add_child(abilities)
	sidebar.add_child(_ability_frame)
	content.add_child(sidebar)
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
		for i in 3:
			var n: Dictionary = LegacyDefs.branch_nodes(_branch, tier)[i]
			var card := PerkCard.new()
			card.perk = n
			card.position = Vector2(40 + (tier-1)*202, 104+i*184)
			card.size = Vector2(112,112)
			card.pressed.connect(func() -> void: inspect(str(n.id)))
			_canvas.add_child(card)
			_cards[n.id] = card
	_layout_tree.call_deferred()
	_title.text = str(branch.name)
	_description.text = str(branch.motto)
	refresh()

func inspect(id: String) -> void:
	_picked = id
	_detail_scroll.scroll_vertical = 0
	for card_id: String in _cards:
		_cards[card_id].inspected = card_id == id
		_cards[card_id].refresh()
	var n := LegacyDefs.node(id)
	_title.text = str(n.name)
	_description.text = str(n.description)
	_refresh_detail()

func refresh() -> void:
	if not is_node_ready(): return
	var state := Legacy.state
	_balance.text = "%d Legacy Points available" % Legacy.available()
	var selected: Array = state.get("selected", [])
	_canvas.selected = selected
	_canvas.queue_redraw()
	var next_tier := 1
	for id: String in selected:
		var n := LegacyDefs.node(id)
		if str(n.get("branch", "")) == _branch: next_tier = maxi(next_tier, int(n.tier)+1)
	for id: String in _cards:
		var card: PerkCard = _cards[id]
		card.chosen = selected.has(id)
		card.inspected = id == _picked
		card.muted = not card.chosen and LegacyDefs.selected_at(selected, _branch, int(card.perk.tier)) != ""
		# Progression, not affordability or an immutable past choice, drives the padlock.
		card.locked = int(card.perk.tier) > next_tier
		card.refresh()
	for id: String in _branch_buttons:
		_branch_buttons[id].set_pressed_no_signal(id==_branch)
	_refresh_abilities(selected)
	_refresh_detail()

func _refresh_abilities(selected: Array) -> void:
	var ids := LegacyRules.unlocked_abilities(selected)
	if ids != _ability_ids:
		_ability_ids.assign(ids)
		for child in _ability_picker.get_children():
			_ability_picker.remove_child(child)
			child.queue_free()
		_ability_buttons.clear()
		for ability: String in ids:
			var node: Dictionary = {}
			for id: String in selected:
				var n := LegacyDefs.node(id)
				if str(n.get("ability", "")) == ability: node = n; break
			var button := PerkCard.new()
			button.perk = node
			button.pixels = 76
			button.pressed.connect(func() -> void: Legacy.request("equip", {ability = ability}))
			_ability_picker.add_child(button)
			_ability_buttons[ability] = button
	var active := str(Legacy.state.get("active", ""))
	for ability: String in _ability_buttons:
		var button: PerkCard = _ability_buttons[ability]
		button.chosen = ability == active
		button.inspected = button.chosen
		button.disabled = Legacy.busy
		button.refresh()
	_unequip.visible = active != ""
	_unequip.disabled = Legacy.busy
	_ability_hint.text = "%s  [%s]" % [str(LegacyDefs.data().abilities[active].name), AppSettings.binding_text("legacy_ability")] if active != "" else "Choose an ability" if not ids.is_empty() else "Unlock an active ability"

func _refresh_detail() -> void:
	_status.text = Legacy.problem
	_status.visible = _status.text != ""
	_purchase.disabled = true
	_purchase.hide()
	_cost_icon.hide()
	_cost.hide()
	if _picked == "":
		_purchase_label.text = "Inspect a perk"
		_requirements.text = "Buying the next tier locks your earlier choice."
		return
	var selected: Array = Legacy.state.get("selected", [])
	var n := LegacyDefs.node(_picked)
	var problem := LegacyDefs.choice_error(selected, _picked, Legacy.available())
	var replacing := LegacyDefs.selected_at(selected, n.branch, int(n.tier)) != ""
	var owned := selected.has(_picked)
	var tier := int(n.tier)
	var child := LegacyDefs.selected_at(selected, n.branch, tier+1) != ""
	var prerequisite := tier == 1 or LegacyDefs.selected_at(selected, n.branch, tier-1) != ""
	if n.has("requires"): prerequisite = prerequisite and selected.has(str(n.requires))
	_purchase.visible = not owned and not child and prerequisite
	_purchase_label.text = "Chosen" if owned else "Change choice" if replacing else "Unlock"
	_cost_icon.visible = not owned and not replacing
	_cost.visible = _cost_icon.visible
	_cost.text = str(int(n.cost))
	_purchase.disabled = Legacy.busy or problem != ""
	_requirements.text = problem if problem != "" else "Free to change until you unlock the next tier." if replacing else "Account-wide perk"

func _unlocked(id: String) -> void:
	if not is_visible_in_tree() or not _cards.has(id): return
	var card: PerkCard = _cards[id]
	var burst := UnlockBurst.new()
	burst.position = card.position + card.size*.5
	burst.tint = _canvas.tint
	_canvas.add_child(burst)

func _layout_tree() -> void:
	var step := _canvas.step()
	for child in _canvas.get_children():
		if child is PerkCard:
			child.position.x = 40 + (int(child.perk.tier)-1)*step
		elif child.has_meta("legacy_tier"):
			child.position.x = 32 + (int(child.get_meta("legacy_tier"))-1)*step
	_canvas.queue_redraw()
