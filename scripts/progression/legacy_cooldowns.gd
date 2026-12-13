class_name LegacyCooldowns
extends HBoxContainer
## Small artwork buttons beside the resource bars. Timers never change layout.
const CELL_SIZE := 48
const GAP := 8
var player: Player
var _cells: Dictionary = {}
var _shown := ""
var _flashes: Dictionary = {}
var _bars: Control
signal failed(message: String)

class CooldownFace extends Control:
	var fraction := 0.0
	var active := false
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var area := Rect2(Vector2(4,4),size-Vector2(8,8))
		if active: draw_rect(area,Color(1.0,.07,.04,.38))
		if fraction <= 0.0: return
		var center := size*.5
		var radius := size.x*.5-7
		if not active: draw_circle(center,radius,Color(0,0,0,.4))
		draw_arc(center,radius,0,TAU,64,Color(0,0,0,.65),3.0,true)
		draw_arc(center,radius,-PI*.5,-PI*.5+TAU*fraction,64,UIStyle.GOLD,2.0,true)

func _ready() -> void:
	add_theme_constant_override("separation",GAP)
	mouse_filter = Control.MOUSE_FILTER_PASS
	Legacy.activated.connect(_activated)
	Legacy.answered.connect(func(operation: String, success: bool, message: String) -> void:
		if not success and operation in ["dash","activate"]: failed.emit(message))

func dock_to(bars: Control) -> void:
	_bars = bars
	_place()

func _place() -> void:
	if not is_instance_valid(_bars): return
	var span := float(_cells.size()*CELL_SIZE + maxi(0,_cells.size()-1)*GAP)
	# Both controls use their parent's coordinates; no guessed bar widths.
	size = Vector2(span,CELL_SIZE)
	position = Vector2(_bars.position.x-14.0-span,_bars.position.y+(_bars.size.y-CELL_SIZE)*.5)

func _activated(id: String) -> void:
	_flashes[id] = Time.get_ticks_msec()+250

func _process(_delta: float) -> void:
	var abilities: Array[String] = []
	if Legacy.state.get("selected",[]).any(func(id: Variant) -> bool: return LegacyDefs.node(str(id)).get("ability","") == "dash"): abilities.append("dash")
	var active := str(Legacy.state.get("active",""))
	if active != "": abilities.append(active)
	var key := str(abilities)
	if key != _shown:
		_shown = key
		for child in get_children():
			remove_child(child)
			child.queue_free()
		_cells.clear()
		for id in abilities: _add(id)
	visible = not abilities.is_empty()
	for id: String in _cells:
		var cell: Dictionary = _cells[id]
		var def: Dictionary = LegacyDefs.data().abilities[id]
		var left := maxf(0.0,float(Legacy.state.get("cooldowns",{}).get(id,0.0))-Legacy.now())
		var duration := float(def.cooldown)
		if id == "dash": left = 0.0
		var expires := float(player.stats.active_effects.get(id,0.0)) if is_instance_valid(player) else 0.0
		var using := expires > Time.get_unix_time_from_system() or Time.get_ticks_msec() < int(_flashes.get(id,0))
		if id == "dash" and is_instance_valid(player): using = player._legacy_dash_left > 0.0
		cell.timer.text = "%ds" % ceili(left) if left > 0.0 else ""
		cell.key.text = AppSettings.binding_text("legacy_dash" if id == "dash" else "legacy_ability")
		cell.art.modulate = Color(.65,.65,.68) if left>0.0 and not using else Color.WHITE
		cell.button.disabled = left>0.0 or Legacy.busy or (id == "dash" and player.stats.mp < float(def.mana_cost))
		cell.ring.fraction = clampf(left/maxf(1.0,duration),0,1)
		cell.ring.active = using
		cell.ring.queue_redraw()
		cell.button.tooltip_text = "%s  [%s]\n%s" % [def.name,cell.key.text,"Active" if using else "100 MP  -  No cooldown" if id == "dash" else "%ds cooldown" % ceili(left) if left>0 else "Ready"]
	_place()

func _add(id: String) -> void:
	var button := Button.new()
	button.set_meta("ui_keep_rectangular",true)
	button.custom_minimum_size = Vector2.ONE*CELL_SIZE
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var rim := UIStyle.framed(0,3).duplicate() as StyleBoxFlat
	rim.set_corner_radius_all(UIStyle.BUTTON_RADIUS)
	var hover := rim.duplicate() as StyleBoxFlat
	hover.bg_color = UIStyle.ACCENT
	for state in ["normal","pressed","hover_pressed","disabled"]: button.add_theme_stylebox_override(state,rim)
	button.add_theme_stylebox_override("hover",hover)
	var art := TextureRect.new()
	for node: Dictionary in LegacyDefs.data().nodes:
		if str(node.get("ability","")) == id:
			art.texture = LegacyArt.perk(node)
			break
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_SCALE
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.offset_left = 4
	art.offset_top = 4
	art.offset_right = -4
	art.offset_bottom = -4
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(art)
	var ring := CooldownFace.new()
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(ring)
	var timer := UIStyle.heading("",15,UIStyle.GOLD)
	timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	timer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	timer.offset_bottom = -5
	timer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(timer)
	var key := UIStyle.label("",10,UIStyle.TEXT)
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	key.clip_text = true
	key.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	key.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	key.grow_vertical = Control.GROW_DIRECTION_BEGIN
	key.offset_right = -5
	key.offset_bottom = -3
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(key)
	button.pressed.connect(func() -> void: use(id))
	_cells[id] = {button=button,art=art,timer=timer,key=key,ring=ring}
	add_child(button)

func use(id: String) -> void:
	if id == "" or not is_instance_valid(player) or player.frozen or player.controls_locked() or player.ui_blocked or player.interacting() or Legacy.busy: return
	if player.spatial_controller is SpaceTraversal:
		var flight := player.spatial_controller as SpaceTraversal
		if flight.seat != "" or flight.city_seat != "" or flight.spacewalk or flight.jetpack_attached or flight.cinematic: return
	if id == "dash":
		if player._legacy_dash_left > 0.0: return
		if player.stats.mp < float(LegacyDefs.data().abilities.dash.mana_cost):
			failed.emit("Void Step requires 100 MP.")
			return
		var input := Input.get_vector("move_left","move_right","move_forward","move_back")
		var basis := player.global_basis if is_instance_valid(player.spatial_controller) else Basis.IDENTITY
		var direction := basis*Basis(Vector3.UP,player.camera_yaw)*Vector3(input.x,0,input.y)
		if direction.length_squared()<.01: direction = basis*Vector3.FORWARD.rotated(Vector3.UP,player.facing)
		if Net.is_client(): Legacy.request("dash",{direction=direction})
		else:
			var world := GameServer.environment(GameServer.player_realm(player.player_id))
			var to := LegacyDash.destination(world,player.global_position,direction,LegacyDash.distance_for(player.stats))
			if to.is_finite() and to.distance_to(player.global_position)>.25:
				Legacy.request("dash")
				if Legacy.problem == "" and LegacyDash.pay_cost(player.stats) and player.start_legacy_dash(to): Legacy.activated.emit("dash")
			else: failed.emit("The way is blocked.")
	else: Legacy.request("activate")
