extends "res://scripts/main.gd"
## Walks the real player from a Rootwell mouth's yard into the cave (real GPU,
## the player's graphics settings) and logs each second; a crash shows as the
## log stopping. XDG_DATA_HOME=<dir> godot --path . res://tools/probe/cave_walk_probe.tscn
func _parse_args() -> void:
	super._parse_args()
	_args.erase("online")
	_args["shot"] = ""
	_args["world"] = "realm"
	GameServer.debug_godmode = true


func _take_screenshot() -> void: pass


func _ready() -> void:
	super._ready()
	_run.call_deferred()


func _run() -> void:
	while not is_instance_valid(world) or _traveling or player.frozen:
		await get_tree().process_frame
	var island := world as IslandWorld
	var cave := island.generator.mountain_cavern
	var e: Dictionary = cave.entrances[int(_args.get("mouth", 0))]
	var dir: Vector2 = e.direction
	var start: Vector2 = dir * (float(e.portal) + 10.0)
	player.global_position = Vector3(start.x, island.walking_height(Vector3(start.x, 200, start.y)) + 0.3, start.y)
	player.velocity = Vector3.ZERO
	player.camera_yaw = atan2(dir.x, dir.y)
	print("CAVE start ", player.global_position)
	for i in 120: await get_tree().process_frame
	var started := Time.get_ticks_msec()
	var last := started
	while Time.get_ticks_msec() - started < int(float(_args.get("seconds", 40.0)) * 1000):
		player.debug_input = Vector2(0, -1)
		await get_tree().process_frame
		if Time.get_ticks_msec() - last >= 1000:
			last = Time.get_ticks_msec()
			print("CAVE t=%.0f pos %s inside %s fps %d" % [(last - started) / 1000.0, player.global_position, cave.contains_actor(player.global_position), Engine.get_frames_per_second()])
	print("CAVE DONE")
	get_tree().quit()
