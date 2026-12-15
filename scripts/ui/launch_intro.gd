extends CanvasLayer
## The launch sequence, before the start menu:
##   1. Cinematic (any key skips it): a painted starfield the camera flies
##      into, a dive at a steady zoom through the intro plates
##      (assets/ui/boot/intro, BootPlate), each opening out of the previous
##      one's focus light, a pull back out into the stars, then the Plainshow
##      and Godot Engine marks.
##   2. Loading: the loading plates (assets/ui/boot/plates) drift slowly
##      behind a glass card while every shader and effect compiles
##      (PipelineWarmup, its shader files on worker threads).
##   3. The title artwork and emblem fade in, and the emblem moves into the
##      prepared start menu.
## The cinematic runs on one clock (`_t`), so its sound (boot_cinematic.ogg,
## built by tools/build_boot_sound.py from the same times) stays in sync.
signal finished

## Main's PipelineWarmup; null skips the loading step.
var warmup: Node

const STARS_IN := 0.3
## The star at the centre opens into the first plate.
const DIVE := 3.0
const PLATE_STEP := 1.75
const OPEN_TIME := 0.5
const PULL_TIME := 1.2
const MARK_TIME := 3.3
## The dive's steady zoom: the mid layer grows by e^(ZOOM_RATE * seconds),
## the same speed in every plate, so the cuts never change pace.
const ZOOM_RATE := 0.2
## Loading screen: seconds per plate, its crossfade, and its slow push.
const LOADING_PLATE := 11.0
const LOADING_FADE := 2.5
const LOADING_PUSH := 0.012
const LOADING_MIN := 2.2
## The longest step the loading drift takes in one frame (seconds).
const DRIFT_STEP := 1.0 / 30.0

var _root := Control.new()
var _stars := ColorRect.new()
var _plates: Array[BootPlate] = []
var _loading_plates: Array[BootPlate] = []
var _marks: Array[Dictionary] = []
var _curtain := ColorRect.new()
var _background := TextureRect.new()
var _logo_group := Control.new()
var _logo_shadow: TextureRect
var _menu: Menus
var _move_progress := 0.0
var _music := AudioStreamPlayer.new()
## A music bed under the cinematic and the loading screen (one of the game's
## own scores), faded out as the start menu appears.
var _bed := AudioStreamPlayer.new()
const BED := "res://assets/audio/music/space_theme.ogg"
const BED_DB := -6.0
var _t := 0.0
var _zoom := 0.0
var _playing := false
var _skipped := false
var _pull_out := 0.0
var _studio := 0.0
var _engine := 0.0
var _end := 0.0


func _ready() -> void:
	layer = 120
	add_child(_root)
	# Size explicitly: this root belongs to a CanvasLayer, not a Control.
	_resize()
	get_viewport().size_changed.connect(_resize)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	var black := ColorRect.new()
	black.color = Color.BLACK
	_fill(black)
	_stars.material = ShaderMaterial.new()
	(_stars.material as ShaderMaterial).shader = preload("res://shaders/boot_starfield.gdshader")
	_fill(_stars)
	_stars.visible = false
	var sky := _stars.material as ShaderMaterial
	for layer in ["backdrop", "dust"]:
		var path := "res://assets/ui/boot/intro/space_%s.webp" % layer
		if not ResourceLoader.exists(path): continue
		sky.set_shader_parameter(layer, load(path))
		sky.set_shader_parameter("painted", true)
	# The dive has its own art; the loading screen drifts over the plates.
	_plates = _make_plates(BootPlate.catalog(BootPlate.INTRO, "intro.json"))
	_loading_plates = _make_plates(BootPlate.catalog(BootPlate.PLATES, "plates.json"))
	if _plates.is_empty(): _plates = _loading_plates
	# The studio mark alone for now; its name and "presents" line may return:
	# _make_mark("res://assets/ui/boot/logos/plainshow_emblem.png", "PLAINSHOW", "presents", false)
	_marks.append(_make_mark("res://assets/ui/boot/logos/plainshow_emblem.png", "", "", false))
	_marks.append(_make_mark("res://assets/ui/boot/logos/godot_emblem.png", "GODOT ENGINE", "", true))
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://shaders/menu_atmosphere.gdshader")
	_background.material = ink
	_background.texture = preload("res://assets/ui/tactical/mother_tree_title.png")
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_background.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_fill(_background)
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
	_curtain.color = Color.BLACK
	_curtain.modulate.a = 0.0
	_fill(_curtain)
	_music.stream = load("res://assets/audio/music/boot_cinematic.ogg") if ResourceLoader.exists("res://assets/audio/music/boot_cinematic.ogg") else null
	_music.bus = "Music" if AudioServer.get_bus_index("Music") >= 0 else "Master"
	add_child(_music)
	_bed.stream = load(BED) if ResourceLoader.exists(BED) else null
	_bed.bus = _music.bus
	add_child(_bed)
	var count := _plates.size()
	_pull_out = DIVE + count * PLATE_STEP - 0.15 if count > 0 else DIVE
	_studio = _pull_out + (PULL_TIME if count > 0 else 0.0)
	_engine = _studio + MARK_TIME
	_end = _engine + MARK_TIME - 0.4


