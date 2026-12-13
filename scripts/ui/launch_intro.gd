extends CanvasLayer
## Reveal the branding, prepare every shader and effect (PipelineWarmup) with
## a loading bar under the logo, then move the same logo into the prepared
## start menu once the bar has gone.
signal finished

## Main's PipelineWarmup; null skips the loading step.
var warmup: Node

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
	await _load_shaders()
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


## The loading bar at the bottom while the shaders compile; gone before the logo moves.
func _load_shaders() -> void:
	if not is_instance_valid(warmup) or warmup.get("_done") or DisplayServer.get_name() == "headless": return
	var box := VBoxContainer.new()
	box.anchor_left = 0.3
	box.anchor_right = 0.7
	box.anchor_top = 0.86
	box.anchor_bottom = 0.86
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.modulate.a = 0.0
	_root.add_child(box)
	var title := Label.new()
	title.text = "Loading"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", UIStyle.TEXT)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	title.add_theme_font_size_override("font_size", 22)
	box.add_child(title)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 8
	bar.max_value = 1.0
	bar.step = 0.0
	var back := StyleBoxFlat.new()
	back.bg_color = Color(UIStyle.BG, 0.75)
	back.border_color = UIStyle.OUTLINE
	back.set_border_width_all(1)
	back.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = UIStyle.ACCENT
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", back)
	bar.add_theme_stylebox_override("fill", fill)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(bar)
	var count := Label.new()
	count.text = "Shaders"
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.add_theme_color_override("font_color", UIStyle.TEXT_DIM)
	count.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	count.add_theme_font_size_override("font_size", UIStyle.SIZE_SMALL)
	box.add_child(count)
	var shown := func(done: int, total: int) -> void:
		count.text = "Shaders %d of %d" % [done, total]
		bar.value = float(done) / maxf(1.0, float(total))
	warmup.connect("progressed", shown)
	create_tween().tween_property(box, "modulate:a", 1.0, 0.25)
	await warmup.prepare(func(_p: float) -> void: pass)
	warmup.disconnect("progressed", shown)
	title.text = "Ready"
	bar.value = 1.0
	var out := create_tween()
	out.tween_interval(0.2)
	out.tween_property(box, "modulate:a", 0.0, 0.3)
	await out.finished
	box.queue_free()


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
