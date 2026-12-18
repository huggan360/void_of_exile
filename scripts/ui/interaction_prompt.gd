class_name InteractionPrompt
extends Control
## The small prompt for everyday things (InteractionCard.small): a lime dot
## in a gray glass ring on the thing itself, and just beside the player, on
## the thing's side, a small glass box with a lime button that says what the
## key does ("[X] Sit"; a click does it too). A hold action carries the
## keycap track around the button, and the dot's ring fills with it.
## Several choices (a target's options, or the seat `menu` while sitting:
## Stand up, Cigar) make it a short list beside the player: the picked one
## lit and larger, the rest quiet; the mouse wheel picks, the key uses it.
const GAP := 46.0  # from the player's middle to the box
var card: InteractionCard
var player: Player
## What the seated player can do (Leisure.seat_menu, SpaceTraversal.seat_menu):
## [{text, run: Callable, hold = false}]. Set each frame by the HUD; while it
## is not empty the prompt owns the interact key and the wheel.
var menu: Array = []
## The picked line while the menu shows.
var picked := 0
var _marker := Panel.new()
var _box := PanelContainer.new()
var _rows := VBoxContainer.new()
var _entries: Array = []
var _target: InteractionTarget
var _built := ""
var _side := 1.0
var _clock := 0.0
var _shown := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.size = Vector2(24, 24)
	_marker.pivot_offset = _marker.size*0.5
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.add_theme_stylebox_override("panel", UIStyle.flat(UIStyle.SURFACE, Color.TRANSPARENT, 12, 0))
	_marker.draw.connect(_draw_dot)
	_marker.hide()
	add_child(_marker)
	var box := UIStyle.flat(UIStyle.SURFACE, Color.TRANSPARENT, UIStyle.BUTTON_RADIUS, 0)
	box.set_content_margin_all(6)
	_box.add_theme_stylebox_override("panel", box)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.hide()
	add_child(_box)
	_rows.add_theme_constant_override("separation", 4)
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_rows)


## The lines on show: the seat menu first, then the nearby target's action(s).
func _gather(target: InteractionTarget) -> Array:
	var list: Array = []
	for entry: Dictionary in menu:
		list.append({text = str(entry.text), hold = bool(entry.get("hold", false)), run = entry.run})
	if is_instance_valid(target):
		if target.options.is_empty():
			list.append({text = card.action_label(), hold = target.holds(0), option = 0})
		else:
			for index in target.options.size():
				list.append({text = str((target.options[index] as Dictionary).get("text", "")), hold = target.holds(index), option = index})
	return list


## The picked line: ours while the seat menu shows, else the card's choice.
func _picked() -> int:
	if menu.is_empty(): return card.choice
	return clampi(picked, 0, maxi(_entries.size()-1, 0))


func _process(delta: float) -> void:
	_clock += delta
	var target: InteractionTarget = card.target if is_instance_valid(card) and card.small and not card.opened else null
	var camera := get_viewport().get_camera_3d()
	_entries = _gather(target) if is_instance_valid(player) and not (is_instance_valid(card) and card.opened) else []
	if _entries.is_empty() or camera == null:
		_target = null
		_shown = false
		_marker.hide()
		_box.hide()
		return
	var fresh := not _shown or target != _target
	_shown = true
	_target = target
	if not menu.is_empty():
		picked = _picked()
		var entry: Dictionary = _entries[picked]
		if bool(entry.hold) and HoldPress.fired(_key_action(entry)): _run(picked)
	_build()
	var to_ui := get_global_transform_with_canvas().affine_inverse()
	var head_at := player.global_position + Vector3.UP*1.1
	var head := size*Vector2(0.5, 0.6)
	# From behind the player's own eyes (a seat's first person view) the box sits mid-screen.
	if not camera.is_position_behind(head_at) and camera.global_position.distance_to(head_at) > 1.5:
		head = to_ui*camera.unproject_position(head_at)
	_marker.visible = is_instance_valid(target) and not camera.is_position_behind(target.marker_position())
	if _marker.visible:
		var dot := to_ui*camera.unproject_position(target.marker_position())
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


func _key_action(entry: Dictionary) -> String:
	return _target.key_action if entry.has("option") and is_instance_valid(_target) else "interact"


