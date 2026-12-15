class_name KeyHelp
extends VBoxContainer
## The keys that matter right now, above the minimap: one small graphite
## glass card, a column of keycaps (KeyCap, the keys the player has actually
## bound) and what each does. Shown only while doing something particular
## (at the helm, at a cannon, on a line, in a lift, with a cup); hidden
## otherwise. Rows: [[keys, what]] or [[keys, what, mode]], a key "@action"
## naming an input action (its bound key is shown), anything else shown as
## written. Mode "hold" (a long press, its cap fills while held) or "tap"
## (tap again and again) marks the cap and adds a quiet word after the text.
const CAP := 22.0
var _shown := ""
var _card := PanelContainer.new()
var _grid := GridContainer.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_END
	var box := UIStyle.flat(UIStyle.SURFACE, Color.TRANSPARENT, UIStyle.BUTTON_RADIUS, 0)
	box.content_margin_left = 10
	box.content_margin_right = 14
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	_card.add_theme_stylebox_override("panel", box)
	_card.size_flags_horizontal = Control.SIZE_SHRINK_END
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 4)
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_grid)
	hide()

func set_rows(rows: Array) -> void:
	var key := str(rows)
	if key==_shown: return
	_shown = key
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	visible = not rows.is_empty()
	for row: Array in rows:
		var mode := str(row[2]) if row.size()>2 else "press"
		var caps := HBoxContainer.new()
		caps.add_theme_constant_override("separation", 3)
		caps.alignment = BoxContainer.ALIGNMENT_END
		caps.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for k: String in row[0]: caps.add_child(KeyCap.for_entry(k, mode, CAP))
		_grid.add_child(caps)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var what := UIStyle.label(str(row[1]), 17, UIStyle.TEXT)
		what.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.add_child(what)
		if mode!="press":
			var tag := UIStyle.label(mode.to_upper(), 13, UIStyle.TEXT_DIM)
			tag.add_theme_font_override("font", UIStyle.bold())
			tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			line.add_child(tag)
		_grid.add_child(line)

## The name of the key behind "@action" (as the player bound it), or `entry`.
static func key_name(entry: String) -> String:
	if not entry.begins_with("@"): return entry
	return AppSettings.binding_text(entry.substr(1))
