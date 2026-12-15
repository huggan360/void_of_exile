extends "res://scripts/main.gd"
## How far ahead of a moving player the Surface's terrain collision exists.
## Glides the player (physics off) over the ground at fixed speeds and casts
## rays down at points ahead each physics tick; reports the collision horizon
## and how often the ground under the feet had no collision yet.
## Headless, offline: XDG_DATA_HOME=<dir> godot --headless --path .
##   res://tools/probe/collision_lag_probe.tscn -- --speeds=8,12,18 --seconds=15 [--fps=60] [--settle=180]
const AHEAD := [0.0, 4.0, 8.0, 12.0, 16.0, 24.0, 32.0, 40.0]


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


func _has_ground(space: PhysicsDirectSpaceState3D, x: float, z: float) -> bool:
	var y: float = world.ground_height(x, z)
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, y + 4.0, z), Vector3(x, y - 4.0, z), Player.TERRAIN_LAYER)
	return not space.intersect_ray(q).is_empty()


func _run() -> void:
	while not is_instance_valid(world) or _traveling or player.frozen:
		await get_tree().process_frame
	for i in int(_args.get("settle", 180)): await get_tree().physics_frame  # settle (--settle=0: run off right at load-in)
	player.set_physics_process(false)
	Engine.max_fps = int(_args.get("fps", 60))
	var speeds := str(_args.get("speeds", "8,12,18")).split(",")
	var seconds := float(_args.get("seconds", 15.0))
	var headings := [PI * 0.75, PI * 1.25, PI * 0.25, PI * 1.75]  # away from Hearthwick, not into the Mount
	var pos := Vector2(player.global_position.x, player.global_position.z)
	for k in speeds.size():
		var v := float(speeds[k])
		var dir := Vector2.from_angle(headings[k % headings.size()])
		var ticks := 0
		var missing_feet := 0
		var horizon_sum := 0.0
		var horizon_min := INF
		var t := 0.0
		var chunk_missing := 0
		var chunk_sum := 0.0
		var chunk_min := INF
		while t < seconds:
			await get_tree().physics_frame
			var dt := get_physics_process_delta_time()
			t += dt
			pos += dir * v * dt
			if absf(pos.x) > 1900.0 or absf(pos.y) > 1900.0 or pos.length() < 470.0: dir = -dir
			player.global_position = Vector3(pos.x, world.ground_height(pos.x, pos.y), pos.y)
			var space := player.get_world_3d().direct_space_state
			ticks += 1
			var horizon := -1.0
			for a: float in AHEAD:
				var p := pos + dir * a
				if _has_ground(space, p.x, p.y): horizon = a
				else: break
			if horizon < 0.0: missing_feet += 1
			horizon_sum += maxf(horizon, 0.0)
			horizon_min = minf(horizon_min, horizon)
			# Trees, rocks, houses: built chunk by chunk (IslandWorld._build_queued).
			var built := -8.0
			for a in range(0, 136, 8):
				var p := pos + dir * a
				var c: Vector2i = world._chunk_of(Vector3(p.x, 0, p.y))
				if world._chunks.has(c) and world._chunks[c] != world._building_root: built = a
				else: break
			if built < 0.0: chunk_missing += 1
			chunk_sum += maxf(built, 0.0)
			chunk_min = minf(chunk_min, built)
		print("OBJECTS speed %4.1f m/s: chunk under feet unbuilt %5.1f%% of ticks, built ahead avg %5.1f m, min %5.1f m, queue %d" % [v,
			100.0 * chunk_missing / ticks, chunk_sum / ticks, chunk_min, world._queue.size()])
		var stats: Dictionary = VoxelEngine.get_stats()
		print("COLLISION speed %4.1f m/s: ground under feet missing %5.1f%% of ticks, solid ahead avg %4.1f m, min %4.1f m  | %s" % [v,
			100.0 * missing_feet / ticks, horizon_sum / ticks, horizon_min, JSON.stringify(stats.get("tasks", {}))])
	get_tree().quit()
