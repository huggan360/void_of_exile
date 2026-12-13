extends "res://scripts/main.gd"
## What collecting XP dots costs the client: every dot makes the server resend
## the character (NetClient.on_character -> PlayerStats.load_data), which emits
## stats.changed. Times that and each stats.changed listener, offline.
## Headless: XDG_DATA_HOME=<dir> godot --headless --path . res://tools/probe/xp_pickup_probe.tscn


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
	for i in 60: await get_tree().process_frame
	var reps := 20
	var data := stats.to_data()
	var t := Time.get_ticks_usec()
	for i in reps: data = stats.to_data()
	print("XPPROBE to_data (server side, per dot): %.2f ms" % ((Time.get_ticks_usec() - t) / 1000.0 / reps))
	# load_data without its signal: disconnect everything, time, reconnect.
	var conns := stats.changed.get_connections()
	for c in conns: stats.changed.disconnect(c.callable)
	t = Time.get_ticks_usec()
	for i in reps: stats.load_data(data)
	print("XPPROBE load_data (no listeners): %.2f ms" % ((Time.get_ticks_usec() - t) / 1000.0 / reps))
	for c in conns:
		var cb: Callable = c.callable
		t = Time.get_ticks_usec()
		for i in reps: cb.call()
		print("XPPROBE listener %-60s %.2f ms" % [str(cb.get_object().get_script().resource_path if cb.get_object().get_script() else cb.get_object()) + " visible=" + str(cb.get_object().is_visible_in_tree() if cb.get_object() is CanvasItem else "-") + "." + str(cb.get_method()), (Time.get_ticks_usec() - t) / 1000.0 / reps])
	for c in conns: stats.changed.connect(c.callable, c.flags)
	t = Time.get_ticks_usec()
	for i in reps: stats.load_data(data)
	print("XPPROBE load_data with all listeners: %.2f ms (deferred work not included)" % ((Time.get_ticks_usec() - t) / 1000.0 / reps))
	# Deferred/next-frame work: measure frame time right after one emit.
	for k in 3:
		await get_tree().process_frame
		var f0 := Time.get_ticks_usec()
		await get_tree().process_frame
		var idle := (Time.get_ticks_usec() - f0) / 1000.0
		stats.load_data(data)
		f0 = Time.get_ticks_usec()
		await get_tree().process_frame
		print("XPPROBE frame after a dot: %.2f ms (idle frame %.2f ms)" % [(Time.get_ticks_usec() - f0) / 1000.0, idle])
	get_tree().quit()
