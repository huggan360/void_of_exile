extends Node3D
## Boss ground warnings and attacks, looping side by side (HazardLook), so
## their look can be judged without a boss fight. Stations alternate dark
## grass and bright sand; the grey figure is a player for scale.
## Left/Right or A/D: next station. Tab: overview. Wheel: zoom. Right drag: turn.

const SPACING := 18.0

var _stations: Array[Dictionary] = []
var _index := 0
var _overview := false
var _yaw := 0.6
var _pitch := -0.85
var _distance := 24.0
var _camera: Camera3D
var _focus := Vector3.ZERO
var _title: Label
var _text: Label


func _ready() -> void:
	_build_world()
	_add("blast", "BLAST", "Damage. A magic circle charges up: when the light reaches the rim and every rune is lit, it explodes.", Color(1.0, 0.25, 0.2))
	_add("burning", "BLAST + BURNING GROUND", "Damage. Embers flicker inside the warning: after the blast the ground keeps burning. Stay out.", Color(1.0, 0.5, 0.12))
	_add("shards", "HEAVY BLAST", "Damage. Same warning, a harder blast that throws sparks high.", Color(0.5, 0.85, 1.0))
	_add("beam", "LASER BEAM", "Damage. Runes line the lane, the arrows show which way it fires; the laser burns from a magic circle above the floor.", Color(1.0, 0.8, 0.3))
	_add("curtain", "CURTAIN", "Damage. A wall of light rises along the line. Don't stand on it, don't walk through it.", Color(0.9, 0.3, 1.0))
	_add("ray", "SWEEPING RAY", "Damage. The beam turns as it burns: stay out of the path it sweeps.", Color(0.45, 0.55, 1.0))
	_add("alarm", "ALARM LANE", "Danger floor. It pulses red while another attack (Morgrave's bolts) sweeps across it: get out.", Color(1.0, 0.15, 0.12))
	_add("marker", "MARKER", "Information only, no damage: the boss lands or appears here.", Color(0.6, 0.9, 1.0))
	for s in _stations: _loop(s)
	_show_station()


func _build_world() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.18, 0.26, 0.42)
	sky_mat.sky_horizon_color = Color(0.55, 0.6, 0.66)
	sky_mat.ground_horizon_color = Color(0.4, 0.4, 0.42)
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05
	# The realm's glow (Atmosphere): only light above 1.3 blooms.
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.3
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.5, 0.0)
	sun.shadow_enabled = true
	add_child(sun)
	var base := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	base.mesh = plane
	base.material_override = _ground_mat(Color(0.16, 0.17, 0.18))
	base.position.y = -0.02
	add_child(base)
	_camera = Camera3D.new()
	_camera.fov = 55.0
	add_child(_camera)
	var ui := CanvasLayer.new()
	add_child(ui)
	var box := VBoxContainer.new()
	box.position = Vector2(24, 18)
	ui.add_child(box)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 34)
	_title.add_theme_constant_override("outline_size", 8)
	_title.add_theme_color_override("font_outline_color", Color.BLACK)
	box.add_child(_title)
	_text = Label.new()
	_text.add_theme_font_size_override("font_size", 22)
	_text.add_theme_constant_override("outline_size", 6)
	_text.add_theme_color_override("font_outline_color", Color.BLACK)
	box.add_child(_text)
	var keys := Label.new()
	keys.text = "Left/Right or A/D: next   Tab: overview   Wheel: zoom   Right drag: turn"
	keys.add_theme_font_size_override("font_size", 16)
	keys.modulate = Color(1, 1, 1, 0.7)
	box.add_child(keys)


func _ground_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.95
	return m


func _add(kind: String, title: String, meaning: String, color: Color) -> void:
	var at := Vector3(_stations.size() * SPACING, 0, 0)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(SPACING - 1.0, 22)
	floor_mesh.mesh = plane
	var sand := _stations.size() % 2 == 1
	floor_mesh.material_override = _ground_mat(Color(0.8, 0.7, 0.48) if sand else Color(0.2, 0.3, 0.16))
	floor_mesh.position = at
	add_child(floor_mesh)
	var label := Label3D.new()
	label.text = title
	label.font_size = 72
	label.outline_size = 16
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = at + Vector3(0, 6.5, -6)
	add_child(label)
	var dummy := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	dummy.mesh = capsule
	dummy.material_override = _ground_mat(Color(0.6, 0.6, 0.62))
	dummy.position = at + Vector3(4.5, 0.9, 3.5)
	add_child(dummy)
	_stations.append({kind = kind, title = title, meaning = meaning, color = color, at = at})


