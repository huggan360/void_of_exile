class_name TradePanel
extends PanelContainer
## A trader's rows (Exchanges, docs/NPCS.md), on the right while you talk to them, your
## backpack on the left. Each row: what you give on the left (green when you carry
## enough, red when not), what you get on the right, and a Trade button. The Hunter
## shows when his board changes. Kept as plain as the shop panel.

signal item_hovered(item: Item)
signal item_unhovered

const GOOD := Color("8fe39a")
const SHORT := Color("ff8a7a")

var stats: PlayerStats
var interaction: InteractionCard
var npc := ""
var _target: InteractionTarget
var _title := UIStyle.heading("", 24)
var _note := UIStyle.label("", UIStyle.SIZE_SMALL, UIStyle.TEXT_DIM)
var _rows := VBoxContainer.new()
var _hour := -1
var _waiting := 0.0
var _buttons := {}  # offer id -> Button
## Stays open without a conversation (previews).
var pinned := false


func _init(p_stats: PlayerStats) -> void:
	stats = p_stats


func _ready() -> void:
	add_to_group("trade_panels")
	add_theme_stylebox_override("panel", UIStyle.ornament_panel())
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_note)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(600, 430)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_rows.add_theme_constant_override("separation", 6)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	stats.changed.connect(_refresh)
	Account.dots_changed.connect(func(_t: int, _g: int, _s: String) -> void: _refresh())
	hide()


func open_for(target: InteractionTarget, p_npc: String) -> void:
	_target = target
	npc = p_npc
	_title.text = str(Exchanges.NPCS.get(npc, {}).get("name", "Trader"))
	_title.add_theme_color_override("font_color", UIStyle.ACCENT)
	show()
	UIStyle.reveal(self)
	_rebuild()


func close() -> void:
	_target = null
	hide()
	item_unhovered.emit()


func _process(delta: float) -> void:
	if not visible: return
	if not pinned and (interaction == null or not interaction.opened or interaction.target != _target):
		close()
		return
	_waiting = maxf(0.0, _waiting - delta)
	if Exchanges.hour_now() != _hour: _rebuild()
	if npc == "hunter": _note.text = "New bounties in %dm" % maxi(1, Exchanges.seconds_left() / 60)


func _rebuild() -> void:
	_hour = Exchanges.hour_now()
	for child in _rows.get_children(): child.queue_free()
	_buttons.clear()
	_note.text = str(Exchanges.NPCS.get(npc, {}).get("title", ""))
	var rows := Exchanges.offers(npc, _hour)
	# What you can make right now first.
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _can(a) and not _can(b))
	for row: Dictionary in rows: _rows.add_child(_row(row))
	_refresh()


func _row(row: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var style := UIStyle.flat(Color(UIStyle.BG_LIGHT, 0.6), Color.TRANSPARENT, 8, 8)
	panel.add_theme_stylebox_override("panel", style)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	panel.add_child(line)
	for pair: Array in row.give: line.add_child(_slot(str(pair[0]), int(pair[1]), true))
	if int(row.cost) > 0: line.add_child(_dots(int(row.cost), true))
	var arrow := UIStyle.heading(">", 26, UIStyle.TEXT_DIM)
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(arrow)
	for pair: Array in row.get: line.add_child(_slot(str(pair[0]), int(pair[1]), false))
	if int(row.dots) > 0: line.add_child(_dots(int(row.dots), false))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(spacer)
	var button := Button.new()
	button.text = "Trade"
	UIStyle.button_styles(button, "green")
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(110, 42)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var id := str(row.id)
	button.pressed.connect(func() -> void: _trade(id))
	line.add_child(button)
	_buttons[id] = {button = button, row = row}
	return panel


func _slot(id: String, count: int, give: bool) -> Control:
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override("separation", 0)
	var item := Items.make(id)
	var slot := ItemSlot.new()
	if item:
		item.count = count
		slot.set_item(item)
	slot.hovered.connect(func(_s: ItemSlot, it: Item) -> void: item_hovered.emit(it))
	slot.unhovered.connect(func() -> void: item_unhovered.emit())
	cell.add_child(slot)
	if give:
		var have := Exchanges.count(stats, id)
		var label := UIStyle.label("%d/%d" % [mini(have, 999), count], UIStyle.SIZE_SMALL, GOOD if have >= count else SHORT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.name = "Have"
		label.set_meta("need", [id, count])
		cell.add_child(label)
	return cell


func _dots(value: int, cost: bool) -> Control:
	var row := DotsCounter.amount(value, UIStyle.SIZE_NORMAL)
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if cost: row.modulate = GOOD if Account.dots() >= value else SHORT
	return row


func _can(row: Dictionary) -> bool:
	return Exchanges.can_give(stats, row) and Account.dots() >= int(row.cost)


func _refresh() -> void:
	if not visible: return
	for id: String in _buttons:
		var entry: Dictionary = _buttons[id]
		(entry.button as Button).disabled = _waiting > 0.0 or not _can(entry.row) or not Net.is_client()
	for label: Node in _rows.find_children("Have", "Label", true, false):
		var need: Array = label.get_meta("need", [])
		if need.is_empty(): continue
		var have := Exchanges.count(stats, str(need[0]))
		(label as Label).text = "%d/%d" % [mini(have, 999), int(need[1])]
		(label as Label).add_theme_color_override("font_color", GOOD if have >= int(need[1]) else SHORT)


func _trade(id: String) -> void:
	if _waiting > 0.0 or not Net.is_client(): return
	_waiting = 0.8
	GameAudio.play("ui.purchase", Vector3.INF, {cooldown = 0.3})
	Net.client.send_action("trade", [npc, id, _hour])
	_refresh()
