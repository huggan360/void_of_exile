class_name HouseCarry
extends Node3D
## Carrying a construction around the house (hold the interact key on it).
## The piece floats over the player's head, its own spot empties, and every
## spot it may go to glows; walk to one and press the key to set it down there
## (swapping with what stands there when that fits the other way too). Esc, or
## leaving the plot, puts it back. Nothing changes until it is set down: the
## account service moves the whole slot (level, storage, jobs) in one op.

static var current: HouseCarry

var house: FellowshipHouse
var slot_id := ""
var construction := ""
var _player: Node3D
var _float := Node3D.new()
var _spots: Array[Node3D] = []
var _hint: CanvasLayer
var _clock := 0.0
var _sent := false


static func start(p_house: FellowshipHouse, p_slot: String) -> void:
	if is_instance_valid(current): current.finish()
	var c := HouseCarry.new()
	c.house = p_house
	c.slot_id = p_slot
	c.construction = str(p_house.wire.get("slots", {}).get(p_slot, {}).get("c", ""))
	p_house.add_child(c)
	current = c


static func carrying() -> bool:
	return is_instance_valid(current)


func _ready() -> void:
	_player = get_tree().get_first_node_in_group("local_player") as Node3D
	var holder: Node3D = house.props.get(slot_id)
	if is_instance_valid(holder): holder.visible = false
	# The piece itself, small, over the player's head.
	add_child(_float)
	var lvl := int(house.wire.get("slots", {}).get(slot_id, {}).get("lvl", 0))
	var asset := FellowshipHouse.stage_asset(construction, maxi(1, lvl))
	if asset != "" and construction != "pet_yard":
		var model := VillageHouse.new().setup({asset = asset, pos = Vector3.ZERO, yaw = 0.0, solid_size = Vector3.ZERO})
		_float.add_child(model)
	_float.scale = Vector3.ONE * 0.42
	_float.add_child(HouseBeacon.new(1.6, "", Color("7dffa8")))
	_build_spots()
	_build_hint()
	GameAudio.play("ui.confirm", Vector3.INF, {cooldown = 0.2})


func finish() -> void:
	if not is_inside_tree(): return
	var holder: Node3D = house.props.get(slot_id) if is_instance_valid(house) else null
	if is_instance_valid(holder): holder.visible = true
	if is_instance_valid(house): house._set_visibility()
	if current == self: current = null
	if is_instance_valid(_hint): _hint.queue_free()
	queue_free()


## Every spot the piece may go to: free ones that fit, taken ones whose piece
## fits back into ours (a swap), and its own spot to put it back.
func _build_spots() -> void:
	var lay := FellowshipHouse.layout(house.tier())
	var anchors: Dictionary = lay.get("slots", {})
	var slots: Dictionary = house.wire.get("slots", {})
	for other: String in FellowshipCatalog.slots_at(house.tier()):
		if not anchors.has(other): continue
		var here := str(slots.get(other, {}).get("c", ""))
		var label := ""
		if other == slot_id: label = "Put back"
		elif not FellowshipCatalog.fits(construction, other): continue
		elif here == "": label = "Place here"
		elif FellowshipCatalog.construction(here).get("fixed", false) or not FellowshipCatalog.fits(here, slot_id): continue
		else: label = "Swap with %s" % FellowshipCatalog.construction(here).get("name", here)
		var a: Array = anchors[other]
		var spot := Node3D.new()
		spot.position = house.slot_position(other)
		var r := float(ConstructionScaffold.SIZES.get(str(FellowshipCatalog.slot(other).get("size", "S")), 1.5)) * 0.55
		spot.add_child(HouseBeacon.new(r, "", Color("7dffa8") if other != slot_id else Color("c6f566")))
		var t := InteractionTarget.new()
		t.title = label
		t.description = ""
		t.action_text = label
		t.instant = true
		t.reach = maxf(2.2, r + 1.4)
		t.position = Vector3(0, 0.2, 0)
		var to := other
		t.activated.connect(func(_p: Node3D) -> void: _place(to))
		spot.add_child(t)
		house.add_child(spot)
		_spots.append(spot)
		if a.size() > 3: spot.rotation.y = float(a[3])


func _place(to: String) -> void:
	if _sent: return
	if to != slot_id:
		_sent = true
		FellowshipClient.send("move", {from_slot = slot_id, to_slot = to})
		GameAudio.play("ui.purchase", Vector3.INF, {cooldown = 0.2})
	finish()


func _build_hint() -> void:
	_hint = CanvasLayer.new()
	_hint.layer = 25
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIStyle.framed(14))
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	box.position.y = 90
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(row)
	var thumb := TextureRect.new()
	thumb.texture = HouseScreen.thumb(construction)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.custom_minimum_size = Vector2(56, 56)
	row.add_child(thumb)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	row.add_child(column)
	column.add_child(UIStyle.heading("CARRYING %s" % str(FellowshipCatalog.construction(construction).get("name", construction)).to_upper(), 26, UIStyle.ACCENT))
	column.add_child(UIStyle.label("Walk to a glowing spot and press %s.   Esc puts it back." % AppSettings.binding_text("interact"), 17, UIStyle.TEXT_DIM))
	_hint.add_child(box)
	add_child(_hint)
	box.position.x = -box.get_combined_minimum_size().x * 0.5


func _process(delta: float) -> void:
	_clock += delta
	if not is_instance_valid(house) or not is_instance_valid(_player) or not house.on_plot(_player.global_position) \
			or not house.wire.get("slots", {}).has(slot_id):
		finish()
		return
	var head := _player.global_position + Vector3.UP * (2.5 + sin(_clock * 2.4) * 0.08)
	_float.global_position = _float.global_position.lerp(head, 1.0 - exp(-delta * 12.0)) if _clock > 0.05 else head
	_float.rotation.y += delta * 0.7


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		finish()


func _exit_tree() -> void:
	for s: Node3D in _spots:
		if is_instance_valid(s): s.queue_free()
	if current == self: current = null