func _loop(s: Dictionary) -> void:
	while is_inside_tree():
		match str(s.kind):
			"blast", "shards", "burning":
				var radius := 3.2
				var look := HazardLook.circle(radius, s.color, HazardLook.Style.BLAST, s.kind == "burning")
				_place(look, s.at)
				await _warn(look, 1.8)
				HazardLook.blast(self, s.at, radius, s.color, s.kind == "shards")
				look.queue_free()
				if s.kind == "burning":
					var ground := HazardLook.burning(radius, s.color, 3.0)
					_place(ground, s.at)
					await _wait(3.0)
					ground.queue_free()
				await _wait(1.0)
			"beam", "curtain", "alarm":
				var width := 1.4 if s.kind == "beam" else (1.2 if s.kind == "curtain" else 6.0)
				var look := HazardLook.lane(width, 16.0, s.color, 3.5 if s.kind == "curtain" else 0.0, s.kind == "alarm")
				_place(look, s.at)
				look.rotation.y = PI * 0.5  # fires towards -X
				await _warn(look, 2.0 if s.kind == "alarm" else 1.5)
				var burn := 1.8 if s.kind == "curtain" else 1.2
				look.fire(burn, s.kind != "alarm")
				await _wait(burn)
				look.queue_free()
				await _wait(0.8)
			"ray":
				var pivot := Node3D.new()
				add_child(pivot)
				pivot.position = s.at + Vector3(0, 0.06, 0)
				var look := HazardLook.lane(1.4, 8.0, s.color)
				pivot.add_child(look)
				look.position.z = -4.0
				var spin := func(seconds: float) -> void:
					var t := 0.0
					while t < seconds and is_inside_tree():
						var dt := get_process_delta_time()
						t += dt
						pivot.rotation.y += dt * 0.9
						await get_tree().process_frame
				look.warn(0.0)
				var warn_t := 0.0
				while warn_t < 1.2 and is_inside_tree():
					warn_t += get_process_delta_time()
					look.warn(warn_t / 1.2)
					await get_tree().process_frame
				look.fire(2.6)
				await spin.call(2.6)
				pivot.queue_free()
				await _wait(0.8)
			"marker":
				var look := HazardLook.circle(2.2, s.color, HazardLook.Style.MARKER)
				_place(look, s.at)
				await _wait(1.6)
				look.queue_free()
				await _wait(0.4)


func _place(look: HazardLook, at: Vector3) -> void:
	add_child(look)
	look.position = at + Vector3(0, 0.06, 0)


func _warn(look: HazardLook, seconds: float) -> void:
	var t := 0.0
	while t < seconds and is_inside_tree():
		t += get_process_delta_time()
		look.warn(t / seconds)
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _show_station() -> void:
	var s := _stations[_index]
	_title.text = "OVERVIEW" if _overview else "%d/%d  %s" % [_index + 1, _stations.size(), s.title]
	_text.text = "All warnings side by side." if _overview else str(s.meaning)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).keycode:
			KEY_RIGHT, KEY_D:
				_index = (_index + 1) % _stations.size()
				_overview = false
			KEY_LEFT, KEY_A:
				_index = (_index - 1 + _stations.size()) % _stations.size()
				_overview = false
			KEY_TAB:
				_overview = not _overview
			KEY_ESCAPE:
				get_tree().quit()
		_show_station()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP: _distance = maxf(8.0, _distance * 0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN: _distance = minf(160.0, _distance * 1.1)
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_yaw -= event.relative.x * 0.005
		_pitch = clampf(_pitch - event.relative.y * 0.005, -1.45, -0.15)


func _process(delta: float) -> void:
	var target: Vector3 = _stations[_index].at
	var distance := _distance
	if _overview:
		target = Vector3((_stations.size() - 1) * SPACING * 0.5, 0, 0)
		distance = maxf(_distance, 95.0)
	_focus = _focus.lerp(target, minf(1.0, delta * 4.0))
	var offset := Vector3(sin(_yaw) * cos(_pitch), -sin(_pitch), cos(_yaw) * cos(_pitch)) * distance
	_camera.global_position = _focus + offset
	_camera.look_at(_focus + Vector3(0, 1.0, 0))
