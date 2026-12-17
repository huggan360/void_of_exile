class_name InfusionPanel
extends VBoxContainer
## Compact green counterpart to the Divine set footer, sharing its header treatment.
var _heading := Label.new()
var _icon := TextureRect.new()
var _stats := Label.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	var header := PanelContainer.new()
	header.custom_minimum_size.y = 26
	header.add_theme_stylebox_override("panel", DivineSetPanel.header_style(UIStyle.ARTIFACT_COLOR))
	add_child(header)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	header.add_child(line)
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.custom_minimum_size = Vector2(16, 16)
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(_icon)
	_heading.add_theme_font_size_override("font_size", 14)
	_heading.add_theme_color_override("font_color", UIStyle.ARTIFACT_COLOR)
	line.add_child(_heading)
	_stats.add_theme_font_size_override("font_size", 14)
	_stats.add_theme_color_override("font_color", UIStyle.TEXT)
	add_child(_stats)
	for child in find_children("*", "Control", true, false): child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()

func show_infusion(item: Item) -> void:
	visible = item != null and Essences.is_essence(item.infusion)
	if not visible: return
	_heading.text = "Infused: " + Essences.item_name(item.infusion)
	_icon.texture = Items.make(item.infusion).icon()
	var lines := PackedStringArray()
	for stat: String in Essences.stats(item.infusion):
		lines.append("%+d %s" % [int(Essences.stats(item.infusion)[stat]), UIStyle.stat_name(stat)])
	_stats.text = "  ".join(lines)