## The buttons, rebuilt only when what they say changes.
func _build() -> void:
	var choice := _picked()
	var texts: Array = _entries.map(func(e: Dictionary) -> String: return "%s:%s:%s" % [e.text, e.hold, e.has("run")])
	var signature := str([_target.get_instance_id() if is_instance_valid(_target) else 0, AppSettings.binding_text("interact"), texts, choice])
	if signature == _built: return
	var moved := _built != "" and _built.left(_built.rfind(",")) == signature.left(signature.rfind(","))
	_built = signature
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var many := _entries.size() > 1
	for index in _entries.size():
		var entry: Dictionary = _entries[index]
		var both := is_instance_valid(_target) and _target.tap_hold and menu.is_empty()
		var lit := index == choice or both
		# Only the picked line shows its key; the others are quiet, smaller buttons.
		var key := AppSettings.binding_text(_key_action(entry)) if lit else ""
		var button := KeyCap.new(key, "hold" if lit and bool(entry.hold) else "press", _key_action(entry), (30.0 if index == 0 else 26.0) if both else 30.0 if lit else 24.0, str(entry.text))
		button.lit = lit
		button.clickable = true
		button.pressed.connect(_run.bind(index))
		_rows.add_child(button)
		if lit and moved and many:
			button.modulate.a = 0.55
			create_tween().tween_property(button, "modulate:a", 1.0, 0.12)
	if many and not (is_instance_valid(_target) and _target.tap_hold and menu.is_empty()):
		var hint := HBoxContainer.new()
		hint.add_theme_constant_override("separation", 6)
		hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var wheel := KeyCap.new("Wheel", "press", "", 18.0)
		wheel.lit = false
		hint.add_child(wheel)
		hint.add_child(UIStyle.label("Choose", 14, UIStyle.TEXT_DIM))
		_rows.add_child(hint)


## Does line `index`: a seat menu entry runs, a target's goes through the card.
func _run(index: int) -> void:
	if index < 0 or index >= _entries.size(): return
	var entry: Dictionary = _entries[index]
	if not menu.is_empty(): picked = index
	if entry.has("run"):
		(entry.run as Callable).call()
	elif is_instance_valid(card.target):
		card.choice = int(entry.option)
		card.accept()


## While the seat menu shows, its keys are ours (before Leisure and the seat's own).
func claims(event: InputEvent) -> bool:
	if menu.is_empty() or _entries.is_empty(): return false
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]: return _entries.size() > 1
	return event.is_action("interact")


func handle_input(event: InputEvent) -> bool:
	if not claims(event): return false
	if event is InputEventMouseButton:
		if event.pressed:
			picked = wrapi(_picked() + (1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1), 0, _entries.size())
			GameAudio.play("ui.hover", Vector3.INF, {cooldown = .03})
		return true
	if event.is_action_pressed("interact"):
		# A held line answers in _process once the hold completes.
		if not bool((_entries[_picked()] as Dictionary).hold): _run(_picked())
		return true
	return event.is_action("interact")


## The lime dot in its gray ring; a hold fills the ring white.
func _draw_dot() -> void:
	var middle := _marker.size*0.5
	_marker.draw_arc(middle, 9.5, 0.0, TAU, 40, Color("9aa59f", 0.85), 2.0, true)
	var choice := _picked()
	if is_instance_valid(_target) and _target.tap_hold:
		var held_tap := HoldPress.progress(_target.key_action)
		if held_tap > 0.0: _marker.draw_arc(middle, 9.5, -PI*0.5, -PI*0.5 + TAU*held_tap, 40, UIStyle.ACCENT if held_tap >= 1.0 else UIStyle.TEXT, 2.5, true)
	elif is_instance_valid(_target) and choice < _entries.size() and bool((_entries[choice] as Dictionary).hold):
		var held := HoldPress.progress(_key_action(_entries[choice]))
		if held > 0.0: _marker.draw_arc(middle, 9.5, -PI*0.5, -PI*0.5 + TAU*held, 40, UIStyle.ACCENT if held >= 1.0 else UIStyle.TEXT, 2.5, true)
	_marker.draw_circle(middle, 4.8 + 0.5*sin(_clock*3.0), UIStyle.ACCENT, true, -1.0, true)
