class_name GameScreen
extends Control
## A full-screen menu in the game's glass style (the House screen, the Market):
## a top bar with a title and money, a rail of categories on the left, each
## with its own colour and icon, and the chosen page on the right. Subclasses
## fill `cats` and draw their pages in _render(). Rebuilds wait for the next
## frame, never inside a button's own signal (freeing a button there crashes).

## [{id, name, color, blurb}]
var cats: Array = []
var page := ""
var stats: PlayerStats
var emblem_icon := "home"
## A fellowship screen: pressed categories, main buttons, chips and the
## emblem are fellowship red instead of the character's lime.
var fellowship := false
## Walking further than this from `_anchor` closes the screen.
var reach := 9.0
var _anchor: Node3D
var _rail := VBoxContainer.new()
var _rail_buttons := {}
var _header_bar := ColorRect.new()
var _header_title := UIStyle.heading("", 44, UIStyle.TEXT)
var _header_blurb := UIStyle.label("", 18, UIStyle.TEXT_DIM)
var _scroll := ScrollContainer.new()
var _content := VBoxContainer.new()
var _wide := VBoxContainer.new()  # pages that fill the space without a scroll
var _status := UIStyle.label("", 17, UIStyle.TEXT_DIM)
var _status_time := 0.0
var _title := UIStyle.heading("", 40, UIStyle.TEXT)
var _subtitle := UIStyle.label("", 18, UIStyle.TEXT_DIM)
var _subtitle_row := HBoxContainer.new()
var _money_row := HBoxContainer.new()
var _help_button: HelpButton
var _help_card: PanelContainer
var _dirty := true
var _keep_scroll := 0
var _request: FellowshipRequest
var _force := true
var _last_signature := ""
var _locked_player: Node
static var _hud_hidden := 0


## Puts a full-screen control on its own layer that scales with the GUI
## size setting like the HUD, freed with the control.
static func mount(host: Node, screen: Control, layer_index := 30) -> void:
	var layer := ResponsiveUILayer.new()
	layer.readable = true
	layer.layer = layer_index
	host.add_child(layer)
	layer.make_ui_root().add_child(screen)
	screen.tree_exited.connect(layer.queue_free)


func accent() -> Color:
	return UIStyle.FELLOWSHIP if fellowship else UIStyle.ACCENT


func cat(id: String) -> Dictionary:
	for c: Dictionary in cats:
		if c.id == id: return c
	return cats[0] if not cats.is_empty() else {id = "", name = "", color = UIStyle.ACCENT, blurb = ""}


# --- To fill in ---------------------------------------------------------------------------------

## Draw page `id` into _content (or _wide for a wide page).
func _render(_id: String) -> void: pass
## A count shown on the rail button.
func _badge(_id: String) -> int: return 0
## Pages that fill the space instead of scrolling.
func _is_wide(_id: String) -> bool: return false
## Close for reasons of the subclass (left the fellowship...).
func _should_close() -> bool: return false
## Title, subtitle and money in the top bar.
func _refresh_top() -> void: pass
## What the page shows, as text; the page is only rebuilt when it changes
## (so an answer that changes nothing visible doesn't flash it). "" = always.
func _signature() -> String: return ""
## How page `id` works, as a few short lines (bold words with [b]...[/b]).
## Shown by the "?" in the bottom right corner; none, no button.
func _help(_id: String) -> Array: return []


