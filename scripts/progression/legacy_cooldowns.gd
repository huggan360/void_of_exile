class_name LegacyCooldowns
extends HBoxContainer
var player: Player
var _cells: Dictionary = {}
var _shown := ""

func _ready() -> void:
	add_theme_constant_override("separation", 12)
	mouse_filter = Control.MOUSE_FILTER_PASS

func _process(_delta: float) -> void:
	var abilities: Array[String] = []
	if Legacy.state.get("selected", []).any(func(id: Variant) -> bool: return LegacyDefs.node(str(id)).get("ability", "") == "dash"): abilities.append("dash")
	var active := str(Legacy.state.get("active", ""))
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
		var left := maxf(0.0, float(Legacy.state.get("cooldowns", {}).get(id, 0.0)) - Legacy.now())
		cell.timer.text = "%ds" % ceili(left) if left > 0.0 else AppSettings.binding_text("legacy_dash" if id == "dash" else "legacy_ability")
		cell.art.modulate = Color(.5, .5, .6) if left > 0.0 else Color.WHITE
		cell.button.disabled = left > 0.0 or Legacy.busy
		cell.fill.value = left / maxf(1.0, float(LegacyDefs.data().abilities[id].cooldown)) * 100.0
		var expires := float(player.stats.active_effects.get(id, 0.0)) if is_instance_valid(player) else 0.0
		cell.name.text = "%s  %ds" % [LegacyDefs.data().abilities[id].name, ceili(expires-Time.get_unix_time_from_system())] if expires > Time.get_unix_time_from_system() else str(LegacyDefs.data().abilities[id].name)

func _add(id: String) -> void:
	var def: Dictionary = LegacyDefs.data().abilities[id]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	var button := UIStyle.button("")
	button.custom_minimum_size = Vector2(76, 62)
	button.tooltip_text = str(def.name) + " - " + AppSettings.binding_text("legacy_dash" if id == "dash" else "legacy_ability")
	var art := TextureRect.new()
	art.texture = LegacyArt.symbol(str(def.icon), UIStyle.SOULBOUND)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.offset_left = 18
	art.offset_right = -18
	art.offset_bottom = -18
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(art)
	var timer := UIStyle.heading("", 15, UIStyle.GOLD)
	timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	timer.grow_vertical = Control.GROW_DIRECTION_BEGIN
	timer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(timer)
	button.pressed.connect(func() -> void: use(id))
	box.add_child(button)
	var fill := ProgressBar.new()
	fill.show_percentage = false
	fill.custom_minimum_size = Vector2(0, 3)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(fill)
	var label := UIStyle.label(str(def.name), 13, UIStyle.TEXT_DIM)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	_cells[id] = {button = button, art = art, timer = timer, fill = fill, name = label}
	add_child(box)

func use(id: String) -> void:
	if not is_instance_valid(player) or player.frozen or player.controls_locked() or player.ui_blocked or player.interacting(): return
	if player.spatial_controller is SpaceTraversal:
		var flight := player.spatial_controller as SpaceTraversal
		if flight.seat != "" or flight.city_seat != "" or flight.spacewalk or flight.jetpack_attached or flight.cinematic: return
	if id == "dash":
		var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var basis := player.global_basis if is_instance_valid(player.spatial_controller) else Basis.IDENTITY
		var direction := basis * Basis(Vector3.UP, player.camera_yaw) * Vector3(input.x, 0, input.y)
		if direction.length_squared() < .01: direction = basis * Vector3.FORWARD.rotated(Vector3.UP, player.facing)
		if Net.is_client(): Legacy.request("dash", {direction = direction})
		else:
			var world := GameServer.environment(GameServer.player_realm(player.player_id))
			var to := LegacyDash.destination(world, player.global_position, direction, 4.0 if player.stats.legacy_perks.has("void_void_ascendant") else 2.5)
			if to.is_finite() and to.distance_to(player.global_position) > .25:
				Legacy.request("dash")
				if Legacy.problem == "": player.start_legacy_dash(to)
	else: Legacy.request("activate")
