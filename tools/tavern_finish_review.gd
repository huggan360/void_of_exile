extends "res://scripts/main.gd"
## Render the actual Tavern materials and gates from standing viewpoints.

func _parse_args() -> void:
	super._parse_args()
	_args.erase("online")
	_args["shot"] = ""
	DayNight.forced = 0.5

func _take_screenshot() -> void: pass

func _ready() -> void:
	super._ready()
	_review.call_deferred()

func _review() -> void:
	while not is_instance_valid(world) or _traveling or player.frozen: await get_tree().process_frame
	var directory := str(_args.get("shots", "/home/hugo/tmp/void-npc-sky/tavern"))
	DirAccess.make_dir_recursive_absolute(directory)
	var eye := Camera3D.new()
	eye.fov = 58.0
	add_child(eye)
	eye.make_current()
	for shot in [
		["courtyard", Vector3(8, 13, 23), Vector3(0, 10.8, 8)],
		["promenade", Vector3(8, 13, 40), Vector3(0, 10.5, 58)],
		["portal", Vector3(8, 13, -88), Vector3(0.48, 13.0, -104)],
		["portal_close", Vector3(1, 13.2, -95), Vector3(0.48, 13.2, -104)]]:
		player.global_position = Vector3(shot[1].x, 10.1, shot[1].z)
		eye.global_position = shot[1]
		eye.look_at(shot[2])
		for i in 90: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(directory.path_join(shot[0] + ".png"))
	print("TAVERN REVIEW: ", directory)
	get_tree().quit()
