extends "res://scripts/main.gd"
## Walks the real player across the Surface for a while and reports every
## frame that took too long (the game "runs behind" and the body then catches
## up in several physics steps at once) with the FrameTrace sections in it.
## Headless, offline, scratch data: XDG_DATA_HOME=<dir> godot --headless --path .
##   res://tools/probe/stream_hitch_probe.tscn -- --seconds=60
var _frames: Array = []
var _ticks_this_frame := 0
var _last_us := 0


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


func _physics_process(_delta: float) -> void:
	_ticks_this_frame += 1


func _run() -> void:
	while not is_instance_valid(world) or _traveling or player.frozen:
		await get_tree().process_frame
	Engine.max_fps = 60
	for i in 120: await get_tree().process_frame  # settle after arriving
	FrameTrace.enabled = true
	FrameTrace.sections.clear()
	FrameTrace.slow.clear()
	var seconds := float(_args.get("seconds", 60.0))
	var started := Time.get_ticks_usec()
	_last_us = started
	var turn := 0
	var last_pos := player.global_position
	while Time.get_ticks_usec() - started < seconds * 1000000.0:
		# Walk ahead; every 12 s turn a quarter so the route crosses fresh ground.
		var k := int((Time.get_ticks_usec() - started) / 12000000)
		if k != turn:
			turn = k
			player.camera_yaw += PI * 0.5
		player.debug_input = Vector2(0, -1)
		_ticks_this_frame = 0
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var moved := Vector2(player.global_position.x - last_pos.x, player.global_position.z - last_pos.z).length()
		last_pos = player.global_position
		_frames.append({at = (now - started) / 1000000.0, ms = (now - _last_us) / 1000.0, ticks = _ticks_this_frame, moved = moved})
		_last_us = now
	player.debug_input = Vector2.ZERO
	_report()
	get_tree().quit()


func _report() -> void:
	var times: Array = _frames.map(func(f: Dictionary) -> float: return f.ms)
	times.sort()
	var n := times.size()
	var slow := _frames.filter(func(f: Dictionary) -> bool: return f.ms > 25.0)
	print("HITCH frames %d, median %.1f ms, p95 %.1f ms, p99 %.1f ms, worst %.1f ms, over 25 ms: %d, over 50 ms: %d" % [n,
		times[n / 2], times[int(n * 0.95)], times[int(n * 0.99)], times[-1], slow.size(),
		_frames.filter(func(f: Dictionary) -> bool: return f.ms > 50.0).size()])
	var catch_up := _frames.filter(func(f: Dictionary) -> bool: return f.ticks >= 3)
	print("HITCH frames with 3+ physics steps (the body jumps): %d" % catch_up.size())
	var rows: Array = []
	for name: String in FrameTrace.sections:
		var r: Dictionary = FrameTrace.sections[name]
		rows.append([name, r.calls, r.total_us / 1000.0, r.max_us / 1000.0, r.over_4ms])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
	for r: Array in rows.slice(0, 25):
		print("HITCH section %-42s calls %6d total %8.1f ms max %6.1f ms over4 %d" % r)
	var by := {}
	for s: Dictionary in FrameTrace.slow:
		var row: Array = by.get(s.section, [0, 0.0, 0.0])
		row[0] += 1
		row[1] += s.duration_us / 1000.0
		row[2] = maxf(row[2], s.duration_us / 1000.0)
		by[s.section] = row
	for name: String in by:
		print("HITCH slow>2ms %-42s count %4d total %8.1f ms worst %6.1f ms" % [name, by[name][0], by[name][1], by[name][2]])
	for f: Dictionary in slow.slice(0, 40):
		print("HITCH frame at %.2f s: %.1f ms, %d physics steps" % [f.at, f.ms, f.ticks])
