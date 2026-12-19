extends Node3D
## Preview of the five player characters (characters/<class>/, the game's
## HeroModel), in their starting gear through the game's own
## EquipmentAppearance.
##
## Interactive: 1-5 one character, 0 all five; I idle (long), W walk, R run,
## A attack; C back cape / shoulder cape; arrow keys turn the view; Space pauses.
## Stills and frames (in an invisible display):
##   godot --path . res://tools/character_preview/preview.tscn -- --shot=out.png
##       [--mode=idle|walk|run|attack] [--time=SECONDS] [--view=front|back|side|three]
##       [--only=wizard] [--frames=DIR --seconds=S --fps=30]
const CharacterMotion = preload("res://tools/character_preview/character_motion.gd")
const IDS := ["archer", "wizard", "priest", "alchemist", "merrow"]
const SPACING := 1.7
const UNIT := 1.8 / 16.0

var figures: Array[Node3D] = []
var _args := {}
var _camera := Camera3D.new()
var _yaw := 0.0
var _focus := -1
var _paused := false
var _pitch := atan(0.28)
var _zoom := 1.12
var _dragging := false
var _mode := "idle"
var _speed := 1.0
var _ui_buttons := {}
var _timeline: HSlider
var _clock: Label
var _pause_button: Button
var _updating_timeline := false
const DURATIONS := {"idle": 24.0, "look_around": 7.0, "look_down": 5.0, "walk": 2.0, "run": 2.0, "attack": 1.0}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else ""
	_build_stage()
	_convert_goxel_saves()
	_store_edit_offsets()
	_make_figures()
	_art_stamp = _stamp()
	_set_mode(str(_args.get("mode", "idle")))
	if _args.has("cape"):
		for f in figures: (f as CharacterMotion).set_cape(str(_args.cape))
	_yaw = {"front": 0.0, "back": PI, "side": PI * 0.5, "three": deg_to_rad(28.0)}.get(str(_args.get("view", "three")), 0.0)
	add_child(_camera)
	_camera.fov = 26.0
	if not _is_export() or _args.has("ui"):
		_build_controls()
	_place_camera()
	if _is_export():
		for f in figures: f.set_process(false)
	if _args.has("sheet"):
		_sheet.call_deferred()
	elif _args.has("shot") or _args.has("frames"):
		_render.call_deferred()


func _make_figures() -> void:
	var ids: Array = [str(_args.only)] if _args.has("only") else IDS
	for i in ids.size():
		var figure := CharacterMotion.new(str(ids[i]))
		figure.position.x = (i - (ids.size() - 1) * 0.5) * SPACING
		add_child(figure)
		var gear := PlayerClasses.starting_gear(figure.class_id)
		figure.set_equipment(gear.weapon, gear.armor)
		figures.append(figure)


## Live reload: a part saved from a voxel editor (Goxel, MagicaVoxel) shows
## here within a second, with the same animation, cape and character in view.
var _art_stamp := 0
var _art_check := 0.0


func _stamp() -> int:
	var total := 0
	for id: String in IDS:
		var folder := "res://characters/%s/" % id
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".vox") or file.ends_with(".png"): total += FileAccess.get_modified_time(folder + file)
	return total


## Goxel's File > Save writes its own format even into a .vox: turn those
## into MagicaVoxel files first (gox_to_vox.py keeps the Goxel file as .gox).
func _convert_goxel_saves() -> void:
	var files := PackedStringArray()
	for id: String in IDS:
		var folder := ProjectSettings.globalize_path("res://characters/%s/" % id)
		for file in DirAccess.get_files_at(folder):
			if not file.ends_with(".vox"): continue
			var head := FileAccess.get_file_as_bytes(folder + file).slice(0, 4)
			if head == "GOX ".to_utf8_buffer(): files.append(folder + file)
	if files.is_empty(): return
	var out := []
	OS.execute("python3", PackedStringArray([ProjectSettings.globalize_path("res://tools/character_preview/gox_to_vox.py")]) + files, out, true)
	print("".join(out))