# --- The shell ----------------------------------------------------------------------------------

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIStyle.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Menus free the mouse in first person and over the shoulder (Hud sets
	# player.ui_blocked while one of the group is open).
	add_to_group("cursor_ui")
	if fellowship:
		_request = FellowshipRequest.new()
		add_child(_request)
		_request.finished.connect(refresh)
		Account.changed.connect(refresh)
		Account.dots_changed.connect(func(_total: int, _gained: int, _source: String) -> void: refresh())
		if stats: stats.changed.connect(refresh)
	var back := Backdrop.new()
	back.glow = accent()
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]: margin.add_theme_constant_override("margin_" + side, 40)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 84)  # room for the "?"
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	margin.add_child(column)
	column.add_child(_top_bar())
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 28)
	column.add_child(body)
	_rail.custom_minimum_size.x = 230
	_rail.add_theme_constant_override("separation", 8)
	_rail.visible = cats.size() > 1  # one page needs no rail
	body.add_child(_rail)
	for c: Dictionary in cats:
		var b := RailButton.new(c)
		b.fill = accent() if fellowship else c.color
		b.pressed.connect(func() -> void: show_page(c.id))
		_rail.add_child(b)
		_rail_buttons[c.id] = b
	var main := VBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation", 10)
	body.add_child(main)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	main.add_child(head)
	_header_bar.custom_minimum_size = Vector2(6, 0)
	head.add_child(_header_bar)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(titles)
	titles.add_child(_header_title)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main.add_child(_scroll)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 16)
	_scroll.add_child(_content)
	_wide.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wide.add_theme_constant_override("separation", 12)
	_wide.visible = false
	main.add_child(_wide)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	main.add_child(_status)
	_help_button = HelpButton.new()
	_help_button.anchor_left = 1.0
	_help_button.anchor_top = 1.0
	_help_button.anchor_right = 1.0
	_help_button.anchor_bottom = 1.0
	_help_button.offset_left = -96
	_help_button.offset_top = -74
	_help_button.offset_right = -40
	_help_button.offset_bottom = -18
	_help_button.pressed.connect(_toggle_help)
	add_child(_help_button)
	var player := get_tree().get_first_node_in_group("local_player")
	if player and "input_locked" in player and not player.input_locked:
		player.input_locked = true
		_locked_player = player
	# The HUD would show through the dim (bars, minimap): it waits underneath.
	var hud: Variant = _hud()
	if hud:
		_hud_hidden += 1
		hud.visible = false
	GameAudio.play("ui.open", Vector3.INF, {cooldown = 0.2})
	show_page(page if page != "" else str(cats[0].id))
	UIStyle.reveal(margin)


func _hud() -> CanvasLayer:
	var main := get_tree().root.get_node_or_null("Main")
	var hud: Variant = main.get("hud") if main else null
	return hud as CanvasLayer if hud is CanvasLayer else null


func _exit_tree() -> void:
	if is_instance_valid(_locked_player): _locked_player.input_locked = false
	var hud := _hud()
	if hud:
		_hud_hidden = maxi(0, _hud_hidden - 1)
		if _hud_hidden == 0: hud.visible = true


func _top_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 18)
	var emblem := Emblem.new(emblem_icon)
	emblem.color = accent()
	bar.add_child(emblem)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", -4)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(_title)
	_subtitle_row.add_theme_constant_override("separation", 14)
	_subtitle_row.add_child(_subtitle)
	names.add_child(_subtitle_row)
	bar.add_child(names)
	_money_row.add_theme_constant_override("separation", 18)
	bar.add_child(_money_row)
	var close := UIStyle.button("Close   Esc")
	close.custom_minimum_size = Vector2(150, 46)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(_close)
	bar.add_child(close)
	return bar


## A small box in the top bar: a caption over an amount.
func add_money(title: String, counter: HBoxContainer) -> void:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIStyle.framed(10))
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	box.add_child(column)
	column.add_child(UIStyle.label(title, 13, UIStyle.TEXT_DIM))
	column.add_child(counter)
	_money_row.add_child(box)


func _close() -> void:
	GameAudio.play("ui.close", Vector3.INF, {cooldown = 0.12})
	queue_free()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		# A dialog on top closes first (it handles its own Esc).
		for child in get_children():
			if child is UIModal: return
		get_viewport().set_input_as_handled()
		if is_instance_valid(_help_card):
			_close_help()
			return
		_close()
	elif event is InputEventMouseButton and event.pressed and is_instance_valid(_help_card):
		# A click anywhere else puts the help away.
		var at: Vector2 = (event as InputEventMouseButton).position
		if not _help_card.get_global_rect().has_point(at) and not _help_button.get_global_rect().has_point(at):
			_close_help()


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("local_player") as Node3D
	if _should_close() or (is_instance_valid(_anchor) and player and player.global_position.distance_to(_anchor.global_position) > reach):
		_close()
		return
	if _status_time > 0.0:
		_status_time -= delta
		if _status_time <= 0.0: _status.text = ""
	if _dirty:
		_dirty = false
		var sig := _signature()
		if _force or sig == "" or sig != _last_signature:
			_force = false
			_last_signature = sig
			_rebuild()
			if _request:
				_request.hold_buttons(_content)
				_request.hold_buttons(_wide)


## A line under the page that fades after a while.
func say(text: String, color := UIStyle.TEXT_DIM) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", color)
	_status_time = 6.0


func show_page(which: String) -> void:
	page = which
	_keep_scroll = 0
	_scroll.scroll_vertical = 0
	_force = true
	_dirty = true


func refresh() -> void:
	_dirty = true


