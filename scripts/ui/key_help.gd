class_name KeyHelp
extends VBoxContainer
## The keys that matter right now, above the minimap: each row a few plain
## words and the keycaps (KeyCap, the keys the player has actually bound).
## Shown only while doing something particular (at the helm, at a cannon, on
## a line, with a cup); hidden otherwise. Rows: [[keys, what]] or
## [[keys, what, mode]], a key "@action" naming an input action (its bound
## key is shown), anything else shown as written. Mode "hold" (its cap
## carries the track that fills while held) or "tap". Kept small and quiet:
## no box behind it, short words, right-aligned.
const CAP := 22.0
var _shown := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	alignment = BoxContainer.ALIGNMENT_END
	hide()

func set_rows(rows: Array) -> void:
	var key := str(rows)
	if key==_shown: return
	_shown = key
	for child in get_children():
		remove_child(child)
		child.queue_free()
	visible = not rows.is_empty()
	for row: Array in rows:
		var mode := str(row[2]) if row.size()>2 else "press"
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 4)
		line.alignment = BoxContainer.ALIGNMENT_END
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var what := UIStyle.label(str(row[1]), UIStyle.SIZE_SMALL, UIStyle.TEXT)
		what.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		what.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		what.add_theme_constant_override("outline_size", 4)
		line.add_child(what)
		var gap := Control.new()
		gap.custom_minimum_size.x = 4
		line.add_child(gap)
		for k: String in row[0]: line.add_child(KeyCap.for_entry(k, mode, CAP))
		add_child(line)

## The name of the key behind "@action" (as the player bound it), or `entry`.
static func key_name(entry: String) -> String:
	if not entry.begins_with("@"): return entry
	return AppSettings.binding_text(entry.substr(1))