## A part edited in a voxel editor may have moved its origin when saved: work
## out the shift that puts it back (HeroMesher.edit_offset) and keep it in the
## class's rig.json, where the game reads it.
func _store_edit_offsets() -> void:
	for id: String in IDS:
		var folder := "res://characters/%s/" % id
		var path := ProjectSettings.globalize_path(folder + "rig.json")
		var rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		var changed := false
		for part: String in rig.parts:
			var offsets := {}
			for suffix: String in ["", "_glow"]:
				var file := folder + part + suffix + ".vox"
				if not FileAccess.file_exists(file): continue
				var shift := HeroMesher.edit_offset(file, folder + "reference/" + part + suffix + ".vox")
				if shift != Vector3i.ZERO: offsets[suffix if suffix != "" else "base"] = [shift.x, shift.y, shift.z]
			if offsets != rig.parts[part].get("offsets", {}):
				if offsets.is_empty(): rig.parts[part].erase("offsets")
				else: rig.parts[part]["offsets"] = offsets
				changed = true
		if changed: FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(rig, " ", false))


func _reload_art() -> void:
	_convert_goxel_saves()
	_store_edit_offsets()
	var capes := {}
	for f in figures: capes[(f as CharacterMotion).class_id] = (f as CharacterMotion).cape_style
	for f in figures: f.queue_free()
	figures.clear()
	_make_figures()
	for f in figures: (f as CharacterMotion).set_cape(capes.get((f as CharacterMotion).class_id, (f as CharacterMotion).cape_style))
	_set_mode(_mode)
	_show(_focus)


func _set_mode(mode: String) -> void:
	_mode = mode
	for f in figures:
		(f as CharacterMotion).mode = mode
		(f as CharacterMotion).seek(0.0)
	_refresh_controls()


func _place_camera() -> void:
	var count := figures.size() if _focus < 0 else 1
	var center := Vector3.ZERO if _focus < 0 else figures[_focus].position
	var distance := maxf(9.8, 3.4 + count * 1.75) * _zoom
	var look := center + Vector3(0, 1.5 if count == 1 else 1.05, 0)
	_camera.position = look + Basis(Vector3.UP, _yaw) * Vector3(0, sin(_pitch), -cos(_pitch)) * distance
	_camera.v_offset = -0.65 * _zoom if not _is_export() or _args.has("ui") else 0.0
	_camera.look_at(look)


func _process(delta: float) -> void:
	if _is_export(): return
	_art_check -= delta
	if _art_check <= 0.0:
		_art_check = 1.0
		var stamp := _stamp()
		if stamp != _art_stamp:
			_art_stamp = stamp
			_reload_art()
	for f in figures: f.process_mode = Node.PROCESS_MODE_DISABLED if _paused else Node.PROCESS_MODE_INHERIT
	if Input.is_key_pressed(KEY_LEFT): _yaw -= delta * 1.5
	if Input.is_key_pressed(KEY_RIGHT): _yaw += delta * 1.5
	_place_camera()
	if _timeline:
		_updating_timeline = true
		_timeline.value = fmod((figures[0] as CharacterMotion)._mode_time, _duration())
		_updating_timeline = false
	if _clock: _clock.text = "%04.1f / %.1f s" % [fmod((figures[0] as CharacterMotion)._mode_time, _duration()), _duration()]


func _is_export() -> bool:
	return _args.has("shot") or _args.has("frames") or _args.has("sheet")


func _duration() -> float:
	if _mode == "attack" and _focus >= 0:
		var id := (figures[_focus] as CharacterMotion).class_id
		return 1.0 if id == "archer" else (0.85 if id == "merrow" else 0.8)
	return DURATIONS[_mode]


func _unhandled_input(event: InputEvent) -> void:
	if _is_export(): return
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_dragging = event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom = clampf(_zoom * (0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1), 0.4, 2.0)
	if event is InputEventMouseMotion and _dragging:
		_yaw -= event.relative.x * 0.008
		_pitch = clampf(_pitch + event.relative.y * 0.006, -0.1, 1.3)
		_refresh_controls()
	# A release over the panel must also end a drag started in the scene.


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed:
		_dragging = false


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo: return
	match key.keycode:
		KEY_0: _show(-1)
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5: _show(key.keycode - KEY_1)
		KEY_I: _set_mode("idle")
		KEY_W: _set_mode("walk")
		KEY_R: _set_mode("run")
		KEY_A: _set_mode("attack")
		KEY_C: _set_cape("shoulder" if (figures[0] as CharacterMotion).cape_style == "back" else "back")
		KEY_SPACE: _toggle_pause()


