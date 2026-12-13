extends Node3D

class CameraWorld extends GameWorld:
	var indoors := false
	func first_person_at(_position: Vector3) -> bool: return indoors

var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func box(at: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.position = at
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	return body


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	GameAudio._disabled = true
	GameServer.set_physics_process(false)
	var previous_mode: int = AppSettings.video.get("space_camera", 0)
	AppSettings.video.space_camera = 1
	var world := CameraWorld.new()
	add_child(world)
	var player := Player.new()
	player.stats = PlayerStats.new()
	player.stats.reset()
	add_child(player)
	player.set_physics_process(false)
	player.set_process(false)
	player.frozen = false
	player.camera.make_current()
	var view := GroundView.new()
	view.player = player
	view.world = world
	player.ground_view = view
	player.add_child(view)
	view.set_process(false)
	player._update_camera(1.0 / 60.0)
	var extent := get_viewport().get_visible_rect().size
	var head := player.camera.unproject_position(player.global_position + Vector3.UP * 1.57) / extent
	var feet := player.camera.unproject_position(player.global_position) / extent
	check(head.x > 0.1 and head.x < 0.43, "Character sits left of the central aiming lane")
	check(feet.y > 0.6 and feet.y < 0.98, "Shoulder framing keeps the body on screen")
	check(is_equal_approx(player.camera.fov, ShoulderCameraSmoothing.FOV), "Shoulder FOV uses the combat preset")
	var enemy := box(Vector3(ShoulderCameraSmoothing.OFFSET.x, 1.57 + ShoulderCameraSmoothing.OFFSET.y, -16), Vector3.ONE, Player.ENEMY_LAYER)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var target := view.mouse_point()
	var screen := player.camera.unproject_position(target)
	check(screen.distance_to(extent * 0.5) < 0.1, "Camera target lies exactly under the centre crosshair")
	player._aim_point = target
	var shot := view.aim_ray()
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(shot[0], shot[0] + shot[1] * 40.0, Player.TERRAIN_LAYER | Player.OBSTACLE_LAYER | Player.ENEMY_LAYER)
	ray.exclude = [player.get_rid()]
	var hit := space.intersect_ray(ray)
	check(hit.get("collider") == enemy, "Projectile from the character converges on the crosshair target")
	var cover := box(Vector3(0.1, 1.0, -1.0), Vector3(0.6, 2, 0.4), Player.OBSTACLE_LAYER)
	await get_tree().physics_frame
	check(player.camera.unproject_position(view.mouse_point()).distance_to(extent * 0.5) < 0.1, "Offset camera can see around near cover")
	hit = space.intersect_ray(ray)
	check(hit.get("collider") == cover, "Projectile still hits cover in front of the character")
	cover.free()
	view.camera_mode = 0
	player._update_camera(1.0 / 60.0)
	view._process(0.1)
	view.camera_mode = 1
	player._update_camera(1.0 / 60.0)
	view._process(0.1)
	check(player.camera.attributes == null, "Shoulder aiming clears character-focused distance blur")
	var pivot := Vector3(0, 1.57, 0)
	var pose := Transform3D(Basis.IDENTITY, pivot + ShoulderCameraSmoothing.OFFSET)
	var wall := box(Vector3(0, 2, 2), Vector3(20, 8, 0.4), Player.OBSTACLE_LAYER)
	await get_tree().physics_frame
	var constrained := ShoulderCameraSmoothing.constrain(space, pivot, pose, [player.get_rid()])
	check(constrained.origin.z < 1.6, "Camera volume stops before an outdoor scenery wall")
	wall.free()
	var corner_x := ShoulderCameraSmoothing.OFFSET.x * 2.2 / ShoulderCameraSmoothing.OFFSET.z + 0.19
	var corner := box(Vector3(corner_x, 2, 2), Vector3(0.1, 4, 0.4), Player.TERRAIN_LAYER)
	await get_tree().physics_frame
	var centre_ray := PhysicsRayQueryParameters3D.create(pivot, pose.origin, Player.TERRAIN_LAYER)
	check(space.intersect_ray(centre_ray).is_empty(), "Corner fixture leaves the old centre ray clear")
	constrained = ShoulderCameraSmoothing.constrain(space, pivot, pose, [player.get_rid()])
	check(constrained.origin.distance_to(pivot) < pose.origin.distance_to(pivot), "Camera sphere still catches the glancing corner")
	corner.free()
	world.indoors = true
	player._update_camera(1.0 / 60.0)
	check(view.first_person > 0.8 and not player.model.visible and is_equal_approx(player.camera.fov, 78.0), "Enclosed rooms retain first person")
	AppSettings.video.space_camera = previous_mode
	player.set_spatial_world(null)
	player.queue_free()
	world.queue_free()
	enemy.queue_free()
	await get_tree().process_frame
	print("SHOULDER AIM: %d checks, %d failures; character x %.3f, feet y %.3f" % [checks, failures, head.x, feet.y])
	get_tree().quit(1 if failures else 0)
