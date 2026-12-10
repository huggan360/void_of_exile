class_name StatBar
extends Control
## Smooth segmented resource rail with a delayed damage trail and crisp values.

const PX := PixelArt.SCALE
const SECTION_W := 6  # art pixels per section (inside the outline)
const GAP := 1
const VALUE_BOX := 30  # art pixels for the "87/100" box at the end
const RAIL_PAD := 1  # art pixels of stone rail around the sockets

var color := UIStyle.HP
var light := UIStyle.HP_LIGHT
var sections := 20
var section_h := 6  # art pixels
var icon_rows: PackedStringArray = []
var icon_palette := {}
var value := 100.0
var max_value := 100.0

var _shown := 100.0
var _ghost := 100.0
var _shine := -1.0
var _shine_timer := 0.0
var _label := Label.new()
var _value_pill := PanelContainer.new()
var _track := ColorRect.new()
var _material := ShaderMaterial.new()
var _caption := Label.new()


func _init(p_color: Color, p_light: Color, p_section_h := 6) -> void:
	color = p_color
	light = p_light
	section_h = p_section_h
	_resize()


func set_icon(rows: PackedStringArray, palette: Dictionary) -> void:
	icon_rows = rows
	icon_palette = palette
	_resize()


func _resize() -> void:
	var icon_w := 0 if icon_rows.is_empty() else icon_rows[0].length() + 2
	custom_minimum_size = Vector2((icon_w + sections * (SECTION_W + GAP) + 3 + VALUE_BOX) * PX,
			(maxi(maxi(section_h, icon_rows.size()), 7) + 2) * PX)


func _ready() -> void:
	_material.shader=preload("res://shaders/resource_bar.gdshader")
	_track.material=_material
	_track.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(_track)
	resized.connect(_layout_track)
	_layout_track()
	_value_pill.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_value_pill.offset_top = -(section_h + 2 + RAIL_PAD * 2) * PX * 0.5
	_value_pill.offset_bottom = (section_h + 2 + RAIL_PAD * 2) * PX * 0.5
	_value_pill.offset_left = -VALUE_BOX * PX
	_value_pill.add_theme_stylebox_override("panel", _pill_style())
	_value_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_value_pill)
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UIStyle.text(_label, UIStyle.SIZE_SMALL, UIStyle.TEXT)
	_label.add_theme_constant_override("outline_size",1)
	_label.add_theme_color_override("font_outline_color",Color(0,0,0,.65))
	_label.add_theme_font_override("font", UIStyle.bold())
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_value_pill.add_child(_label)
	# A small caption above the bar when it stands for something else (hull, boost, jetpack).
	_caption.position = Vector2(0, -PX * 7)
	UIStyle.text(_caption, UIStyle.SIZE_SMALL, UIStyle.GOLD)
	_caption.add_theme_font_override("font", UIStyle.bold())
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.hide()
	add_child(_caption)


## New colours and a caption ("" hides it); cheap when nothing changes.
func restyle(p_color: Color, p_light: Color, caption: String) -> void:
	_caption.text = caption
	_caption.visible = caption != ""
	if p_color == color and p_light == light: return
	color = p_color
	light = p_light
	_value_pill.add_theme_stylebox_override("panel", _pill_style())
	queue_redraw()


func _pill_style() -> StyleBox:
	return StyleBoxEmpty.new()

func _layout_track() -> void:
	var icon_width := 0.0 if icon_rows.is_empty() else float((icon_rows[0].length()+2)*PX)
	var h := float(section_h*PX)
	_track.position=Vector2(icon_width,(size.y-h)*.5)
	_track.size=Vector2(float((sections*(SECTION_W+GAP)-GAP)*PX),h)
	_material.set_shader_parameter("bar_size",_track.size)

func set_values(p_value: float, p_max: float) -> void:
	value = clampf(p_value, 0.0, p_max)
	max_value = p_max
	_label.text = "%d/%d" % [ceili(value), int(max_value)]


func _process(delta: float) -> void:
	_shown = move_toward(_shown, value, maxf(1.0, absf(value - _shown)) * delta * 12.0)
	_ghost = _shown if _ghost < _shown else move_toward(_ghost, _shown, max_value * delta * 0.5)
	_shine_timer -= delta
	if _shine_timer <= 0.0:
		_shine_timer = 3.5
		_shine = 0.0
	if _shine >= 0.0:
		_shine += delta * 30.0  # sections per second
		if _shine > sections + 3:
			_shine = -1.0
	_material.set_shader_parameter("progress",_shown/maxf(1,max_value))
	_material.set_shader_parameter("trail",_ghost/maxf(1,max_value))
	_material.set_shader_parameter("fill_color",color)
	_material.set_shader_parameter("highlight_color",light)
	_material.set_shader_parameter("shine",_shine/float(sections) if _shine>=0 else -1.0)
	queue_redraw()


func _draw() -> void:
	if icon_rows.is_empty(): return
	var y := floorf((size.y/PX-float(icon_rows.size()))*.5)*PX
	PixelArt.draw_rows(self,Vector2(0,y),icon_rows,icon_palette)
