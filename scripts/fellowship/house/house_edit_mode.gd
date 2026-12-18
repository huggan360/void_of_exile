class_name HouseEditMode
extends Node3D
## House editing (docs/FELLOWSHIP.md, Phase 4; the note's section 8). The camera
## glides up to an angled view, the roof goes and the upper storey too while
## the ground floor is shown. Every slot of the chosen floor gets a marker:
## pick a construction, then a compatible spot to move it there (or to swap
## with what stands there); the move is previewed until you confirm it.
## Outside: orbit the house and try colours before buying them.
## Moving never resets levels, storage or work in progress (the account
## service swaps whole slot entries).

const VIEWS := [["ground", "Ground floor"], ["upper", "Upper floor"], ["yard", "Yard"], ["outside", "Outside"]]

static var current: HouseEditMode

var house: FellowshipHouse
var view := "ground"
var _camera := Camera3D.new()
var _player: Node3D
var _yaw := 0.6
var _pitch := 0.95
var _distance := 18.0
var _focus := Vector3.ZERO
var _markers := {}  # slot id -> MeshInstance3D
var _picked := ""
var _pending := []  # [from, to] previewed
var _ui: EditUI
var _drag := false
var _intro := 0.0
var _from := Transform3D()


static func start(p_house: FellowshipHouse) -> void:
	if is_instance_valid(current): current.finish()
	var mode := HouseEditMode.new()
	mode.house = p_house
	p_house.add_child(mode)
	current = mode


func _ready() -> void:
	_player = get_tree().get_first_node_in_group("local_player") as Node3D
	if _player: _player.set("input_locked", true)
	var old := get_viewport().get_camera_3d()
	if old: _from = old.global_transform
	_camera.fov = 50.0
	_camera.far = 500.0
	add_child(_camera)
	_camera.global_transform = _from
	_camera.make_current()
	_ui = EditUI.new()
	_ui.mode = self
	var layer := CanvasLayer.new()
	layer.layer = 28
	layer.add_child(_ui)
	add_child(layer)
	FellowshipClient.events.changed.connect(_on_changed)
	_set_view("ground")
	GameAudio.play("ui.open", Vector3.INF, {cooldown = 0.2})


func finish() -> void:
	if not is_inside_tree(): return
	house.set_cutaway(false, false)
	house._tint()  # drop colour previews
	_rebuild_props()
	if _player:
		_player.set("input_locked", false)
		var cam: Camera3D = _player.get("camera")
		if cam: cam.make_current()
	current = null
	GameAudio.play("ui.close", Vector3.INF, {cooldown = 0.12})
	queue_free()


func _set_view(which: String) -> void:
	view = which
	_picked = ""
	_undo_preview()
	var lay := FellowshipHouse.layout(house.tier())
	var fp: Array = lay.get("footprint", [-12, -8, -2, 2])
	var center := Vector3((float(fp[0]) + float(fp[2])) * 0.5, 0, (float(fp[1]) + float(fp[3])) * 0.5)
	match view:
		"ground":
			house.set_cutaway(true, true)
			_focus = center
			_distance = 15.0
			_pitch = 1.0
		"upper":
			house.set_cutaway(true, false)
			_focus = center + Vector3(0, 3.5, 0)
			_distance = 15.0
			_pitch = 1.0
		"yard":
			house.set_cutaway(false, false)
			_focus = Vector3(4, 0, 6)
			_distance = 30.0
			_pitch = 0.9
		"outside":
			house.set_cutaway(false, false)
			_focus = center + Vector3(0, 2.5, 0)
			_distance = 26.0
			_pitch = 0.45
	_build_markers()
	_ui.refresh()


func _build_markers() -> void:
	for m in _markers.values(): if is_instance_valid(m): m.queue_free()
	_markers.clear()
	if view == "outside": return
	var lay := FellowshipHouse.layout(house.tier())
	var anchors: Dictionary = lay.get("slots", {})
	for slot_id: String in FellowshipCatalog.slots_at(house.tier()):
		if not anchors.has(slot_id) or not _on_view(slot_id): continue
		var a: Array = anchors[slot_id]
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		var r := float(ConstructionScaffold.SIZES.get(str(FellowshipCatalog.slot(slot_id).get("size", "S")), 1.5)) * 0.6
		torus.inner_radius = r * 0.82
		torus.outer_radius = r
		torus.rings = 32
		ring.mesh = torus
		ring.position = Vector3(float(a[0]), float(a[1]) + 0.08, float(a[2]))
		ring.scale = Vector3(1, 0.15, 1)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.no_depth_test = true
		ring.material_override = mat
		house.add_child(ring)
		_markers[slot_id] = ring
	_color_markers()