func _make_plates(entries: Array) -> Array[BootPlate]:
	var made: Array[BootPlate] = []
	for entry: Variant in entries:
		var plate := BootPlate.make(entry)
		if plate == null: continue
		plate.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_fill(plate)
		plate.visible = false
		made.append(plate)
	return made


func _fill(control: Control) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(control)
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## A studio/engine mark: the emblem with a small line and its name under it.
func _make_mark(path: String, title: String, line: String, line_above: bool) -> Dictionary:
	var group := VBoxContainer.new()
	group.alignment = BoxContainer.ALIGNMENT_CENTER
	group.add_theme_constant_override("separation", 6)
	_fill(group)
	group.modulate.a = 0.0
	var emblem := TextureRect.new()
	emblem.texture = load(path) if ResourceLoader.exists(path) else null
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shine := ShaderMaterial.new()
	shine.shader = preload("res://shaders/boot_logo.gdshader")
	emblem.material = shine
	if title.is_empty():
		group.add_child(emblem)
		return {group = group, emblem = emblem, shine = shine, scale = 1.3}
	var spaced := FontVariation.new()
	spaced.base_font = UIStyle.heading_font()
	var name_label := UIStyle.heading(title, 44, UIStyle.TEXT)
	name_label.add_theme_font_override("font", spaced)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var small := UIStyle.label(line.to_upper(), 17, UIStyle.TEXT_DIM)
	var small_font := FontVariation.new()
	small_font.base_font = UIStyle.bold()
	small_font.spacing_glyph = 6
	small.add_theme_font_override("font", small_font)
	small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	small.visible = not line.is_empty()
	if line_above: group.add_child(small)
	group.add_child(emblem)
	group.add_child(name_label)
	if not line_above: group.add_child(small)
	return {group = group, emblem = emblem, shine = shine, title = name_label, spacing = spaced, line = small, scale = 1.0}


