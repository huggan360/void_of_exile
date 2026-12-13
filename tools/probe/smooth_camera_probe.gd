extends "res://scripts/main.gd"
## Walks the real player across the Surface while turning the view at a steady
## rate (as a mouse would) and checks that what is drawn moves evenly from frame
## to frame: the camera's turn, the camera and the model's travel, and the walk
## animation's stride. Motion stepping at the physics rate (60 a second) on
## frames at another rate shows as frame-to-frame changes that don't follow the
## frame time. Headless, offline, scratch data:
##   XDG_DATA_HOME=<dir> godot --headless --path . res://tools/probe/smooth_camera_probe.tscn -- --fps=144 --view=shoulder
## --view=shoulder|overhead, --fps (0: uncapped), --turn (rad/s), --seconds,
## --jitter (Engine.physics_jitter_fix, default the project's), --shots=<dir>
## (with a display: saves frames at 2 s and 5 s into the walk).

class Driver extends Node:
	var probe: Node
	func _process(delta: float) -> void: probe._drive(delta)

class Sampler extends Node:
	var probe: Node
	func _process(delta: float) -> void: probe._sample(delta)

var _rows: Array = []
var _running := false
var _turn := 1.2


func _parse_args() -> void:
	super._parse_args()
	_args.erase("online")
	_args["shot"] = ""
	_args["world"] = "realm"
	GameServer.debug_godmode = true


func _take_screenshot() -> void: pass


func _ready() -> void:
	super._ready()
	var d := Driver.new()
	d.probe = self
	d.process_priority = -1000000  # before the player: the "mouse" moved since the last frame
	add_child.call_deferred(d)
	var s := Sampler.new()
	s.probe = self
	s.process_priority = 1000000  # after everything placed this frame's camera and model
	add_child.call_deferred(s)
	_run.call_deferred()


func _drive(delta: float) -> void:
	if not _running: return
	player.camera_yaw += _turn * delta
	player.debug_input = Vector2(0, -1)


func _sample(delta: float) -> void:
	if not _running: return
	var cam := player.camera.global_transform
	var fwd := -cam.basis.z
	_rows.append({dt = delta, yaw = atan2(-fwd.x, -fwd.z), cam = cam.origin, model = player.model.global_position,
		reach = cam.origin.distance_to(player.model.global_position), frames = Engine.get_process_frames(),
		phase = float(player.model.get("_phase")) if "_phase" in player.model else 0.0})


func _run() -> void:
	while not is_instance_valid(world) or _traveling or player.frozen:
		await get_tree().process_frame
	_turn = float(_args.get("turn", 1.2))
	Engine.max_fps = int(_args.get("fps", 144))
	if _args.has("jitter"): Engine.physics_jitter_fix = float(_args.jitter)
	if is_instance_valid(player.ground_view):
		player.ground_view.camera_mode = 1 if str(_args.get("view", "shoulder")) == "shoulder" else 0
	for i in 120: await get_tree().process_frame  # settle after arriving
	_running = true
	var seconds := float(_args.get("seconds", 8.0))
	var started := Time.get_ticks_msec()
	var shots := str(_args.get("shots", ""))
	var shot_at := [2000, 5000]
	while Time.get_ticks_msec() - started < seconds * 1000.0:
		await get_tree().process_frame
		if shots != "" and not shot_at.is_empty() and Time.get_ticks_msec() - started >= shot_at[0] and DisplayServer.get_name() != "headless":
			DirAccess.make_dir_recursive_absolute(shots)
			get_viewport().get_texture().get_image().save_png(shots.path_join("walk_%d.png" % shot_at.pop_front()))
	_running = false
	player.debug_input = Vector2.ZERO
	_report()
	get_tree().quit()


## How unevenly a quantity advances: each frame's rate (change / frame time)
## against the previous frame's. Smooth motion keeps neighbouring rates close.
func _evenness(name: String, step: Callable) -> void:
	var rates: Array = []
	for i in range(1, _rows.size()):
		var dt: float = _rows[i].dt
		if dt <= 0.0: continue
		rates.append(step.call(_rows[i - 1], _rows[i]) / dt)
	var mean := 0.0
	for r: float in rates: mean += absf(r)
	mean /= maxf(1.0, rates.size())
	if mean < 1e-5:
		print("SMOOTH %-12s not moving" % name)
		return
	var jumps: Array = []
	var still := 0
	for i in range(1, rates.size()):
		jumps.append(absf(rates[i] - rates[i - 1]) / mean)
		if absf(rates[i]) < mean * 0.05: still += 1
	jumps.sort()
	var n := jumps.size()
	var over := jumps.filter(func(j: float) -> bool: return j > 0.25).size()
	print("SMOOTH %-12s mean rate %8.3f/s  frame-to-frame change median %5.1f%%  p95 %5.1f%%  worst %6.1f%%  frames >25%%: %4d of %d  frames standing still: %d" % [
		name, mean, jumps[n / 2] * 100.0, jumps[int(n * 0.95)] * 100.0, jumps[-1] * 100.0, over, n, still])


func _report() -> void:
	var dts: Array = _rows.map(func(r: Dictionary) -> float: return r.dt * 1000.0)
	dts.sort()
	var n := dts.size()
	print("SMOOTH frames %d, frame time median %.2f ms, p99 %.2f ms, worst %.2f ms, physics jitter fix %.2f" % [
		n, dts[n / 2], dts[int(n * 0.99)], dts[-1], Engine.physics_jitter_fix])
	_evenness("camera turn", func(a: Dictionary, b: Dictionary) -> float: return wrapf(b.yaw - a.yaw, -PI, PI))
	_evenness("camera move", func(a: Dictionary, b: Dictionary) -> float:
		return Vector2(b.cam.x - a.cam.x, b.cam.z - a.cam.z).length())
	_evenness("model move", func(a: Dictionary, b: Dictionary) -> float:
		return Vector2(b.model.x - a.model.x, b.model.z - a.model.z).length())
	# The camera's biggest jumps, with its distance from the model (a sweep pulling it in shows there).
	var jumps: Array = []
	for i in range(1, _rows.size()):
		var a: Dictionary = _rows[i - 1]
		var b: Dictionary = _rows[i]
		jumps.append([Vector2(b.cam.x - a.cam.x, b.cam.z - a.cam.z).length() / maxf(b.dt, 1e-4), i, a.reach, b.reach, b.dt * 1000.0])
	jumps.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	for j: Array in jumps.slice(0, 6):
		print("SMOOTH camera jump frame %d: %.1f m/s, distance to model %.2f -> %.2f m, frame %.1f ms" % [j[1], j[0], j[2], j[3], j[4]])
	_evenness("stride", func(a: Dictionary, b: Dictionary) -> float: return wrapf(b.phase - a.phase, 0.0, TAU))