## Sends a fellowship request and greys the page's buttons until the answer
## (no button looks usable while the old page still shows).
func _send_op(op: String, args: Dictionary) -> bool:
	if not Net.is_client():
		say("This only works online.", UIStyle.BAD)
		return false
	if not _request or not _request.send(op, args): return false
	_request.hold_buttons(_content)
	_request.hold_buttons(_wide)
	return true


func _rebuild() -> void:
	var keep := _scroll.scroll_vertical if _keep_scroll < 0 else _keep_scroll
	_keep_scroll = -1
	# Hold the page's height while it is rebuilt, so the scroll doesn't jump
	# to the top and back for a frame.
	_content.custom_minimum_size.y = _content.size.y if keep > 0 else 0.0
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	var wide := _is_wide(page)
	if wide:
		for c in _wide.get_children():
			_wide.remove_child(c)
			c.queue_free()
	_refresh_top()
	var c := cat(page)
	_header_bar.color = c.color
	_header_title.text = str(c.name).to_upper()
	_header_title.add_theme_color_override("font_color", c.color)
	_header_title.get_parent().get_parent().visible = false  # the rail shows the page
	_subtitle.visible = _subtitle.text != ""
	_help_button.visible = not _help(page).is_empty()
	_help_button.color = c.color
	_help_button.queue_redraw()
	if is_instance_valid(_help_card): _close_help()
	for id: String in _rail_buttons:
		var b: RailButton = _rail_buttons[id]
		b.selected = id == page
		b.badge = _badge(id)
		b.queue_redraw()
	_scroll.visible = not wide
	_wide.visible = wide
	_render(page)
	_restore.call_deferred(keep)


# --- The "?" help ------------------------------------------------------------------------------

func _toggle_help() -> void:
	if is_instance_valid(_help_card):
		_close_help()
		return
	GameAudio.play("ui.click", Vector3.INF, {cooldown = 0.05})
	var c := cat(page)
	_help_card = PanelContainer.new()
	var box := UIStyle.flat(Color(UIStyle.BG_LIGHT, 0.98), Color.TRANSPARENT, 10, 22)
	box.border_width_top = 4
	box.border_color = c.color
	box.shadow_color = Color(0, 0, 0, 0.4)
	box.shadow_size = 16
	_help_card.add_theme_stylebox_override("panel", box)
	_help_card.set_meta("ui_glass", true)
	_help_card.z_index = 110
	_help_card.anchor_left = 1.0
	_help_card.anchor_top = 1.0
	_help_card.anchor_right = 1.0
	_help_card.anchor_bottom = 1.0
	_help_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_help_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_help_card.offset_right = -40
	_help_card.offset_bottom = -86
	_help_card.custom_minimum_size.x = 440
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_help_card.add_child(column)
	column.add_child(UIStyle.heading("HOW IT WORKS", 26, c.color))
	for line: Variant in _help(page):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		column.add_child(row)
		var mark := ColorRect.new()
		mark.color = c.color
		mark.custom_minimum_size = Vector2(10, 3)
		mark.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var pad := MarginContainer.new()
		pad.add_theme_constant_override("margin_top", 11)
		pad.add_child(mark)
		row.add_child(pad)
		var text := RichTextLabel.new()
		text.bbcode_enabled = true
		text.fit_content = true
		text.scroll_active = false
		text.custom_minimum_size.x = 380
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_theme_font_override("normal_font", UIStyle.font())
		text.add_theme_font_override("bold_font", UIStyle.bold())
		for key: String in ["normal_font_size", "bold_font_size"]: text.add_theme_font_size_override(key, 17)
		text.add_theme_color_override("default_color", UIStyle.TEXT)
		text.text = TextMarkup.to_bbcode(str(line))
		row.add_child(text)
	add_child(_help_card)
	UIStyle.reveal(_help_card)


func _close_help() -> void:
	if is_instance_valid(_help_card): _help_card.queue_free()
	_help_card = null


func _restore(v: int) -> void:
	if not is_inside_tree(): return
	_scroll.scroll_vertical = v
	_content.custom_minimum_size.y = 0.0


# --- Small builders ---------------------------------------------------------------------------

func _section(text: String, color: Color) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var bar := ColorRect.new()
	bar.color = color
	bar.custom_minimum_size = Vector2(16, 3)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	row.add_child(UIStyle.heading(text, 22, color))
	return row