func play(menu: Menus = null) -> void:
	_menu = menu
	if is_instance_valid(_menu): _logo_group.set_anchors_preset(Control.PRESET_TOP_LEFT)
	# Preferences are applied by AppSettings before Main starts. Give the
	# desktop time to finish the fullscreen switch before starting the clock.
	await get_tree().process_frame
	await get_tree().create_timer(0.25).timeout
	await get_tree().process_frame
	_resize()
	if DisplayServer.get_name() != "headless" and not "--no-intro" in OS.get_cmdline_user_args():
		await _cinematic()
	await _loading()
	if _bed.playing: create_tween().tween_property(_bed, "volume_db", -60.0, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	var title := create_tween().set_parallel(true)
	title.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	title.tween_property(_background, "modulate:a", 1.0, 0.8)
	title.tween_property(_logo_group, "modulate:a", 1.0, 0.6).set_delay(0.25)
	await title.finished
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


#region Cinematic

func _cinematic() -> void:
	await _prime()
	_stars.visible = true
	_t = 0.0
	_playing = true
	if _music.stream: _music.play()
	_start_bed()
	while _t < _end and not _skipped:
		await get_tree().process_frame
	_playing = false
	if _skipped:
		var out := create_tween()
		out.tween_property(_curtain, "modulate:a", 1.0, 0.35)
		if _music.playing: create_tween().tween_property(_music, "volume_db", -60.0, 0.9)
		await out.finished
	_stars.visible = false
	for plate in _plates: plate.visible = false
	for mark in _marks: mark.group.visible = false


## Behind black: wait for the plates' worker decoding, then draw every plate
## and mark once so textures and canvas shaders are on the GPU before the
## clock starts (otherwise each cut hitches on its first frame).
func _prime() -> void:
	_curtain.modulate.a = 1.0
	var waited := 0.0
	var all := _plates + _loading_plates
	while waited < 3.0 and not all.all(func(plate: BootPlate) -> bool: return plate.ready_to_draw()):
		await get_tree().process_frame
		waited += get_process_delta_time()
	_stars.visible = true
	for plate in all:
		plate.visible = true
		plate.set_reveal(_root.size * 0.5, 2.0)
		plate.queue_redraw()
	for mark in _marks:
		mark.group.visible = true
		mark.group.modulate.a = 0.01
	for frame in 2: await RenderingServer.frame_post_draw
	for plate in all: plate.visible = false
	for mark in _marks:
		mark.group.visible = false
		mark.group.modulate.a = 0.0
	_curtain.modulate.a = 0.0


func _start_bed() -> void:
	if _bed.stream == null or _bed.playing or DisplayServer.get_name() == "headless": return
	_bed.volume_db = -40.0
	_bed.play()
	create_tween().tween_property(_bed, "volume_db", BED_DB, 2.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if not _playing: return
	_t += delta
	_frame(_t, delta)


## Everything on screen at cinematic time `t`.
func _frame(t: float, delta: float) -> void:
	var view := _root.size
	var count := _plates.size()
	# Stars: a slow drift that eases into the dive, backs away on the
	# pull-out, then settles behind the marks.
	var speed := 0.05 + 0.75 * pow(smoothstep(0.8, DIVE, t), 2.0)
	var flare := pow(smoothstep(1.2, DIVE, t), 2.5) * (1.0 - smoothstep(DIVE, DIVE + 0.35, t))
	if count > 0 and t > _pull_out:
		var back := clampf((t - _pull_out) / PULL_TIME, 0.0, 1.0)
		speed = lerpf(-0.9, 0.03, smoothstep(0.0, 1.0, (t - _pull_out) / (PULL_TIME + 1.0)))
		flare = maxf(flare, smoothstep(0.4, 1.0, back) * (1.0 - smoothstep(_studio, _studio + 0.9, t)))
	elif count == 0 and t > DIVE:
		speed = 0.03
	_zoom += speed * delta
	var sky := _stars.material as ShaderMaterial
	sky.set_shader_parameter("zoom", _zoom)
	sky.set_shader_parameter("speed", speed)
	sky.set_shader_parameter("flare", flare)
	sky.set_shader_parameter("aspect", Vector2(view.x / maxf(1.0, view.y), 1.0))
	sky.set_shader_parameter("fade", smoothstep(STARS_IN, 2.2, t) * (1.0 - smoothstep(_end - 0.8, _end, t)))
	# Plates: each opens as a growing circle of light at the previous one's
	# focus and flies on at the same steady zoom.
	var covered := false
	var cover := view.length() * 1.15
	for k in count:
		var plate := _plates[k]
		var local := t - (DIVE + k * PLATE_STEP)
		var next_open := k + 1 < count and t - (DIVE + (k + 1) * PLATE_STEP) > OPEN_TIME
		plate.visible = local >= 0.0 and not next_open and (k + 1 < count or t < _studio)
		if not plate.visible: continue
		var zoom := ZOOM_RATE * local
		var center := view * 0.5 if k == 0 else _plates[k - 1].focus_on_screen()
		var opening := clampf(local / OPEN_TIME, 0.0, 1.0)
		# Exponential growth: a pinpoint that opens at an even, rising pace.
		var radius := 3.0 * pow(cover / 3.0, opening) if opening < 1.0 else cover * 2.0
		var flash := sin(opening * PI) * 1.2
		if k == count - 1 and t > _pull_out:
			# The pull-out: the camera backs away and the plate closes into its star.
			var back := clampf((t - _pull_out) / PULL_TIME, 0.0, 1.0)
			var at := ZOOM_RATE * (_pull_out - (DIVE + k * PLATE_STEP))
			zoom = at - (at + 0.25) * (1.0 - pow(1.0 - back, 2.0))
			center = plate.focus_on_screen().lerp(view * 0.5, smoothstep(0.0, 0.7, back))
			radius = 3.0 * pow(cover / 3.0, pow(1.0 - back, 1.4))
			flash = smoothstep(0.4, 1.0, back) * 0.9
		plate.travel = BootPlate.travel_for_zoom(zoom)
		plate.set_reveal(center, radius, flash)
		covered = covered or (opening >= 1.0 and t <= _pull_out)
	_stars.visible = not covered
	# Studio, then engine: each materialises in the light and fades away.
	for index in _marks.size():
		_mark_frame(_marks[index], t - (_studio if index == 0 else _engine), view)


func _mark_frame(mark: Dictionary, local: float, view: Vector2) -> void:
	var group: VBoxContainer = mark.group
	group.visible = local > -0.2 and local < MARK_TIME
	if not group.visible: return
	var emblem: TextureRect = mark.emblem
	var height := view.y * 0.36 * float(mark.scale)
	emblem.custom_minimum_size = Vector2(height, height)
	var shine: ShaderMaterial = mark.shine
	shine.set_shader_parameter("reveal", smoothstep(-0.1, 1.0, local))
	shine.set_shader_parameter("sweep", lerpf(-0.5, 1.6, smoothstep(0.8, 2.2, local)))
	shine.set_shader_parameter("glow", smoothstep(0.6, 1.4, local) * (0.8 + 0.2 * sin(local * 3.0)))
	group.modulate.a = 1.0 - smoothstep(MARK_TIME - 0.75, MARK_TIME - 0.2, local)
	# A slow, even push in for the whole time on screen.
	group.pivot_offset = view * 0.5
	var push := 0.95 + 0.07 * (local + 0.2) / (MARK_TIME + 0.2)
	group.scale = Vector2(push, push)
	if not mark.has("title"): return
	var title: Label = mark.title
	var line: Label = mark.line
	title.add_theme_font_size_override("font_size", int(view.y * 0.062))
	line.add_theme_font_size_override("font_size", int(clampf(view.y * 0.022, 15.0, 34.0)))
	var words := smoothstep(0.55, 1.3, local)
	title.modulate.a = words
	line.modulate.a = smoothstep(0.9, 1.6, local)
	# The name settles from wide tracking to its final spacing.
	(mark.spacing as FontVariation).spacing_glyph = int(lerpf(26.0, 9.0, 1.0 - pow(1.0 - words, 3.0)) * view.y / 900.0)

#endregion


#region Loading

## The layered plates drift behind a glass card while shaders compile.
func _loading() -> void:
	_start_bed()
	var prepare: bool = is_instance_valid(warmup) and not warmup.get("_done") and DisplayServer.get_name() != "headless"
	var stage := Control.new()
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(stage)
	_root.move_child(stage, _background.get_index())
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var art := Control.new()
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# A different order every launch, so regular players see them all.
	_loading_plates.shuffle()
	for plate in _loading_plates:
		plate.reparent(art, false)
		plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		plate.visible = false
		plate.modulate.a = 0.0
		plate.open_fully()
	var card := _loading_card(stage)
	_curtain.modulate.a = 1.0
	create_tween().tween_property(_curtain, "modulate:a", 0.0, 0.6)
	var started := Time.get_ticks_msec()
	# The drift runs on its own clock, each frame's step capped: a frame
	# held up by a compile pauses the plates instead of making them jump.
	var clock := [0.0]
	var step := func() -> float:
		clock[0] += minf(get_process_delta_time(), DRIFT_STEP)
		return clock[0]
	var running := [true]
	if prepare:
		var shown := func(done: int, total: int) -> void:
			card.count.text = "%d / %d" % [done, total]
			card.bar.value = float(done) / maxf(1.0, float(total))
		warmup.connect("progressed", shown)
		var compile := func() -> void:
			await warmup.prepare(func(_p: float) -> void: pass)
			running[0] = false
		compile.call()
		while running[0] or Time.get_ticks_msec() - started < LOADING_MIN * 1000.0:
			_drift(art, step.call(), card)
			await get_tree().process_frame
		warmup.disconnect("progressed", shown)
	else:
		while Time.get_ticks_msec() - started < LOADING_MIN * 500.0:
			_drift(art, step.call(), card)
			await get_tree().process_frame
	card.status.text = "Ready"
	card.bar.value = 1.0
	card.count.text = ""
	var out := create_tween()
	out.tween_interval(0.15)
	out.tween_property(card.panel, "modulate:a", 0.0, 0.3)
	await out.finished
	# Keep the plates drifting under the title crossfade.
	var settle := create_tween()
	settle.tween_method(func(_extra: float) -> void:
		_drift(art, step.call(), card), 0.0, 1.0, 0.9)
	await get_tree().process_frame
	settle.finished.connect(stage.queue_free)


## Crossfade the plates in turn, each with a slow push toward its focus.
func _drift(art: Control, seconds: float, card: Dictionary) -> void:
	if _loading_plates.is_empty(): return
	var count := _loading_plates.size()
	var current := int(seconds / LOADING_PLATE) % count
	var local := fmod(seconds, LOADING_PLATE)
	for k in count:
		var plate := _loading_plates[k]
		var age := -1.0
		if k == current: age = local
		elif k == (current + count - 1) % count and seconds >= LOADING_PLATE: age = local + LOADING_PLATE
		plate.visible = age >= 0.0 and age < LOADING_PLATE + LOADING_FADE
		if not plate.visible: continue
		plate.travel = BootPlate.travel_for_zoom(LOADING_PUSH * age)
		plate.modulate.a = 1.0 if seconds < LOADING_FADE else smoothstep(0.0, LOADING_FADE, age)
		art.move_child(plate, -1 if k == current else 0)
	var caption: String = _loading_plates[current].caption
	if card.caption.text != caption.to_upper():
		card.caption.text = caption.to_upper()
		card.caption.modulate.a = 0.0
		create_tween().tween_property(card.caption, "modulate:a", 1.0, 0.6)


## The graphite glass card at the bottom: emblem and place on the left,
## compile progress on the right.
func _loading_card(stage: Control) -> Dictionary:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel())
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(panel)
	panel.anchor_left = 0.05
	panel.anchor_right = 0.95
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_top = -132
	panel.offset_bottom = -44
	UIStyle.add_glass(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	panel.add_child(row)
	var emblem := TextureRect.new()
	emblem.texture = preload("res://assets/branding/void_lime_emblem.png")
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	emblem.custom_minimum_size = Vector2(60, 60)
	row.add_child(emblem)
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", -4)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	words.add_child(UIStyle.label("VOID OF EXILE", UIStyle.SIZE_SMALL, UIStyle.TEXT_DIM))
	var caption := UIStyle.heading("", 34, UIStyle.TEXT)
	words.add_child(caption)
	var progress := VBoxContainer.new()
	progress.alignment = BoxContainer.ALIGNMENT_CENTER
	progress.add_theme_constant_override("separation", 6)
	progress.custom_minimum_size.x = 340
	row.add_child(progress)
	var top := HBoxContainer.new()
	progress.add_child(top)
	var status := UIStyle.label("Preparing shaders", 18, UIStyle.TEXT)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(status)
	var count := UIStyle.label("", 18, UIStyle.TEXT_DIM)
	top.add_child(count)
	var bar := ProgressBar.new()
	bar.theme = UIStyle.theme()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 6
	bar.max_value = 1.0
	bar.step = 0.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.add_child(bar)
	panel.modulate.a = 0.0
	create_tween().tween_property(panel, "modulate:a", 1.0, 0.4).set_delay(0.3)
	return {panel = panel, caption = caption, status = status, count = count, bar = bar}

#endregion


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
	# Keep clicks and keys from reaching the menu during the sequence. A
	# press skips the cinematic (never the loading, which must finish).
	if event is InputEventKey or event is InputEventMouse or event is InputEventJoypadButton or event is InputEventJoypadMotion or event is InputEventScreenTouch or event is InputEventScreenDrag:
		get_viewport().set_input_as_handled()
		if _playing and _t > 0.4 and event.is_pressed() and not event.is_echo() and not event is InputEventMouseMotion:
			_skipped = true
