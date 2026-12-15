class_name InteractionPrompt
extends Control
## The small prompt for everyday things (InteractionCard.small): a lime dot
## in a gray glass ring on the thing itself, and just beside the player, on
## the thing's side, a small glass box with the key and what it does ("Sit").
## A hold action shows its keycap track, and the dot's ring fills with it.
## Several options turn the box into a short list on the player: the picked
## one larger with its key, the rest quiet (the mouse wheel picks).
const GAP := 46.0  # from the player's middle to the box
var card: InteractionCard
var player: Player
var _marker := Panel.new()
var _box := PanelContainer.new()
var _rows := VBoxContainer.new()
var _target: InteractionTarget
var _built := ""
var _side := 1.0
var _clock := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.size = Vector2(24, 24)
	_marker.pivot_offset = _marker.size*0.5
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.add_theme_stylebox_override("panel", UIStyle.flat(UIStyle.SURFACE, Color.TRANSPARENT, 12, 0))
	_marker.draw.connect(_draw_dot)
	_marker.hide()
	add_child(_marker)
	var box := UIStyle.flat(UIStyle.SURFACE, Color.TRANSPARENT, UIStyle.BUTTON_RADIUS, 0)
	box.content_margin_left = 8
	box.content_margin_right = 12
	box.content_margin_top = 6
	box.content_margin_bottom = 6
	_box.add_theme_stylebox_override("panel", box)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.hide()
	add_child(_box)
	_rows.add_theme_constant_override("separation", 2)
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_rows)


func _process(delta: float) -> void:
	_clock += delta
	var target: InteractionTarget = card.target if is_instance_valid(card) and card.small and not card.opened else null
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(target) or camera == null or not is_instance_valid(player):
		_target = null
		_marker.hide()
		_box.hide()
		return
	var fresh := target != _target
	_target = target
	_build(target)
	var to_ui := get_global_transform_with_canvas().affine_inverse()
	var head_at := player.global_position + Vector3.UP*1.1
	var head := size*Vector2(0.5, 0.6)
	# From behind the player's own eyes (a seat's first person view) the box sits mid-screen.
	if not camera.is_position_behind(head_at) and camera.global_position.distance_to(head_at) > 1.5:
		head = to_ui*camera.unproject_position(head_at)
	_marker.visible = not camera.is_position_behind(target.global_position)
	var dot := to_ui*camera.unproject_position(target.global_position)
	_marker.position = dot - _marker.size*0.5
	_marker.queue_redraw()
	if dot.x > head.x + 24.0: _side = 1.0
	elif dot.x < head.x - 24.0: _side = -1.0
	var extent := _box.get_combined_minimum_size()
	_box.size = extent
	var want := Vector2(head.x + GAP if _side > 0.0 else head.x - GAP - extent.x, head.y - extent.y*0.5)
	want = want.clamp(Vector2(8, 8), (size - extent - Vector2(8, 8)).max(Vector2(8, 8)))
	_box.position = want if fresh else _box.position.lerp(want, 1.0 - exp(-delta*16.0))
	_box.show()
	if fresh:
		_box.modulate.a = 0.0
		_marker.scale = Vector2.ONE*0.4
		var tween := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(_box, "modulate:a", 1.0, 0.14)
		tween.tween_property(_marker, "scale", Vector2.ONE, 0.22)


## The rows for `target`, rebuilt only when what they say changes.
func _build(target: InteractionTarget) -> void:
	var key := AppSettings.binding_text(target.key_action)
	var labels: Array = [card.action_label()] if target.options.is_empty() else target.options.map(func(o: Dictionary) -> String: return str(o.get("text", "")))
	var signature := str([target.get_instance_id(), key, labels, card.choice, target.holds(card.choice)])
	if signature == _built: return
	var picked_before := _built != "" and _built.begins_with("[%d," % target.get_instance_id())
	_built = signature
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for index in labels.size():
		var picked := index == card.choice
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cap := KeyCap.new(key, "hold" if target.holds(index) else "press", target.key_action, 26.0)
		# The others keep the key's room, so every line starts at the same place.
		if not picked: cap.modulate.a = 0.0
		row.add_child(cap)
		var what := UIStyle.label(str(labels[index]), 21 if picked else 17, UIStyle.TEXT if picked else UIStyle.TEXT_DIM)
		what.add_theme_font_override("font", UIStyle.bold() if picked else UIStyle.font())
		what.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(what)
		_rows.add_child(row)
		if picked and picked_before and labels.size() > 1:
			row.modulate.a = 0.55
			create_tween().tween_property(row, "modulate:a", 1.0, 0.12)
	if labels.size() > 1:
		var hint := HBoxContainer.new()
		hint.add_theme_constant_override("separation", 6)
		hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var wheel := KeyCap.new("Wheel", "press", "", 18.0)
		wheel.lit = false
		hint.add_child(wheel)
		hint.add_child(UIStyle.label("Choose", 14, UIStyle.TEXT_DIM))
		_rows.add_child(hint)


## The lime dot in its gray ring; a hold fills the ring white.
func _draw_dot() -> void:
	var middle := _marker.size*0.5
	_marker.draw_arc(middle, 9.5, 0.0, TAU, 40, Color("9aa59f", 0.85), 2.0, true)
	if is_instance_valid(_target) and _target.holds(card.choice):
		var held := HoldPress.progress(_target.key_action)
		if held > 0.0: _marker.draw_arc(middle, 9.5, -PI*0.5, -PI*0.5 + TAU*held, 40, UIStyle.ACCENT if held >= 1.0 else UIStyle.TEXT, 2.5, true)
	_marker.draw_circle(middle, 4.8 + 0.5*sin(_clock*3.0), UIStyle.ACCENT, true, -1.0, true)
