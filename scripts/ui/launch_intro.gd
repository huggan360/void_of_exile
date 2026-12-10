extends CanvasLayer
## Reveal the branding, then move the same logo into the prepared start menu.
signal finished

var _root := Control.new()
var _background := TextureRect.new()
var _logo_group := Control.new()
var _logo_shadow: TextureRect
var _menu: Menus
var _move_progress := 0.0


func _ready() -> void:
	layer = 120
	add_child(_root)
	# Size explicitly: this root belongs to a CanvasLayer, not a Control.
	_resize()
	get_viewport().size_changed.connect(_resize)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	var black := ColorRect.new()
	black.color = Color.BLACK
	_root.add_child(black)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://shaders/menu_atmosphere.gdshader")
	_background.material = ink
	_background.texture = preload("res://assets/ui/tactical/mother_tree_title.png")
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_background.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_background)
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.modulate.a = 0.0
	_root.add_child(_logo_group)
	_logo_group.anchor_left = 0.34
	_logo_group.anchor_top = 0.325
	_logo_group.anchor_right = 0.66
	_logo_group.anchor_bottom = 0.675
	_logo_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo_group.modulate.a = 0.0
	for is_shadow in [true, false]:
		var logo := TextureRect.new()
		logo.texture = preload("res://assets/branding/void_lime_emblem.png")
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_logo_group.add_child(logo)
		logo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if is_shadow:
			_logo_shadow = logo
			logo.modulate = Color(0.0, 0.0, 0.0, 0.4)
			logo.position.y += 7.0


func play(menu: Menus = null) -> void:
	_menu = menu
	if is_instance_valid(_menu): _logo_group.set_anchors_preset(Control.PRESET_TOP_LEFT)
	# Preferences are applied by AppSettings before Main starts. Give the
	# desktop time to finish the fullscreen switch before starting the clock.
	await get_tree().process_frame
	await get_tree().create_timer(0.25).timeout
	await get_tree().process_frame
	_resize()
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_background, "modulate:a", 1.0, 0.6)
	tween.tween_property(_logo_group, "modulate:a", 1.0, 0.5)
	tween.tween_interval(0.15)
	await tween.finished
	if is_instance_valid(menu):
		var move := create_tween().set_parallel(true)
		move.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		move.tween_method(func(weight: float) -> void:
			_move_progress = weight
			_place_logo(), 0.0, 1.0, 0.6)
		move.tween_property(_logo_shadow, "modulate:a", 0.0, 0.6)
		await move.finished
		# Identical background and logo geometry: hand over without fading either.
		hide()
		await menu.reveal_startup()
	finished.emit()
	queue_free()


func _resize() -> void:
	_root.size = get_viewport().get_visible_rect().size
	_place_logo()

func _place_logo() -> void:
	if not is_instance_valid(_menu): return
	# Match the actual menu size from the first visible frame. Only translate.
	var target := _menu.startup_logo_rect()
	_logo_group.size = target.size
	var center := (_root.size - target.size) * 0.5
	_logo_group.position = center.lerp(target.position, _move_progress)


func _input(event: InputEvent) -> void:
	# Keep clicks and keys from reaching the menu during the reveal.
	if event is InputEventKey or event is InputEventMouse or event is InputEventJoypadButton or event is InputEventJoypadMotion or event is InputEventScreenTouch or event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()
