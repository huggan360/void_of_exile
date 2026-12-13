class_name PlayerCard
extends PanelContainer
## A player's card, opened by clicking their name in the chat: their level
## and name, their four gear slots (rest on one for the item) and Tell / Go /
## Invite / Friend. The server answers with what they wear (SocialClient
## `inspected`, RealmTravel.inspect). Click elsewhere or press Esc to close.

const WAIT := 3.0  # seconds before a card with no answer says they're offline

var social: SocialClient
var chat: ChatPanel
var tooltip: ItemTooltip

var _name := ""
var _here := false
var _answered := false
var _waited := 0.0
var _level := UIStyle.label("", UIStyle.SIZE_SMALL, UIStyle.ACCENT)
var _title := UIStyle.heading("", 30, UIStyle.TEXT)
var _slots: Array[ItemSlot] = []
var _tell: Button
var _go: Button
var _invite: Button
var _friend: Button


func _ready() -> void:
	top_level = true
	z_index = 50
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", UIStyle.flat(UIStyle.SURFACE, Color.TRANSPARENT, 10, 18))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_level.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(_level)
	head.add_child(_title)
	column.add_child(head)
	var gear := HBoxContainer.new()
	gear.add_theme_constant_override("separation", int(ItemSlot.SLOT_GAP))
	for slot_name: String in PlayerStats.GEAR_SLOTS:
		var slot := ItemSlot.new(slot_name.capitalize())  # no stats: read only
		slot.hovered.connect(func(_s: ItemSlot, item: Item) -> void: if tooltip: tooltip.show_item(item))
		slot.unhovered.connect(func() -> void: if tooltip: tooltip.hide())
		gear.add_child(slot)
		_slots.append(slot)
	column.add_child(gear)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	_tell = _action(actions, "Tell", _on_tell)
	_go = _action(actions, "Go", _on_go)
	_invite = _action(actions, "Invite", _on_invite)
	_friend = _action(actions, "Friend", _on_friend)
	column.add_child(actions)
	social.inspected.connect(_on_inspected)
	hide()


func _action(row: HBoxContainer, caption: String, action: Callable) -> Button:
	var button := UIStyle.button(caption)
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", UIStyle.SIZE_SMALL)
	button.pressed.connect(action)
	row.add_child(button)
	return button


## Opens the card for a name, next to `anchor` (screen), and asks the server for the rest.
func show_for(player_name: String, anchor: Vector2) -> void:
	_name = player_name
	_answered = false
	_waited = 0.0
	_here = false
	_title.text = player_name
	_level.text = ""
	for slot in _slots: slot.set_item(null)
	_refresh_buttons()
	show()
	reset_size()
	_place.call_deferred(anchor)
	social.inspect(player_name)


func close() -> void:
	if tooltip: tooltip.hide()
	hide()


func _place(anchor: Vector2) -> void:
	reset_size()
	var screen := get_viewport_rect().size
	var at := anchor + Vector2(18, -size.y - 10)
	global_position = at.clamp(Vector2(8, 8), screen - size - Vector2(8, 8))


func _on_inspected(card: Dictionary) -> void:
	if not visible or str(card.get("name", "")).to_lower() != _name.to_lower(): return
	_answered = true
	_name = str(card.name)
	_title.text = _name
	_level.text = "Lv %d" % int(card.get("level", 1))
	_here = bool(card.get("here", false))
	var gear: Dictionary = card.get("gear", {})
	for i in _slots.size():
		var id := str(gear.get(PlayerStats.GEAR_SLOTS[i], ""))
		_slots[i].set_item(Items.make(id) if id != "" and Items.exists(id) else null)
	_refresh_buttons()
	reset_size()


func _process(delta: float) -> void:
	if not visible or _answered: return
	_waited += delta
	if _waited >= WAIT:
		_answered = true
		_level.text = "Offline"
		_refresh_buttons()


func _refresh_buttons() -> void:
	var me := _name.to_lower() == social.my_name.to_lower()
	var online := _level.text != "Offline"
	_tell.disabled = me
	_go.disabled = me or not online
	_invite.disabled = me or not online or social.in_party(_name) or not social.is_leader()
	var friend := Account.friend_list.any(func(f: Dictionary) -> bool: return str(f.username).to_lower() == _name.to_lower())
	_friend.text = "Friends" if friend else "Friend"
	_friend.disabled = me or friend


func _on_tell() -> void:
	close()
	if chat: chat.open("/t %s " % _name)


## In your realm: teleport (the map's shared cooldown); elsewhere: join them.
func _on_go() -> void:
	close()
	if _here and Net.is_client() and Net.client != null: Net.client.send_action("map_tp", [_name])
	else: social.join_friend(_name)


func _on_invite() -> void:
	social.party_op("invite", _name)
	_invite.disabled = true


func _on_friend() -> void:
	_friend.disabled = true
	_friend.text = "Sent"
	await Account.add_friend(_name)


## A click outside the card or Esc closes it.
func _input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventMouseButton and event.pressed and not get_global_rect().has_point(event.position):
		close()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