func _show(index: int) -> void:
	_focus = mini(index, figures.size() - 1)
	for i in figures.size(): figures[i].visible = _focus < 0 or i == _focus
	_place_camera()
	_refresh_controls()


func _build_controls() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.theme = UIStyle.theme()
	panel.add_theme_stylebox_override("panel", UIStyle.panel())
	layer.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 20
	panel.offset_right = -20
	panel.offset_top = -330
	panel.offset_bottom = -16
	var scroll := ScrollContainer.new()
	panel.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)
	var title := HBoxContainer.new()
	rows.add_child(title)
	title.add_child(UIStyle.heading("CHARACTER PREVIEW", 24, UIStyle.TEXT))
	var hint := UIStyle.label("Drag to orbit   Scroll to zoom   Space to pause", 17, UIStyle.TEXT_DIM)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	title.add_child(hint)
	var names: Array = [["All five", -1]]
	for i in figures.size(): names.append([(figures[i] as CharacterMotion).class_id.capitalize(), i])
	_button_row(rows, "Character", "character", names, _show)
	_button_row(rows, "View", "view", [["Front", "front"], ["Three quarter", "three"], ["Side", "side"], ["Back", "back"], ["Game view", "game"]], _set_view)
	_button_row(rows, "Animation", "mode", [["Long idle", "idle"], ["Look around", "look_around"], ["Look down", "look_down"], ["Walk", "walk"], ["Run", "run"], ["Attack", "attack"]], _set_mode)
	var playback := HBoxContainer.new()
	playback.add_theme_constant_override("separation", 10)
	rows.add_child(playback)
	_pause_button = UIStyle.button("Pause")
	_pause_button.pressed.connect(_toggle_pause)
	playback.add_child(_pause_button)
	var restart := UIStyle.button("Restart")
	restart.pressed.connect(func(): _seek(0.0))
	playback.add_child(restart)
	_timeline = HSlider.new()
	_timeline.custom_minimum_size.x = 130
	_timeline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline.step = 0.01
	_timeline.value_changed.connect(func(value: float):
		if not _updating_timeline:
			_paused = true
			_seek(value)
			_refresh_controls())
	playback.add_child(_timeline)
	_clock = UIStyle.label("", 17)
	_clock.custom_minimum_size.x = 112
	playback.add_child(_clock)
	var speed := OptionButton.new()
	for caption in ["0.25x", "0.5x", "1x", "1.5x"]: speed.add_item(caption)
	speed.select(2)
	speed.item_selected.connect(func(index: int):
		_speed = [0.25, 0.5, 1.0, 1.5][index]
		for f in figures: (f as CharacterMotion).playback_speed = _speed)
	playback.add_child(speed)
	_button_row(rows, "Cape", "cape", [["Class mantles", "class"], ["All back", "back"], ["All one shoulder", "shoulder"]], _set_cape)
	_refresh_controls()