func _on_view(slot_id: String) -> bool:
	var s := FellowshipCatalog.slot(slot_id)
	if view == "yard": return str(s.get("area", "")) == "yard"
	if str(s.get("area", "")) == "yard": return false
	return (int(s.get("floor", 0)) == 1) == (view == "upper")


func _slots() -> Dictionary:
	return house.wire.get("slots", {})


## Lime: a free spot the picked thing fits; white: taken; gold: picked; red: won't fit.
func _color_markers() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for slot_id: String in _markers:
		var mat: StandardMaterial3D = (_markers[slot_id] as MeshInstance3D).material_override
		var here := str(_slots().get(slot_id, {}).get("c", ""))
		var c := Color(1, 1, 1, 0.55) if here != "" else Color(1, 1, 1, 0.22)
		if _picked != "":
			if slot_id == _picked: c = Color("ffd84a")
			elif _can_swap(_picked, slot_id): c = Color(UIStyle.ACCENT, 0.6 + 0.35 * sin(t * 5.0))
			else: c = Color(1, 0.35, 0.35, 0.35)
		mat.albedo_color = c


func _can_swap(a: String, b: String) -> bool:
	var ca := str(_slots().get(a, {}).get("c", ""))
	var cb := str(_slots().get(b, {}).get("c", ""))
	if ca == "" or FellowshipCatalog.construction(ca).get("fixed", false): return false
	if not FellowshipCatalog.fits(ca, b): return false
	if cb != "" and (FellowshipCatalog.construction(cb).get("fixed", false) or not FellowshipCatalog.fits(cb, a)): return false
	return true


func click_slot(slot_id: String) -> void:
	if not FellowshipClient.can("decorate"):
		_ui.say("Only officers and the leader rearrange the house.", UIStyle.BAD)
		return
	if not _pending.is_empty(): return
	if _picked == "":
		if str(_slots().get(slot_id, {}).get("c", "")) == "" or FellowshipCatalog.construction(str(_slots()[slot_id].c)).get("fixed", false): return
		_picked = slot_id
		GameAudio.play("ui.click", Vector3.INF, {cooldown = 0.05})
	elif slot_id == _picked:
		_picked = ""
	elif _can_swap(_picked, slot_id):
		_preview(_picked, slot_id)
		_picked = ""
	else:
		_ui.say("It doesn't fit there.", UIStyle.BAD)
	_ui.refresh()


## Shows the move before it is confirmed: the props trade places.
func _preview(a: String, b: String) -> void:
	_pending = [a, b]
	var anchors: Dictionary = FellowshipHouse.layout(house.tier()).get("slots", {})
	for pair: Array in [[a, b], [b, a]]:
		var node: Node3D = house.props.get(pair[0])
		if not is_instance_valid(node): continue
		var to: Array = anchors[pair[1]]
		var tw := node.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(node, "position", Vector3(float(to[0]), float(to[1]), float(to[2])), 0.35)
		tw.tween_property(node, "rotation:y", float(to[3]) if to.size() > 3 else 0.0, 0.35)


func _undo_preview() -> void:
	if _pending.is_empty(): return
	_pending = []
	_rebuild_props()


func confirm() -> void:
	if _pending.is_empty(): return
	FellowshipClient.send("move", {from_slot = _pending[0], to_slot = _pending[1]})
	_ui.say("Moving...", UIStyle.TEXT_DIM)


func undo() -> void:
	_undo_preview()
	_rebuild_props()
	_ui.refresh()


func _rebuild_props() -> void:
	# Put every prop back on its own anchor.
	var anchors: Dictionary = FellowshipHouse.layout(house.tier()).get("slots", {})
	for slot_id: String in house.props:
		var node: Node3D = house.props[slot_id]
		if is_instance_valid(node) and anchors.has(slot_id):
			var a: Array = anchors[slot_id]
			node.position = Vector3(float(a[0]), float(a[1]), float(a[2]))
			node.rotation.y = float(a[3]) if a.size() > 3 else 0.0


