class_name LegacyCounter
extends Button
signal open_requested
var _art := TextureRect.new()
var _number := UIStyle.heading("0", 28, UIStyle.LEGACY)

func _ready() -> void:
	flat = true
	tooltip_text = "Legacy Points - spend them in your Legacy tree (U)"
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	custom_minimum_size = Vector2(90, 38)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 7)
	_art.texture = LegacyArt.points_icon()
	_art.custom_minimum_size = Vector2(34, 34)
	_art.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_art)
	_number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_number)
	add_child(row)
	pressed.connect(func() -> void: open_requested.emit())
	Legacy.changed.connect(refresh)
	refresh()

func refresh() -> void:
	_number.text = str(Legacy.available())
	_number.add_theme_color_override("font_color", UIStyle.LEGACY if Legacy.available() > 0 else UIStyle.TEXT_DIM)
	_art.modulate = Color.WHITE if Legacy.available() > 0 else Color(.6, .6, .6)