## A divider between tiers or levels: "TIER 2" in the tier's colour and a
## thin line in it across the page; `note` (e.g. "Your house") after it.
func _tier_divider(n: int, word := "TIER", note := "") -> Control:
	var color := FellowshipUI.tier_color(n)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(UIStyle.heading("%s %d" % [word, n], 24, color))
	if note != "":
		var l := UIStyle.label(note, 15, UIStyle.TEXT_DIM)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)
	var line := ColorRect.new()
	line.color = Color(color, 0.45)
	line.custom_minimum_size.y = 2
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(line)
	return row


func _line(text: String) -> Label:
	var l := UIStyle.label(text, 16, UIStyle.TEXT_DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _card(color: Color) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.framed(20))
	_content.add_child(panel)
	var edge := HBoxContainer.new()
	edge.add_theme_constant_override("separation", 18)
	panel.add_child(edge)
	var bar := ColorRect.new()
	bar.color = color
	bar.custom_minimum_size.x = 4
	edge.add_child(bar)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edge.add_child(column)
	return column


func _flow() -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 16)
	flow.add_theme_constant_override("v_separation", 16)
	_content.add_child(flow)
	return flow


func _tag(text: String, color: Color) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIStyle.flat(Color(color, 0.18), Color.TRANSPARENT, 4, 4))
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var l := UIStyle.label(text, 13, color)
	box.add_child(l)
	return box


func _chip(text: String, on: bool, color: Color) -> Button:
	if fellowship: color = accent()
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_pressed = on
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 40)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var normal := UIStyle.flat(Color(UIStyle.CONTROL_SURFACE), Color.TRANSPARENT, UIStyle.BUTTON_RADIUS, 8)
	normal.content_margin_left = 18
	normal.content_margin_right = 18
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(color, 0.28)
	var down := normal.duplicate() as StyleBoxFlat
	down.bg_color = color
	down.skew = Vector2(-0.18, 0)
	for state: String in ["normal", "disabled"]: b.add_theme_stylebox_override(state, normal)
	b.add_theme_stylebox_override("hover", hover)
	for state: String in ["pressed", "hover_pressed"]: b.add_theme_stylebox_override(state, down)
	b.add_theme_stylebox_override("focus", UIStyle.focus_box())
	b.add_theme_font_override("font", UIStyle.bold())
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_color_override("font_color", UIStyle.TEXT)
	b.add_theme_color_override("font_hover_color", UIStyle.TEXT)
	for state: String in ["font_pressed_color", "font_hover_pressed_color"]: b.add_theme_color_override(state, UIStyle.BG)
	b.add_theme_color_override("font_disabled_color", Color(UIStyle.TEXT_DIM, 0.4))
	return b


func _button(caption: String, action: Callable, skin := "stone", enabled := true, reason := "") -> Button:
	var b := UIStyle.button(caption)
	b.custom_minimum_size = Vector2(maxf(130, caption.length() * 11 + 44), 42)
	b.focus_mode = Control.FOCUS_NONE
	if skin == "primary" and fellowship: skin = "fellowship"
	if skin != "stone": UIStyle.button_styles(b, skin)
	b.disabled = not enabled
	if not enabled: b.tooltip_text = reason
	b.pressed.connect(func() -> void:
		GameAudio.play("ui.click", Vector3.INF, {cooldown = 0.05})
		action.call())
	return b


## A dialog over the screen, with the page behind it dimmed further (the
## glass would otherwise let busy cards read through).
func _modal(title: String, width: float) -> UIModal:
	var d := UIModal.new(title, width)
	d.z_index = 120
	if title != "" and d.body.get_child_count() > 0:
		(d.body.get_child(0) as Label).add_theme_color_override("font_color", accent())
	(d.get_child(0) as ColorRect).color = Color(0.02, 0.03, 0.03, 0.8)
	var card := UIStyle.flat(Color(UIStyle.BG_LIGHT, 0.97), Color.TRANSPARENT, 10, 28)
	card.shadow_color = Color(0, 0, 0, 0.35)
	card.shadow_size = 18
	d.panel.add_theme_stylebox_override("panel", card)
	d.panel.set_meta("ui_glass", true)  # solid: no glass layer on top
	return d


func _confirm(title: String, message: String, action: Callable) -> void:
	var d := _modal(title, 520)
	d.z_index = 130
	var l := UIStyle.label(message, 18)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 480
	d.body.add_child(l)
	var ok := UIModal.button("Confirm", func() -> void:
		d.close()
		action.call())
	UIStyle.button_styles(ok, "fellowship" if fellowship else "primary")
	d.buttons([UIModal.button("Cancel", d.close), ok])
	add_child(d)


