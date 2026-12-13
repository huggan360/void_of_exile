extends "res://scripts/main.gd"
## Capture the actual on-foot shoulder framing and a shot at the Tavern well.

func _parse_args() -> void:
	super._parse_args()
	_args.erase("online")
	_args["shot"] = ""
	AppSettings.video.space_camera = 1
	DayNight.forced = 0.5

func _take_screenshot() -> void: pass

func _ready() -> void:
	super._ready()
	_capture.call_deferred()

func _capture() -> void:
	while not is_instance_valid(world) or _traveling or player.frozen: await get_tree().process_frame
	var directory := "/home/hugo/tmp/void-shoulder-camera"
	DirAccess.make_dir_recursive_absolute(directory)
	menus.hide_all()
	player.input_locked = false
	player.global_position = Vector3(0, world.ground_height(0, -18), -18)
	player.velocity = Vector3.ZERO
	player.camera_yaw = PI
	player.ground_view.look_pitch = -0.035
	player.facing = PI
	for i in 90: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	print("SHOULDER framing: sight=", player.ground_view._sight.mode, " size=", player.ground_view._sight.size, " locked=", player.controls_locked(), " ui=", player.ui_blocked, " visible=", player.ground_view._sight.is_visible_in_tree())
	get_viewport().get_texture().get_image().save_png(directory.path_join("shoulder.png"))
	Input.action_press("shoot")
	await get_tree().create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(directory.path_join("shooting.png"))
	Input.action_release("shoot")
	print("SHOULDER PREVIEW: ", directory)
	get_tree().quit()
