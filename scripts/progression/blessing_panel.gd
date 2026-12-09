class_name BlessingPanel
extends PanelContainer
var player: Player
var _shrine: CrystalShrine
var _title := UIStyle.heading("Crystal Blessing", 30)
var _lore := UIStyle.label("", 18, UIStyle.TEXT_DIM)
var _timer := UIStyle.label("", 16, UIStyle.GOLD)
var _bad := VBoxContainer.new()
var _good := VBoxContainer.new()
var _current := UIStyle.rich("")
var _claim := UIStyle.button("Claim blessing")
var _remove := UIStyle.button("Remove blessing")
var _status := UIStyle.label("", 16, UIStyle.BAD)
var _revision := ""

func _ready() -> void:
	add_to_group("blessing_panels")
	add_theme_stylebox_override("panel", UIStyle.ornament_panel())
	custom_minimum_size = Vector2(920, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	add_child(box)
	var heading := HBoxContainer.new()
	heading.add_child(_title)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(space)
	var close_button := UIStyle.button("Close")
	close_button.pressed.connect(close)
	heading.add_child(close_button)
	box.add_child(heading)
	_lore.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_lore)
	box.add_child(_timer)
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 30)
	for pair: Array in [[_bad, "The price", UIStyle.BAD], [_good, "The gift", UIStyle.GOOD]]:
		var column := VBoxContainer.new()
		column.custom_minimum_size.x = 340
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 18)
		column.add_child(UIStyle.heading(pair[1], 23, pair[2]))
		column.add_child(pair[0])
		sides.add_child(column)
		if pair[0] == _bad:
			var divider := VSeparator.new()
			divider.modulate = UIStyle.GOLD
			sides.add_child(divider)
	box.add_child(sides)
	box.add_child(HSeparator.new())
	box.add_child(_current)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 18)
	_claim.pressed.connect(func() -> void: Legacy.request("claim", {window = int(Legacy.offer.get("window", -1))}))
	_remove.pressed.connect(func() -> void: Legacy.request("remove"))
	actions.add_child(_remove)
	actions.add_child(_claim)
	box.add_child(actions)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)
	var note := UIStyle.label("Your blessing stays until you remove it, replace it, or this character dies.", 15, UIStyle.TEXT_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	Legacy.changed.connect(refresh)
	hide()

func open_for(shrine: CrystalShrine, actor: Node3D) -> void:
	if not actor is Player: return
	player = actor
	_shrine = shrine
	player.begin_interaction(get_instance_id())
	show()
	_revision = ""
	Legacy.ensure_sandbox(player.stats)
	Legacy.request("state")
	refresh()

func close() -> void:
	if is_instance_valid(player): player.end_interaction(get_instance_id())
	_shrine = null
	hide()

func _exit_tree() -> void:
	if is_instance_valid(player): player.end_interaction(get_instance_id())

func _process(_delta: float) -> void:
	if not visible: return
	if not is_instance_valid(_shrine) or not is_instance_valid(player) or not _shrine.target.available(player) or player.frozen or player.input_locked:
		close()
		return
	var left := maxi(0, ceili(float(Legacy.offer.get("ends", Legacy.now())) - Legacy.now()))
	_timer.text = "Next global blessing in %02d:%02d:%02d" % [left / 3600, (left / 60) % 60, left % 60] if left > 0 else "Reading the next global blessing..."
	_claim.disabled = Legacy.busy or left <= 0 or Legacy.offer.is_empty() or (Legacy.blessing.get("id", "") == Legacy.offer.get("id", "") and int(Legacy.blessing.get("window", -1)) == int(Legacy.offer.get("window", -2)))
	_remove.disabled = Legacy.busy or Legacy.blessing.is_empty()

func refresh() -> void:
	if not visible: return
	_status.text = Legacy.problem
	var revision := str([Legacy.offer.get("window", -1), Legacy.blessing])
	if revision == _revision: return
	_revision = revision
	var offer := Legacy.offer
	var left := maxi(0, ceili(float(offer.get("ends", Legacy.now())) - Legacy.now()))
	_timer.text = "Next global blessing in %02d:%02d:%02d" % [left / 3600, (left / 60) % 60, left % 60]
	_title.text = str(offer.get("name", "Reading the crystal..."))
	_lore.text = str(offer.get("lore", "Waiting for the account service's global offer."))
	for pair: Array in [[_bad, offer.get("bad", []), UIStyle.BAD], [_good, offer.get("good", []), UIStyle.GOOD]]:
		var column: VBoxContainer = pair[0]
		for child in column.get_children():
			column.remove_child(child)
			child.queue_free()
		for entry: Dictionary in pair[1]:
			var label := UIStyle.rich(TextMarkup.color(str(entry.text), pair[2]), 20)
			label.custom_minimum_size.x = 320
			column.add_child(label)
	var held := LegacyDefs.blessing(str(Legacy.blessing.get("id", "")))
	_current.text = "[b]Current blessing: %s[/b]" % TextMarkup.escape(str(held.get("name", "None")))
	if not held.is_empty() and str(held.id) != str(offer.get("id", "")):
		_current.text += "\n" + "\n".join((held.bad + held.good).map(func(e: Dictionary) -> String: return TextMarkup.color(str(e.text), UIStyle.BAD if float(e.value) < 0 else UIStyle.GOOD)))
