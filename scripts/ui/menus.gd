class_name Menus
extends ResponsiveUILayer
## Side-aligned title navigation and character selection, plus the in-game menu.

signal singleplayer_pressed
signal closed
signal join_requested(address: String, port: int)
signal leave_pressed
signal unstuck_pressed
signal report_pressed
signal quit_pressed

const LOGO := preload("res://assets/branding/void_lime_emblem.png")
const FADE_TIME := 0.25

var _backdrop := ColorRect.new()
var _backdrop_material := ShaderMaterial.new()
var _start_background := TextureRect.new()
var _start := Control.new()
var _start_logo: TextureRect
var _start_actions: Array[Control] = []
var _pause := Control.new()
var options := OptionsPanel.new()
var servers := ServerPanel.new()
var joining := JoinScreen.new()
var account := AccountWidget.new()
var _leave: Button
var _play_buttons: Array[Button] = []
var _from_start := true
var _root: Control
var _lobby := CharacterLobby.new()
var _start_nav: Array[Button] = []
var _build_label := UIStyle.label("",16,UIStyle.TEXT_DIM)


func _ready() -> void:
	layer = 80  # over the HUD, under loading transitions
	var root := make_ui_root()
	_root = root
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UIStyle.theme()
	_backdrop_material.shader = preload("res://shaders/menu_blur.gdshader")
	_backdrop.material = _backdrop_material
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_backdrop)
	_start_background.texture = preload("res://assets/ui/tactical/mother_tree_title.png")
	_start_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_start_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_start_background.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_start_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://shaders/menu_atmosphere.gdshader")
	_start_background.material = ink
	root.add_child(_start_background)
	_start_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Glass must sample the title artwork drawn after the menu's world backdrop.
	var copy := BackBufferCopy.new()
	copy.copy_mode=BackBufferCopy.COPY_MODE_VIEWPORT
	root.add_child(copy)

	_start.set_anchors_preset(Control.PRESET_FULL_RECT)
	_start.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_start)
	var logo := _logo(LOGO, Vector2(110, 110))
	logo.position = Vector2(50, 42)
	_start_logo = logo
	_start.add_child(logo)
	var title := UIStyle.heading("VOID OF EXILE", 56, UIStyle.TEXT)
	title.position = Vector2(174, 54)
	_start.add_child(title)
	_start_actions.append(title)
	var start_box := _column(_start)
	start_box.add_child(UIStyle.label("MAIN MENU", 16, UIStyle.TEXT_DIM))
	_play_buttons.append(_button("PLAY SINGLEPLAYER", func() -> void: singleplayer_pressed.emit()))
	_play_buttons[0].add_theme_font_override("font", UIStyle.heading_font())
	_play_buttons[0].add_theme_font_size_override("font_size", 28)
	_play_buttons.append(_button("FIND A SERVER", show_servers))
	for b in _play_buttons: start_box.add_child(b)
	start_box.add_child(_button("OPTIONS", show_options))
	start_box.add_child(_button("QUIT GAME", func() -> void: quit_pressed.emit()))
	for child: Control in start_box.get_children():
		_start_actions.append(child)
		if child is Button:
			child.set_meta("title_nav",true)
			_start_nav.append(child)
			child.mouse_entered.connect(_queue_start_highlight)
			child.mouse_exited.connect(_queue_start_highlight)
			child.focus_entered.connect(_queue_start_highlight)
			child.focus_exited.connect(_queue_start_highlight)
	_sync_start_highlight()
	_lobby.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_lobby.offset_left = -388
	_lobby.offset_right = -64
	_lobby.offset_top = -170
	_lobby.offset_bottom = 170
	_lobby.login_requested.connect(func() -> void: show_login())
	_lobby.new_requested.connect(func() -> void:
		var dialog := NewCharacterDialog.new()
		add_dialog(dialog)
		dialog.created.connect(func(id: int) -> void: Account.choose(id)))
	_start.add_child(_lobby)
	_start_actions.append(_lobby)
	_build_label.text="v%s  /  Build %s" % [Net.VERSION,BuildInfo.build_id()]
	_build_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_build_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_build_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_build_label.offset_right = -64
	_build_label.offset_bottom = -32
	_start.add_child(_build_label)
	# Bottom left: the account.
	account.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	account.grow_vertical = Control.GROW_DIRECTION_BEGIN
	account.offset_left = 64
	account.offset_bottom = -32
	account.offset_top = -32
	account.login_requested.connect(func() -> void: show_login())
	_start.add_child(account)
	Account.changed.connect(_update_play)
	_update_play()

	# Game menu: small logo top left, buttons in the middle.
	_pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_pause)
	var corner := _logo(LOGO, Vector2(150, 150))
	corner.position = Vector2(50, 32)
	_pause.add_child(corner)
	var pause_box := _column(_pause)
	pause_box.add_child(UIStyle.heading("FIELD MENU", 36, UIStyle.TEXT))
	var resume := _button("RESUME", close)
	UIStyle.button_styles(resume, "primary")
	pause_box.add_child(resume)
	pause_box.add_child(_button("Unstuck", func() -> void: unstuck_pressed.emit()))
	pause_box.add_child(_button("Options", show_options))
	pause_box.add_child(_button("Report a Player", func() -> void: report_pressed.emit()))
	_leave = _button("Leave Server", func() -> void: leave_pressed.emit())
	pause_box.add_child(_leave)
	pause_box.add_child(_button("Quit Game", func() -> void: quit_pressed.emit()))
	root.add_child(options)
	root.add_child(servers)
	root.add_child(joining)
	servers.back_requested.connect(func() -> void:
		servers.hide()
		_start.visible = true)
	servers.join_requested.connect(func(a: String, p: int) -> void: join_requested.emit(a, p))
	options.back_requested.connect(back_from_options)
	hide_all()


