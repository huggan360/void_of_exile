extends Camera3D
## A free camera for looking round a place (--visit-raid). Hold right mouse to look,
## WASD to fly, Space/E up, Ctrl/Q down, Shift faster, wheel changes speed,
## F hands back to the game camera (and walking), F again flies, R goes back overhead.

var player: Node
var home_from := Vector3(0, 60, 40)
var home_to := Vector3.ZERO
var speed := 12.0
var _yaw := 0.0
var _pitch := 0.0
var _flying := true
var _help: Label
## C: cut the roofs open round the middle of the view, as the game camera does.
var cutaway := false


func _ready() -> void:
	process_priority = 100  # after GroundView, which clears the roof cut for other cameras
	fov = 60.0
	far = 2000.0
	go_home()
	_help = Label.new()
	_help.text = "Free camera: hold right mouse to look - WASD fly - Space/E up - Ctrl/Q down - Shift fast - wheel speed - R overhead - C cut roofs - F walk/fly"
	_help.position = Vector2(16, 12)
	_help.add_theme_font_size_override("font_size", 16)
	_help.add_theme_color_override("font_outline_color", Color.BLACK)
	_help.add_theme_constant_override("outline_size", 6)
	var layer := CanvasLayer.new()
	layer.layer = 120
	layer.add_child(_help)
	add_child(layer)
	_set_flying(true)


func go_home() -> void:
	global_position = home_from
	look_at(home_to, Vector3.UP)
	_yaw = rotation.y
	_pitch = rotation.x


func _set_flying(on: bool) -> void:
	_flying = on
	if is_instance_valid(player):
		player.input_locked = on
		if not on: player.camera.make_current()
	if on: make_current()
	_help.modulate.a = 1.0 if on else 0.45


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F: _set_flying(not _flying)
			KEY_R: if _flying: go_home()
			KEY_C: cutaway = not cutaway
	if not _flying: return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP: speed = minf(speed * 1.25, 200.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN: speed = maxf(speed / 1.25, 1.0)
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_yaw -= event.relative.x * 0.004
		_pitch = clampf(_pitch - event.relative.y * 0.004, -1.55, 1.55)
		rotation = Vector3(_pitch, _yaw, 0)


func _process(delta: float) -> void:
	if not _flying: return
	_cut()
	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): move -= global_basis.z
	if Input.is_key_pressed(KEY_S): move += global_basis.z
	if Input.is_key_pressed(KEY_A): move -= global_basis.x
	if Input.is_key_pressed(KEY_D): move += global_basis.x
	if Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_E): move += Vector3.UP
	if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_Q): move -= Vector3.UP
	if move != Vector3.ZERO:
		global_position += move.normalized() * speed * delta * (4.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0)


func _cut() -> void:
	if not cutaway: return
	var size := get_viewport().get_visible_rect().size
	var forward := -global_basis.z
	var depth := 30.0
	if forward.y < -0.05: depth = (global_position.y - 1.0) / -forward.y
	RenderingServer.global_shader_parameter_set("see_through", Vector4(size.x * 0.5, size.y * 0.5, size.y * 0.42, depth))
	RenderingServer.global_shader_parameter_set("roof_cut", Vector4(3.5, 1.0, 1.0, 0.09))