func _on_changed() -> void:
	if not is_inside_tree(): return
	if int(FellowshipClient.view.get("id", -1)) != int(house.wire.get("fellowship_id", -2)):
		finish()
		return
	_pending = []
	_ui.say("", UIStyle.TEXT_DIM)
	_ui.refresh()
	_color_markers.call_deferred()


func _process(delta: float) -> void:
	_intro = minf(1.0, _intro + delta * 1.6)
	var eye := house.to_global(_focus + Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch)) * _distance)
	var target := Transform3D(Basis(), eye).looking_at(house.to_global(_focus), Vector3.UP)
	var k := 1.0 - pow(1.0 - _intro, 3.0)
	_camera.global_transform = _from.interpolate_with(target, k) if _intro < 1.0 else _camera.global_transform.interpolate_with(target, minf(1.0, delta * 8.0))
	_color_markers()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE or event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		finish()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP: _distance = clampf(_distance - 1.2, 6.0, 45.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN: _distance = clampf(_distance + 1.2, 6.0, 45.0)
		elif mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE: _drag = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var hit := _slot_under(mb.position)
			if hit != "": click_slot(hit)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _drag:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.006
		_pitch = clampf(_pitch + mm.relative.y * 0.004, 0.25, 1.35)
		get_viewport().set_input_as_handled()


func _slot_under(screen: Vector2) -> String:
	var best := ""
	var best_d := 46.0
	for slot_id: String in _markers:
		var node: Node3D = _markers[slot_id]
		if _camera.is_position_behind(node.global_position): continue
		var d := _camera.unproject_position(node.global_position).distance_to(screen)
		if d < best_d:
			best_d = d
			best = slot_id
	return best


## The edit mode's own bar: the floor tabs, the picked thing, confirm/undo,
## and outside, colour swatches to try on the house before buying.
class EditUI:
	extends Control
	var mode: HouseEditMode
	var _views := HBoxContainer.new()
	var _info := UIStyle.label("", 18, UIStyle.TEXT)
	var _note := UIStyle.label("", 16, UIStyle.TEXT_DIM)
	var _confirm := UIStyle.button("Confirm move")
	var _undo := UIStyle.button("Undo")
	var _paint := VBoxContainer.new()
	var _part := "wall"
	var _try := {}

	func _ready() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		theme = UIStyle.theme()
		var bar := PanelContainer.new()
		bar.add_theme_stylebox_override("panel", UIStyle.ornament_panel())
		bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
		bar.position = Vector2(-560, 18)
		bar.custom_minimum_size.x = 1120
		add_child(bar)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 8)
		bar.add_child(column)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 10)
		column.add_child(top)
		var title := UIStyle.heading("EDITING [%s]" % FellowshipClient.name(), 26, UIStyle.ACCENT)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(title)
		_views.add_theme_constant_override("separation", 6)
		top.add_child(_views)
		for v: Array in HouseEditMode.VIEWS:
			if v[0] == "upper" and mode.house.tier() < 3: continue
			var b := UIStyle.button(v[1])
			b.toggle_mode = true
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(140, 40)
			b.pressed.connect(func() -> void: mode._set_view(v[0]))
			b.set_meta("view", v[0])
			_views.add_child(b)
		var done := UIStyle.button("Done  [Esc]")
		UIStyle.button_styles(done, "green")
		done.focus_mode = Control.FOCUS_NONE
		done.custom_minimum_size = Vector2(140, 40)
		done.pressed.connect(mode.finish)
		top.add_child(done)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		column.add_child(row)
		_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(_info)
		for b: Button in [_undo, _confirm]:
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(150, 38)
			row.add_child(b)
		UIStyle.button_styles(_confirm, "primary")
		_confirm.pressed.connect(mode.confirm)
		_undo.pressed.connect(mode.undo)
		column.add_child(_note)
		_paint.add_theme_constant_override("separation", 6)
		column.add_child(_paint)
		var hint := UIStyle.label("Right-drag to turn the view, wheel to zoom.", 15, UIStyle.TEXT_DIM)
		hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		hint.position = Vector2(-150, -40)
		add_child(hint)

	func say(text: String, color: Color) -> void:
		_note.text = text
		_note.add_theme_color_override("font_color", color)

	func refresh() -> void:
		for b: Button in _views.get_children(): b.set_pressed_no_signal(str(b.get_meta("view")) == mode.view)
		var pending := not mode._pending.is_empty()
		_confirm.visible = pending
		_undo.visible = pending
		if mode.view == "outside":
			_info.text = "Try colours on the house. New ones are bought from the treasury."
		elif pending:
			_info.text = "Move %s to %s?" % [_name(mode._pending[0]), HouseScreen.slot_name(mode._pending[1])]
		elif mode._picked != "":
			_info.text = "%s picked. Click a glowing spot to move it there." % _name(mode._picked)
		else:
			_info.text = "Click a construction to pick it up." if FellowshipClient.can("decorate") else "Look around. Only officers and the leader rearrange."
		_build_paint()

	func _name(slot_id: String) -> String:
		var c := str(mode._slots().get(slot_id, {}).get("c", ""))
		return str(FellowshipCatalog.construction(c).get("name", c))

	func _build_paint() -> void:
		# Called from the buttons' own presses: never free() them here.
		for c in _paint.get_children():
			_paint.remove_child(c)
			c.queue_free()
		if mode.view != "outside": return
		var parts := HBoxContainer.new()
		parts.add_theme_constant_override("separation", 6)
		_paint.add_child(parts)
		for part: String in ["wall", "roof", "trim", "door", "window", "banner"]:
			var b := UIStyle.button(str(FellowshipCatalog.PART_NAMES.get(part, part)))
			b.toggle_mode = true
			b.button_pressed = part == _part
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(120, 36)
			b.pressed.connect(func() -> void:
				_part = part
				_build_paint())
			parts.add_child(b)
		var swatches := HBoxContainer.new()
		swatches.add_theme_constant_override("separation", 8)
		_paint.add_child(swatches)
		var owned: Array = FellowshipClient.data().get("owned_cosmetics", [])
		for c: Dictionary in FellowshipCatalog.cosmetics(_part):
			var unlocked := int(c.get("tier", 1)) <= FellowshipClient.tier()
			var have := owned.has("%s:%s" % [_part, c.id]) or int(c.get("cost", 0)) == 0
			var b := Button.new()
			b.custom_minimum_size = Vector2(64, 44)
			b.focus_mode = Control.FOCUS_NONE
			b.disabled = not unlocked
			var color := Color.html(str(c.get("color", "#ffffff")))
			b.add_theme_stylebox_override("normal", UIStyle.flat(color if color.a > 0.05 else Color(1, 1, 1, 0.1), Color.TRANSPARENT, 6, 0))
			b.add_theme_stylebox_override("hover", UIStyle.flat(color.lightened(0.15) if color.a > 0.05 else Color(1, 1, 1, 0.2), Color.TRANSPARENT, 6, 0))
			b.add_theme_stylebox_override("disabled", UIStyle.flat(Color(color, 0.3), Color.TRANSPARENT, 6, 0))
			b.tooltip_text = "%s  /  %s" % [c.get("name", ""), "owned" if have else ("tier %d" % int(c.tier) if not unlocked else "%s Dots" % Dots.format(int(c.get("cost", 0))))]
			b.pressed.connect(func() -> void: _try_on(c, have))
			swatches.add_child(b)
		var chosen: Variant = _try.get(_part)
		if chosen is Dictionary:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			_paint.add_child(row)
			row.add_child(UIStyle.label("Trying %s." % chosen.get("name", ""), 16, UIStyle.TEXT))
			var keep := UIStyle.button("Keep it" if _try.get(_part + "_owned", false) else "Buy for %s Dots" % Dots.format(int(chosen.get("cost", 0))))
			UIStyle.button_styles(keep, "primary")
			keep.focus_mode = Control.FOCUS_NONE
			keep.disabled = not FellowshipClient.can("decorate")
			keep.pressed.connect(func() -> void:
				FellowshipClient.send("cosmetic", {part = _part, id = str(chosen.id)})
				_try.erase(_part))
			row.add_child(keep)

	func _try_on(c: Dictionary, have: bool) -> void:
		_try[_part] = c
		_try[_part + "_owned"] = have
		var look: Dictionary = (mode.house.wire.get("cosmetics", {}) as Dictionary).duplicate()
		for part: String in ["wall", "roof", "trim", "door", "window", "banner"]:
			if _try.get(part) is Dictionary: look[part] = str(_try[part].id)
		mode.house.preview_look(look)
		_build_paint()
