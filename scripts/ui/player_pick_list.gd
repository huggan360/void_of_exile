class_name PlayerPickList
extends PanelContainer
## The players under the mouse on a map (the minimap, the world map): one
## blurred glass panel listing "Lv N  Name" for each, and one Teleport button
## under them. The first row is picked; click another row to pick it.
## It stays open while the mouse rests on the players or on the panel, and
## fades shortly after it leaves both.

signal teleported

const GRACE := 0.35  # seconds the panel waits for the mouse to come over it

var _rows := VBoxContainer.new()
var _go := Button.new()
var _names: Array[String] = []
var _picked := ""
var _grace := 0.0
var _held := false


func _ready() -> void:
	top_level = true
	z_index = 60
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", UIStyle.flat(Color(UIStyle.BG, 0.6), Color.TRANSPARENT, 10, 8))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	_rows.add_theme_constant_override("separation", 2)
	column.add_child(_rows)
	_go.text = "Teleport"
	UIStyle.button_styles(_go)
	_go.add_theme_font_size_override("font_size", UIStyle.SIZE_SMALL)
	_go.focus_mode = Control.FOCUS_NONE
	_go.pressed.connect(_teleport)
	column.add_child(_go)
	hide()


## The mouse rests on these players ([id, name, x, z, level, class] each) at `anchor` (screen).
func offer(players: Array, anchor: Vector2) -> void:
	_held = true
	_grace = GRACE
	var names: Array[String] = []
	for e: Array in players: names.append(str(e[1]))
	if visible and names == _names: return
	_names = names
	if _picked not in names: _picked = names[0] if not names.is_empty() else ""
	for child in _rows.get_children(): child.queue_free()
	for e: Array in players:
		var row := Button.new()
		row.text = "Lv %d   %s" % [int(e[4]), str(e[1])]
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.flat = true
		row.focus_mode = Control.FOCUS_NONE
		row.custom_minimum_size = Vector2(170, 30)
		row.add_theme_font_override("font", UIStyle.font())
		row.add_theme_font_size_override("font_size", UIStyle.SIZE_SMALL)
		row.pressed.connect(_pick.bind(str(e[1])))
		_rows.add_child(row)
	_paint_rows()
	show()
	reset_size()
	_place.call_deferred(anchor)


## The mouse left the players: close unless it comes over the panel.
func release() -> void:
	_held = false


func close() -> void:
	_held = false
	_names.clear()
	hide()


func _place(anchor: Vector2) -> void:
	reset_size()
	var screen := get_viewport_rect().size
	var at := anchor + Vector2(16, -size.y * 0.5)
	if at.x + size.x > screen.x - 8: at.x = anchor.x - 16 - size.x
	global_position = at.clamp(Vector2(8, 8), screen - size - Vector2(8, 8))


func _process(delta: float) -> void:
	if not visible or _held: return
	if get_global_rect().grow(6).has_point(get_global_mouse_position()):
		_grace = GRACE
		return
	_grace -= delta
	if _grace <= 0.0: close()


func _pick(player_name: String) -> void:
	_picked = player_name
	_paint_rows()


func _paint_rows() -> void:
	for i in _rows.get_child_count():
		var row := _rows.get_child(i) as Button
		if row == null or i >= _names.size(): continue
		var on := _names[i] == _picked
		row.add_theme_color_override("font_color", UIStyle.ACCENT if on else UIStyle.TEXT)
		row.add_theme_color_override("font_hover_color", UIStyle.ACCENT if on else Color.WHITE)


func _teleport() -> void:
	if _picked != "" and Net.is_client() and Net.client != null:
		Net.client.send_action("map_tp", [_picked])
		teleported.emit()
	close()
