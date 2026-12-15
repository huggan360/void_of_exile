extends HeroModel
## The preview's character: the game's HeroModel, driven by the preview's
## buttons through the same animate(), hold and play_shot() the game uses.
## Walk and run in place (the mantle feels the air of the pace); attack winds
## up and shoots in a loop; idle, look around and look down jump straight to
## those parts of the long idle.

var mode := "idle"
var playback_speed := 1.0
var _mode_time := 0.0
var _last_mode := ""
var _cycle_shot := false

const ATTACK_CYCLE := {"archer": 1.0, "merrow": 0.85}
const WIND_UP := {"archer": 0.5, "merrow": 0.3}


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	delta *= playback_speed
	if _last_mode != mode:
		_mode_time = 0.0
		_last_mode = mode
		_cycle_shot = false
	_mode_time += delta
	var moving := mode in ["walk", "run"]
	run_blend = 1.0 if mode == "run" else 0.0
	demo_velocity = Vector3(0, 0, -(1.1 + 1.4 * run_blend)) if moving else Vector3.ZERO
	idle_override = -1.0
	match mode:
		"idle": idle_override = fmod(_mode_time, 24.0)
		"look_around": idle_override = 3.5 + fmod(_mode_time, 7.0)
		"look_down": idle_override = 10.5 + fmod(_mode_time, 5.0)
	hold = 0.0
	if mode == "attack":
		var cycle: float = ATTACK_CYCLE.get(class_id, 0.8)
		var wind: float = WIND_UP.get(class_id, 0.22)
		var c := fmod(_mode_time, cycle)
		if c < wind:
			hold = smoothstep(0.0, wind, c)
			_cycle_shot = false
		elif not _cycle_shot:
			_cycle_shot = true
			play_shot()
	animate(1.0 if moving else 0.0, delta)


## Sample a pose with fixed steps so scrubbing also settles the cloth.
func seek(time: float) -> void:
	_time = 0.0
	_mode_time = 0.0
	_phase = 0.0
	_walk = 0.0
	_still = 0.0
	_idle_weight = 1.0 if mode in ["idle", "look_around", "look_down"] else 0.0
	_idle_time = 0.0
	_shot = 0.0
	_since_shot = 99.0
	_cycle_shot = false
	_last_mode = mode
	var speed := playback_speed
	playback_speed = 1.0
	rig.transform = Transform3D.IDENTITY
	advance(0.0)
	for mantle: HeroCape in _capes.values(): mantle.reset()
	var remaining := time
	while remaining > 0.00001:
		var step := minf(remaining, 1.0 / 60.0)
		advance(step)
		remaining -= step
	playback_speed = speed