## Login dialog (over the start screen). can_cancel: false when nobody is
## logged in yet.
func show_login(can_cancel := true) -> LoginDialog:
	var dialog := LoginDialog.new(can_cancel or Account.is_logged_in())
	_root.add_child(dialog)
	return dialog


## A dialog of the menus' own (a new character, a death record...), on the
## menus' scaled canvas.
func add_dialog(dialog: Control) -> void:
	_root.add_child(dialog)


func _update_play() -> void:
	for b in _play_buttons:
		b.disabled = not Account.is_logged_in()
		b.tooltip_text = "" if Account.is_logged_in() else "Sign in to play"
	_queue_start_highlight()


## Lay out the final menu without showing a second logo or its actions yet.
func prepare_startup() -> void:
	show_start()
	_start_logo.modulate.a = 0.0
	for control in _start_actions: control.modulate.a = 0.0
	account.modulate.a = 0.0

func startup_logo_rect() -> Rect2:
	return _start_logo.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, _start_logo.size)

func reveal_startup() -> void:
	_start_logo.modulate.a = 1.0
	var reveal := create_tween().set_parallel(true)
	for i in _start_actions.size():
		reveal.tween_property(_start_actions[i], "modulate:a", 1.0, 0.3).set_delay(i * 0.04)
	reveal.tween_property(account, "modulate:a", 1.0, 0.3)
	await reveal.finished


func show_start() -> void:
	_from_start = true
	_show(_start, 0.35, 1.6)


func show_pause() -> void:
	_from_start = false
	_show(_pause, 0.55, 3.0)


func is_open() -> bool:
	return visible


func is_game_menu_open() -> bool:
	return visible and not _from_start


func is_options_open() -> bool:
	return visible and (options.visible or servers.visible)


## The server list (from the start screen). message: shown on it (why a
## connection ended, for instance).
func show_servers(message := "", color := UIStyle.TEXT_DIM) -> void:
	if not visible or not _from_start:
		show_start()
	_start.hide()
	options.hide()
	joining.hide()
	servers.open()
	if message != "":
		servers.say(message, color)


## The join screen over the start screen's backdrop (nothing else showing).
func show_joining(place: String, detail := "") -> void:
	if not visible or not _from_start:
		show_start()
	_start.hide()
	options.hide()
	servers.hide()
	joining.open(place, detail)


func show_options() -> void:
	_start.hide()
	_pause.hide()
	options.open_page()


func back_from_options() -> void:
	options.discard_preview()
	options.hide()
	_start.visible = _from_start
	_pause.visible = not _from_start


## Fades the menu away.
func close() -> void:
	if not visible:
		return
	var tw := create_tween()
	tw.tween_property(get_child(0), "modulate:a", 0.0, FADE_TIME)
	await tw.finished
	hide_all()
	closed.emit()


func hide_all() -> void:
	options.discard_preview()
	options.hide()
	servers.hide()
	joining.hide()
	visible = false
	_start.hide()
	_pause.hide()


func _show(page: Control, dim: float, blur: float) -> void:
	options.discard_preview()
	options.hide()
	servers.hide()
	joining.hide()
	_leave.visible = Net.is_client()
	_leave.text = "Leave Singleplayer" if Net.is_client() and Net.client.info.get("singleplayer", false) else "Leave Server"
	_start_background.visible = _from_start
	_start.visible = page == _start
	_pause.visible = page == _pause
	_backdrop_material.set_shader_parameter("dim", dim)
	_backdrop_material.set_shader_parameter("blur", blur)
	visible = true
	var root: Control = get_child(0)
	root.modulate.a = 0.0
	create_tween().tween_property(root, "modulate:a", 1.0, FADE_TIME)


func _column(parent: Control) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	box.offset_left = 64
	box.offset_top = -135
	box.offset_right = 404
	box.add_theme_constant_override("separation", 12)
	parent.add_child(box)
	return box


func _logo(texture: Texture2D, logo_size: Vector2) -> TextureRect:
	var logo := TextureRect.new()
	logo.texture = texture
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = logo_size
	logo.size = logo_size
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return logo


func _button(caption: String, action: Callable) -> Button:
	var b := UIStyle.button(caption)
	b.custom_minimum_size = Vector2(340, 58)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font", UIStyle.heading_font())
	b.add_theme_font_size_override("font_size", 26)
	b.pressed.connect(action)
	return b


func _spacer(height: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	return c

func _queue_start_highlight() -> void:
	_sync_start_highlight.call_deferred()

func _sync_start_highlight() -> void:
	if _start_nav.is_empty(): return
	var active: Button=null
	var hovered := false
	for button in _start_nav:
		if button.is_hovered() and not button.disabled: active=button; hovered=true; break
	if not hovered:
		for button in _start_nav:
			if button.has_focus() and not button.disabled: active=button; break
	for button in _start_nav:
		var selected := button==active
		if button.has_meta("title_selected") and bool(button.get_meta("title_selected"))==selected: continue
		button.set_meta("title_selected",selected)
		UIStyle.button_styles(button,"primary" if selected else "stone")
		button.add_theme_font_override("font",UIStyle.heading_font())
		button.add_theme_font_size_override("font_size",28)
