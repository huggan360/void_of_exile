class_name GroundView
extends SpatialController
## Camera and aiming only: the Surface and Tavern keep their terrain movement.
var world: GameWorld
var camera_mode := 0
## The over-the-shoulder camera's eye height, eased so it climbs and drops
## with the hills instead of stepping with every voxel.
const HEAD_STIFFNESS := 12.0
const HEAD_MAX_LAG := 1.2
var _head_y := NAN
var _head_speed := 0.0
var _hud: CanvasLayer
var _sight: SpaceCrosshair
var _shoulder_camera := ShoulderCameraSmoothing.new()

func _ready() -> void:
	# Overhead (0) or over the shoulder (1); enclosed rooms force first person.
	camera_mode = clampi(int(AppSettings.video.get("space_camera", 0)), 0, 1)
	_hud = ResponsiveUILayer.new()
	_hud.layer = 32
	add_child(_hud)
	var root := (_hud as ResponsiveUILayer).make_ui_root()
	_sight = SpaceCrosshair.new()
	_sight.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_sight)
	_build_first_person_shield()

func free_look() -> bool:
	return camera_mode != 0 or world.first_person_at(player.global_position) or world.shoulder_view_at(player.global_position)

func _input(event: InputEvent) -> void:
	if player.controls_locked() or player.ui_blocked or player.interacting(): return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_V:
		camera_mode = (camera_mode + 1) % 2
		AppSettings.video.space_camera = camera_mode
		AppSettings.save_preferences()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and free_look():
		player.camera_yaw -= event.relative.x * 0.0022
		look_pitch = clampf(look_pitch - event.relative.y * 0.0022, -1.35, 1.35)
		get_viewport().set_input_as_handled()

func update_camera(delta: float) -> void:
	var fp := world.first_person_at(player.global_position)
	first_person = 1.0 if fp else 0.0
	var capture := free_look() and not player.controls_locked() and not player.ui_blocked and not player.interacting() and not player.frozen
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE
	_sight.mode = "fp" if capture else ""
	_sight.aim_center = _sight.size * 0.5
	_sight.queue_redraw()
	var alive := player.stats.hp > 0.0
	player.model.visible = not fp and alive
	player.status_visuals.visible = not fp and alive
	player.aura.visible = not fp and alive
	_update_first_person_shield()
	player.camera.fov = (78.0 if fp else ShoulderCameraSmoothing.FOV) if free_look() else Player.CAMERA_FOV
	if not free_look():
		_head_y = NAN
		_shoulder_camera.reset()
	elif not player.camera.current:
		_shoulder_camera.reset()

## Places the free-look camera; the player calls it every drawn frame with the
## body where it is drawn (between physics ticks), so the view turns with the
## mouse and glides with the body at the display rate, not in 60 Hz steps.
func place_camera(body: Vector3, delta: float) -> void:
	var fp := first_person > 0.5
	var alive := player.stats.hp > 0.0
	var head_y := body.y + 1.57 + player._visual_offset
	if is_nan(_head_y) or absf(head_y - _head_y) > 6.0:  # first frame or a teleport
		_head_y = head_y
		_head_speed = 0.0
	else:
		var eased := Player.spring_toward(_head_y, _head_speed, head_y, HEAD_STIFFNESS, delta)
		_head_y = clampf(eased.x, head_y - HEAD_MAX_LAG, head_y + HEAD_MAX_LAG)
		_head_speed = eased.y
	var head := Vector3(body.x, _head_y, body.z)
	var view := Basis(Vector3.UP, player.camera_yaw) * Basis(Vector3.RIGHT, look_pitch)
	var at := head
	var pose := Transform3D(view, at)
	if not fp:
		at += view * ShoulderCameraSmoothing.OFFSET
		pose = _shoulder_camera.follow(Transform3D(view, at), head, delta)
		pose = _shoulder_camera.constrain_eased(player.get_world_3d().direct_space_state, head, pose, [player.get_rid()], delta)
		player.model.visible = alive and pose.origin.distance_to(head) > 0.65
	else:
		_shoulder_camera.reset()
	player.camera.global_transform = pose
	player._apply_shake(delta)

func mouse_point() -> Vector3:
	var point := player.get_viewport().get_visible_rect().size * 0.5
	var origin := player.camera.project_ray_origin(point)
	var direction := player.camera.project_ray_normal(point)
	var ray := PhysicsRayQueryParameters3D.create(origin, origin + direction * 300.0, Player.TERRAIN_LAYER | Player.OBSTACLE_LAYER | Player.ENEMY_LAYER)
	ray.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position if not hit.is_empty() else origin + direction * 300.0

func aim_ray() -> Array:
	var origin := player.global_position + player.up_direction
	if first_person > 0.8:
		origin = player.camera.global_position + player.camera.global_basis * Vector3(0.36, -0.2, -0.45)
	var direction := (player._aim_point - origin).normalized()
	if direction.is_zero_approx(): direction = -player.camera.global_basis.z
	return [origin, direction]

## Depth of field and the see-through window (SpatialController).
func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	# Films and other cinematics film with their own camera: no window, their own focus.
	var own := camera == player.camera and not world.first_person_at(player.global_position)
	GraphicsSettings.overhead_view = player.camera_distance if own and not free_look() else 0.0
	_update_see_through(camera, delta, (0.2 if camera_mode == 0 else 0.3) if own else 0.0)
	# Overhead the character is in focus; free-look views focus on what the
	# crosshair is on (it was off there, so most play had no depth of field).
	_update_focus(camera, delta, not own, player._aim_point if free_look() else Vector3.INF)


func _exit_tree() -> void:
	GraphicsSettings.overhead_view = 0.0
	_clear_view_effects()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(_fp_shield): _fp_shield.queue_free()
	player.model.visible = true
	player.status_visuals.visible = true
	player.aura.visible = true
	player.camera.fov = Player.CAMERA_FOV