# --- Drawn pieces -----------------------------------------------------------------------------

## The dark backdrop: the world dimmed with a soft glow from the top left.
class Backdrop:
	extends Control
	var glow := UIStyle.ACCENT
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.045, 0.055, 0.058, 0.95))
		var steps := 24
		for i in steps:
			var t := float(i) / steps
			draw_circle(Vector2(size.x * 0.12, -size.y * 0.1), size.x * (0.9 - t * 0.8), Color(glow, 0.005))


## The screen's icon beside its title.
class Emblem:
	extends Control
	var icon := "home"
	var color := UIStyle.ACCENT
	func _init(p_icon := "home") -> void:
		icon = p_icon
		custom_minimum_size = Vector2(64, 64)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := size * 0.5
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -26), c + Vector2(26, 0), c + Vector2(0, 26), c + Vector2(-26, 0)]), Color(color, 0.16))
		GameScreen.draw_icon(self, icon, c, 18.0, color)


## The round "?" in the bottom right corner.
class HelpButton:
	extends Button
	var color := UIStyle.FELLOWSHIP
	func _init() -> void:
		flat = true
		focus_mode = Control.FOCUS_NONE
		tooltip_text = "How it works"
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 2.0
		var hover := is_hovered()
		draw_circle(c, r, color if hover else Color(UIStyle.CONTROL_SURFACE))
		draw_arc(c, r, 0, TAU, 40, color, 2.5, true)
		var font := UIStyle.heading_font()
		var w := font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
		draw_string(font, c + Vector2(-w * 0.5, 11), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 32, UIStyle.BG if hover else color)


## One category on the rail: its icon in its colour, a full fill when chosen.
class RailButton:
	extends Button
	var def := {}
	var fill := UIStyle.ACCENT
	var selected := false
	var badge := 0
	func _init(p_def: Dictionary) -> void:
		def = p_def
		flat = true
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(230, 58)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
	func _draw() -> void:
		var color: Color = def.color
		var hover := is_hovered()
		var box := UIStyle.flat(fill if selected else Color(fill, 0.14) if hover else Color(UIStyle.CONTROL_SURFACE), Color.TRANSPARENT, UIStyle.BUTTON_RADIUS, 0)
		if selected or hover: box.skew = Vector2(-0.18, 0)
		draw_style_box(box, Rect2(Vector2.ZERO, size))
		var ink := UIStyle.BG if selected else color
		GameScreen.draw_icon(self, str(def.get("icon", def.id)), Vector2(34, size.y * 0.5), 12.0, ink)
		draw_string(UIStyle.heading_font(), Vector2(62, size.y * 0.5 + 10), str(def.name).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, UIStyle.BG if selected else UIStyle.TEXT)
		if badge > 0:
			var at := Vector2(size.x - 26, size.y * 0.5)
			draw_circle(at, 12, FellowshipUI.READY_COLOR)
			draw_string(UIStyle.bold(), at + Vector2(-12, 6), str(badge), HORIZONTAL_ALIGNMENT_CENTER, 24, 16, UIStyle.BG)