func _button_row(parent: Control, caption: String, group: String, entries: Array, action: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var label := UIStyle.label(caption, 18, UIStyle.TEXT_DIM)
	label.custom_minimum_size.x = 82
	row.add_child(label)
	_ui_buttons[group] = []
	for entry: Array in entries:
		var button := UIStyle.button(str(entry[0]))
		UIStyle.button_styles(button, "tab")
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(action.bind(entry[1]))
		row.add_child(button)
		_ui_buttons[group].append([button, entry[1]])


func _set_view(view: String) -> void:
	_yaw = {"front": 0.0, "three": deg_to_rad(28.0), "side": PI * 0.5, "back": PI, "game": deg_to_rad(35.0)}[view]
	_pitch = deg_to_rad(55.0) if view == "game" else atan(0.28)
	_place_camera()
	_refresh_controls()


var _cape_choice := "class"


func _set_cape(style: String) -> void:
	_cape_choice = style
	for f in figures:
		var figure := f as CharacterMotion
		figure.set_cape(style if style != "class" else ("shoulder" if figure.class_id == "archer" else "back"))
	_refresh_controls()


func _toggle_pause() -> void:
	_paused = not _paused
	_refresh_controls()


func _seek(time: float) -> void:
	for f in figures: (f as CharacterMotion).seek(time)


func _refresh_controls() -> void:
	for group: String in _ui_buttons:
		for entry: Array in _ui_buttons[group]:
			var active := false
			match group:
				"character": active = entry[1] == _focus
				"mode": active = entry[1] == _mode
				"cape": active = entry[1] == _cape_choice
				"view":
					var yaw: float = {"front": 0.0, "three": deg_to_rad(28.0), "side": PI * 0.5, "back": PI, "game": deg_to_rad(35.0)}[entry[1]]
					var pitch := deg_to_rad(55.0) if entry[1] == "game" else atan(0.28)
					active = absf(angle_difference(_yaw, yaw)) < 0.01 and absf(_pitch - pitch) < 0.01
			(entry[0] as Button).set_pressed_no_signal(active)
	if _pause_button: _pause_button.text = "Play" if _paused else "Pause"
	if _timeline:
		_timeline.set_block_signals(true)
		_timeline.max_value = _duration()
		_timeline.set_block_signals(false)


## Advance the motion to --time (or film --seconds of frames), then save.
func _render() -> void:
	var fps := float(_args.get("fps", 30))
	var t := float(_args.get("time", 2.0))
	for f in figures: (f as CharacterMotion).seek(t)
	if _args.has("frames"):
		var dir := str(_args.frames)
		DirAccess.make_dir_recursive_absolute(dir)
		var count := int(float(_args.get("seconds", 3.0)) * fps)
		for i in count:
			for f in figures: (f as CharacterMotion).advance(1.0 / fps)
			for k in 2: await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%04d.png" % [dir, i])
	else:
		for k in 8: await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(str(_args.shot))
	get_tree().quit()


## --sheet=DIR: each character alone, standing (three-quarter and back) and
## mid-stride from the side, in one run.
func _sheet() -> void:
	var dir := str(_args.sheet)
	DirAccess.make_dir_recursive_absolute(dir)
	_zoom = float(_args.get("zoom", 0.42))
	for i in figures.size():
		_show(i)
		for shot: Array in [["idle", 2.0, deg_to_rad(30.0), "front"], ["walk", 2.35, PI * 0.5 + 0.35, "walk"], ["idle", 2.0, PI + 0.4, "back"]]:
			var figure := figures[i] as CharacterMotion
			figure.mode = shot[0]
			figure.seek(float(shot[1]))
			_yaw = shot[2]
			_place_camera()
			for k in 6: await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [dir, figure.class_id, shot[3]])
	get_tree().quit()


## A mossy stone bridge under a grey storm sky, like the launch art.
func _build_stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.16, 0.18, 0.2)
	sky_material.sky_horizon_color = Color(0.42, 0.46, 0.46)
	sky_material.ground_bottom_color = Color(0.1, 0.11, 0.11)
	sky_material.ground_horizon_color = Color(0.32, 0.35, 0.34)
	sky.sky_material = sky_material
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ssao_radius = 0.6
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.fog_enabled = true
	env.fog_light_color = Color(0.4, 0.44, 0.43)
	env.fog_density = 0.02
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 150, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30.0
	add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, -20, 0)
	rim.light_color = Color(0.7, 0.85, 0.75)
	rim.light_energy = 0.45
	add_child(rim)
	# Bridge: stone tiles in two greys with moss creeping over a few.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var stone := [Color(0.62, 0.64, 0.62), Color(0.55, 0.57, 0.56), Color(0.68, 0.69, 0.66)]
	var moss := Color(0.52, 0.66, 0.26)
	var tile := 0.45
	for x in range(-12, 12):
		for z in range(-5, 7):
			var mesh := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(tile - 0.02, 0.3, tile - 0.02)
			mesh.mesh = box
			var material := StandardMaterial3D.new()
			var mossy := rng.randf() < 0.12 and absf(x) > 2
			material.albedo_color = moss if mossy else stone[rng.randi_range(0, 2)]
			material.roughness = 0.95
			mesh.material_override = material
			mesh.position = Vector3(x * tile + tile * 0.5, -0.15 + rng.randf_range(-0.012, 0.012), z * tile)
			add_child(mesh)
