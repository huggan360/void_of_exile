extends Node3D
## Preview of the next five player characters (characters_next/, not in the
## game). Each holds its class's real starting weapon from characters/equipment,
## placed exactly as EquipmentAppearance places it.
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


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else ""
	_build_stage()
	var ids: Array = [str(_args.only)] if _args.has("only") else IDS
	for i in ids.size():
		var figure := CharacterMotion.new()
		figure.build(str(ids[i]))
		figure.position.x = (i - (ids.size() - 1) * 0.5) * SPACING
		add_child(figure)
		figures.append(figure)
	_set_mode(str(_args.get("mode", "idle")))
	if _args.has("cape"):
		for f in figures: (f as CharacterMotion).set_cape(str(_args.cape))
	_yaw = {"front": 0.0, "back": PI, "side": PI * 0.5, "three": deg_to_rad(28.0)}.get(str(_args.get("view", "three")), 0.0)
	add_child(_camera)
	_camera.fov = 26.0
	_place_camera()
	if _args.has("sheet"):
		_sheet.call_deferred()
	elif _args.has("shot") or _args.has("frames"):
		_render.call_deferred()


func _set_mode(mode: String) -> void:
	for f in figures: (f as CharacterMotion).mode = mode


func _place_camera() -> void:
	var count := figures.size() if _focus < 0 else 1
	var center := Vector3.ZERO if _focus < 0 else figures[_focus].position
	var distance := 3.4 + count * 1.75
	var look := center + Vector3(0, 1.05, 0)
	_camera.position = look + Basis(Vector3.UP, _yaw) * Vector3(0, distance * 0.28, -distance)
	_camera.look_at(look)


func _process(delta: float) -> void:
	if _args.has("shot") or _args.has("frames") or _args.has("sheet"): return
	for f in figures: f.process_mode = Node.PROCESS_MODE_DISABLED if _paused else Node.PROCESS_MODE_INHERIT
	if Input.is_key_pressed(KEY_LEFT): _yaw -= delta * 1.5
	if Input.is_key_pressed(KEY_RIGHT): _yaw += delta * 1.5
	_place_camera()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed: return
	match key.keycode:
		KEY_0: _show(-1)
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5: _show(key.keycode - KEY_1)
		KEY_I: _set_mode("idle")
		KEY_W: _set_mode("walk")
		KEY_R: _set_mode("run")
		KEY_A: _set_mode("attack")
		KEY_C:
			for f in figures: (f as CharacterMotion).set_cape("shoulder" if (f as CharacterMotion).cape_style == "back" else "back")
		KEY_SPACE: _paused = not _paused


func _show(index: int) -> void:
	_focus = index
	for i in figures.size(): figures[i].visible = index < 0 or i == index


## Advance the motion to --time (or film --seconds of frames), then save.
func _render() -> void:
	var fps := float(_args.get("fps", 30))
	var t := float(_args.get("time", 2.0))
	for f in figures: (f as CharacterMotion).advance(t)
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
	for i in figures.size():
		_show(i)
		for shot: Array in [["idle", 2.0, deg_to_rad(30.0), "front"], ["walk", 2.35, PI * 0.5 + 0.35, "walk"], ["idle", 2.0, PI + 0.4, "back"]]:
			var figure := figures[i] as CharacterMotion
			figure.mode = shot[0]
			figure.advance(float(shot[1]))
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