## Simple line icons for the categories, drawn around `c` with radius `r`.
static func draw_icon(ci: CanvasItem, id: String, c: Vector2, r: float, color: Color) -> void:
	var w := maxf(2.0, r * 0.18)
	match id:
		"home":
			ci.draw_polyline(PackedVector2Array([c + Vector2(-r, -r * 0.05), c + Vector2(0, -r), c + Vector2(r, -r * 0.05)]), color, w, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.72, -r * 0.3), c + Vector2(-r * 0.72, r), c + Vector2(r * 0.72, r), c + Vector2(r * 0.72, -r * 0.3)]), color, w, true)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.2, r * 0.3), Vector2(r * 0.4, r * 0.7)), color)
		"shop":
			ci.draw_rect(Rect2(c + Vector2(-r * 0.85, -r * 0.35), Vector2(r * 1.7, r * 1.35)), color, false, w)
			ci.draw_arc(c + Vector2(0, -r * 0.35), r * 0.45, PI, TAU, 12, color, w, true)
		"upgrades":
			for k in 2:
				var y := c.y + r * 0.1 + k * r * 0.65 - r * 0.5
				ci.draw_polyline(PackedVector2Array([Vector2(c.x - r * 0.8, y + r * 0.45), Vector2(c.x, y - r * 0.35), Vector2(c.x + r * 0.8, y + r * 0.45)]), color, w, true)
		"planner":
			for i in 2:
				for j in 2:
					var cell := Rect2(c + Vector2(-r + i * r * 1.1, -r + j * r * 1.1), Vector2(r * 0.9, r * 0.9))
					if i == j: ci.draw_rect(cell, color)
					else: ci.draw_rect(cell, color, false, w)
		"research":
			ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.3, -r), c + Vector2(-r * 0.3, -r * 0.2), c + Vector2(-r * 0.9, r), c + Vector2(r * 0.9, r), c + Vector2(r * 0.3, -r * 0.2), c + Vector2(r * 0.3, -r)]), color, w, true)
			ci.draw_line(c + Vector2(-r * 0.5, -r), c + Vector2(r * 0.5, -r), color, w, true)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.62, r * 0.45), c + Vector2(r * 0.62, r * 0.45), c + Vector2(r * 0.82, r * 0.92), c + Vector2(-r * 0.82, r * 0.92)]), color)
		"treasury":
			for k in 3:
				var y := c.y + r * 0.7 - k * r * 0.55
				var bar := Rect2(Vector2(c.x - r * 0.8, y - r * 0.22), Vector2(r * 1.6, r * 0.44))
				if k == 2: ci.draw_rect(bar, color)
				else: ci.draw_rect(bar, color, false, w)
		"browse":
			ci.draw_circle(c + Vector2(-r * 0.2, -r * 0.2), r * 0.62, color, false, w, true)
			ci.draw_line(c + Vector2(r * 0.25, r * 0.25), c + Vector2(r * 0.9, r * 0.9), color, w * 1.4, true)
		"sell":
			ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.9, -r * 0.5), c + Vector2(r * 0.3, -r * 0.5), c + Vector2(r * 0.95, 0), c + Vector2(r * 0.3, r * 0.5), c + Vector2(-r * 0.9, r * 0.5), c + Vector2(-r * 0.9, -r * 0.5)]), color, w, true)
			ci.draw_circle(c + Vector2(r * 0.3, 0), r * 0.14, color)
		"listings":
			for k in 3:
				var y := c.y - r * 0.6 + k * r * 0.6
				ci.draw_circle(Vector2(c.x - r * 0.75, y), r * 0.14, color)
				ci.draw_line(Vector2(c.x - r * 0.4, y), Vector2(c.x + r * 0.9, y), color, w, true)
		"market":
			ci.draw_line(c + Vector2(0, -r), c + Vector2(0, r * 0.8), color, w, true)
			ci.draw_line(c + Vector2(-r * 0.9, -r * 0.55), c + Vector2(r * 0.9, -r * 0.55), color, w, true)
			for side: float in [-1.0, 1.0]:
				ci.draw_arc(c + Vector2(side * r * 0.75, -r * 0.05), r * 0.32, 0.0, PI, 10, color, w, true)
			ci.draw_line(c + Vector2(-r * 0.45, r * 0.85), c + Vector2(r * 0.45, r * 0.85), color, w, true)
		"pets":
			ci.draw_circle(c + Vector2(0, r * 0.35), r * 0.5, color)
			for k in 4:
				var at: Vector2 = [Vector2(-0.78, -0.2), Vector2(-0.3, -0.75), Vector2(0.3, -0.75), Vector2(0.78, -0.2)][k]
				ci.draw_circle(c + at * r, r * 0.22, color)
		"style":
			ci.draw_circle(c + Vector2(-r * 0.15, -r * 0.05), r * 0.85, color, false, w, true)
			for k in 3:
				ci.draw_circle(c + Vector2(-r * 0.15, -r * 0.05) + Vector2.from_angle(-2.4 + k * 0.9) * r * 0.45, r * 0.16, color)
			ci.draw_circle(c + Vector2(r * 0.35, r * 0.4), r * 0.22, color)


## A thumbnail on a soft tinted plate.
class Thumb:
	extends Control
	var texture: Texture2D
	var color := Color.WHITE
	var dim := false
	func _init(p_texture: Texture2D, p_color: Color) -> void:
		texture = p_texture
		color = p_color
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		draw_style_box(UIStyle.flat(Color(color, 0.08), Color.TRANSPARENT, 6, 0), Rect2(Vector2.ZERO, size))
		if texture == null: return
		var s := minf(size.x, size.y) - 12.0
		var rect := Rect2((size - Vector2(s, s)) * 0.5, Vector2(s, s))
		draw_texture_rect(texture, rect, false, Color(1, 1, 1, 0.45) if dim else Color.WHITE)


## A colour swatch with its name and what it costs.
