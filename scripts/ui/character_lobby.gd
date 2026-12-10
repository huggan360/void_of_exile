class_name CharacterLobby
extends PanelContainer
## Title-screen selection uses the real account roster and real equipped models.
signal new_requested
signal login_requested
var _avatar := CharacterAvatar.new("archer", 220, true)
var _name := UIStyle.heading("", 32, UIStyle.TEXT)
var _detail := UIStyle.label("", 18, UIStyle.TEXT_DIM)
var _index := UIStyle.label("", 16, UIStyle.TEXT_DIM)
var _previous := UIStyle.button("<")
var _next := UIStyle.button(">")
var _create := UIStyle.button("New Character")

func _ready() -> void:
	add_theme_stylebox_override("panel", UIStyle.ornament_panel())
	custom_minimum_size.x = 320
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	add_child(column)
	column.add_child(UIStyle.label("SELECT EXILE", 16, UIStyle.ACCENT))
	_avatar.full_body = true
	_avatar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_avatar)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_name)
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_detail)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	for button in [_previous, _next]:
		UIStyle.button_styles(button,"selector")
		button.custom_minimum_size = Vector2(44,40)
	_previous.pressed.connect(_cycle.bind(-1))
	_next.pressed.connect(_cycle.bind(1))
	row.add_child(_previous)
	_index.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_index.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_index.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_index)
	row.add_child(_next)
	column.add_child(row)
	_create.custom_minimum_size.y = 42
	_create.pressed.connect(func() -> void:
		if Account.is_logged_in(): new_requested.emit()
		else: login_requested.emit())
	column.add_child(_create)
	Account.changed.connect(refresh)
	refresh()

func refresh() -> void:
	var roster := Account.characters()
	var current := Account.character()
	var has_character := not current.is_empty() and Account.is_logged_in()
	_avatar.visible = has_character
	if has_character:
		var class_id := str(current.get("class", "archer"))
		_avatar.set_class(class_id)
		_avatar.set_gear(current.get("gear", {}))
		_name.text = PlayerClasses.display_name(class_id).to_upper()
		_detail.text = "Level %d  /  %s" % [int(current.get("level", 1)), Account.username()]
		var index := 0
		for i in roster.size():
			if int(roster[i].id) == Account.character_id(): index = i
		_index.text = "%02d / %02d" % [index + 1, roster.size()]
	else:
		_name.text = "YOUR NEXT EXILE"
		_detail.text = "Create a character to begin your journey." if Account.is_logged_in() else "Sign in to choose your character."
		_index.text = "NO CHARACTER"
	_previous.disabled = not has_character or roster.size() < 2
	_next.disabled = _previous.disabled
	_create.text = "New Character" if Account.is_logged_in() else "Sign In"
	_create.disabled = Account.is_logged_in() and roster.size() >= Account.slots()

func _cycle(direction: int) -> void:
	var roster := Account.characters()
	if roster.is_empty(): return
	var index := 0
	for i in roster.size():
		if int(roster[i].id) == Account.character_id(): index = i
	Account.choose(int(roster[posmod(index + direction, roster.size())].id))
