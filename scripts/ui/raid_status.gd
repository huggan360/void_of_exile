class_name RaidStatus
extends Control
## Inside a raid: a small glass pill at the top centre with one mark per ward (lit or
## out) and a short line: how many still burn, all out, or that the place is awake.

var world: RaidWorld
var _pill := PanelContainer.new()
var _marks := Control.new()
var _line: Label


static func refresh(p_world: RaidWorld) -> void:
	if not is_instance_valid(p_world) or not p_world.is_inside_tree(): return
	var tree := p_world.get_tree()
	var status: RaidStatus = tree.get_first_node_in_group("raid_status") as RaidStatus
	if status == null:
		status = RaidStatus.new()
		status.world = p_world
		GameScreen.mount(p_world, status, 12)
	status.world = p_world
	status._update()


func _ready() -> void:
	add_to_group("raid_status")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UIStyle.theme()
	var box := UIStyle.flat(Color(UIStyle.BG_LIGHT, 0.88), Color.TRANSPARENT, 16, 8)
	box.content_margin_left = 16
	box.content_margin_right = 18
	_pill.add_theme_stylebox_override("panel", box)
	_pill.set_meta("ui_glass", true)
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.anchor_left = 0.5
	_pill.anchor_right = 0.5
	_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pill.offset_top = 14
	add_child(_pill)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.add_child(row)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	row.add_child(_marks)
	_line = UIStyle.label("", UIStyle.SIZE_SMALL, UIStyle.TEXT)
	row.add_child(_line)


func _update() -> void:
	if not is_instance_valid(world): return
	var site := world.site
	var burning := world.lit_count()
	_marks.custom_minimum_size = Vector2(world.wards.size() * 16, 18)
	if world.woken:
		_line.text = "%s is awake" % str(world.definition.name)
		_line.add_theme_color_override("font_color", Color("ff7a6a"))
	elif burning == 0:
		_line.text = "Every %s is out" % str(site.get("ward", "ward")).to_lower()
		_line.add_theme_color_override("font_color", UIStyle.ACCENT)
	else:
		_line.text = "%d %s %s" % [burning, str(site.get("wards", "wards")) if burning > 1 else str(site.get("ward", "ward")).to_lower(), "burn" if burning > 1 else "burns"]
		_line.add_theme_color_override("font_color", UIStyle.TEXT)
	_marks.queue_redraw()


## A small diamond per ward: filled in the place's colour while it burns.
func _draw_marks() -> void:
	if not is_instance_valid(world): return
	var tint: Color = world.site.get("color", Color.WHITE)
	var i := 0
	for w: Dictionary in world.wards:
		var c := Vector2(8 + i * 16, 9)
		var shape := PackedVector2Array([c + Vector2(0, -6), c + Vector2(5, 0), c + Vector2(0, 6), c + Vector2(-5, 0)])
		if world.lit.has(int(w.index)):
			_marks.draw_colored_polygon(shape, tint)
		else:
			shape.append(shape[0])
			_marks.draw_polyline(shape, Color(UIStyle.TEXT_DIM, 0.6), 1.5, true)
		i += 1


func _process(_delta: float) -> void:
	if not is_instance_valid(world): queue_free()
