extends EndgameBoss
## A biome lord (BiomeLords): one fight shaped by the lord's `style`, its two
## shots and its biome's creatures, in three stages that get faster.
##   coils   spirals and rings with turning gaps, shots that curve back
##   quake   slams that crack the ground round it and burst into rings
##   rays    lanes of light turning round it while it fans shots at you
##   pounce  leaps onto the nearest of you and lands in a ring, quick fans
## From the second stage it calls its biome's creatures; at the last it does
## everything faster.

var spec: Dictionary
var _main: Dictionary
var _second: Dictionary
var _main_color := Color.WHITE
var _second_color := Color.WHITE


func _ready() -> void:
	super._ready()
	spec = BiomeLords.LORDS.get(def.id, BiomeLords.LORDS.azuryth)
	_main_color = Color(spec.shots[1])
	_second_color = Color(spec.shots[3])
	glow_color = _main_color
	glow_alt = _second_color


func _shot(index: int, damage: Vector2i, speed: float, extra := {}) -> Dictionary:
	var model := str(spec.shots[index * 2])
	if not "/" in model: model = "boss_projectiles/" + model
	var a := Boss.shot("orb", _main_color if index == 0 else _second_color, damage, speed, 0.22, 24.0,
		{voxel_model = model, authored_projectile = true, pixel_projectile = true, projectile_glow = 0.9, size = 1.1})
	a.merge(extra, true)
	return a


func _phase_started(index: int) -> void:
	behavior = "chase"
	move_speed = 2.4 + index * 0.5
	charge_arena_radius = 22.0
	var t := 1.0 - index * 0.15  # later stages run their cycle faster
	if index >= 1: _call_minions(2 + index)
	if index == 0: taunt("%s rises" % def.enemy_name, 2.5)
	match str(spec.style):
		"coils": set_cycle(11.0 * t, [[0.6, _coil_spiral], [4.0 * t, _gap_ring], [6.6 * t, _curving_fan], [8.8 * t, _gap_ring]])
		"quake": set_cycle(11.0 * t, [[0.6, _slam], [3.8 * t, _fan], [6.0 * t, _slam], [8.6 * t, _gap_ring]])
		"rays": set_cycle(12.0 * t, [[0.6, _turning_rays], [5.4 * t, _fan], [7.2 * t, _gap_ring], [9.4 * t, _fan]])
		_: set_cycle(9.0 * t, [[0.6, _pounce], [3.0 * t, _fan], [4.6 * t, _pounce], [7.0 * t, _gap_ring]])


func _rest_line(next: int) -> String:
	return "%s calls its kin" % def.enemy_name if next == 1 else "%s is enraged" % def.enemy_name


func _call_minions(count: int) -> void:
	if support("add").size() >= 6: return
	for k in count:
		var minion := spawn_support(str(spec.minion), global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / count) * 6.0, "add")
		if minion: arm_summon(minion, 0.3 * k)


func _fan() -> void:
	model.boss_pose("cast", 0.6)
	var dir := aim_dir()
	after(0.55, func() -> void:
		fire_fan(shot_origin(), dir, 5 + phase * 2, 10.0, _shot(0, Vector2i(80, 105), 9.0)))


func _curving_fan() -> void:
	model.boss_pose("cast", 0.7)
	var dir := aim_dir()
	after(0.6, func() -> void:
		for sense: float in [-1.0, 1.0]:
			fire_fan(shot_origin(), dir.rotated(Vector3.UP, sense * 0.6), 4, 10.0, _shot(1, Vector2i(75, 100), 7.5, {turn = -sense * 0.45})))


func _gap_ring() -> void:
	model.boss_pose("summon", 1.0)
	var gap := gap_angle() + randf_range(-0.7, 0.7)
	mark_ring_gaps(gap, 40.0, 0.9, _second_color)
	after(0.9, func() -> void:
		fire_ring(shot_origin(), 22 + phase * 4, _shot(1, Vector2i(80, 105), 5.5), gap, 40.0))


func _coil_spiral() -> void:
	model.boss_pose("channel", 3.2)
	spiral(3 + phase, 22, 3.0, 0.18, _shot(0, Vector2i(75, 100), 5.5), randf() * TAU)


## Slams: cracks open in rings round it, then burst into shots.
func _slam() -> void:
	model.boss_pose("slam_windup", 1.0)
	var start := randf() * TAU
	for k in 6 + phase * 2:
		var at := global_position + Vector3.FORWARD.rotated(Vector3.UP, start + TAU * k / (6 + phase * 2)) * 6.5
		hazards.circle(at, 2.4, 1.0, Vector2i(95, 120), _main_color, {spikes = true})
	after(1.0, func() -> void:
		model.boss_pose("slam_release", 0.5)
		CameraShake.shake_from(self, global_position, 0.4, boss_def.bar_radius)
		fire_ring(shot_origin(), 16, _shot(0, Vector2i(80, 105), 6.0), randf() * TAU))


func _turning_rays() -> void:
	model.boss_pose("channel", 4.4)
	behavior = "stationary"
	var start := randf() * TAU
	var sense := -1.0 if randf() < 0.5 else 1.0
	var born := Time.get_ticks_msec() / 1000.0
	for k in 2 + phase:
		var arm := k
		var arms := 2 + phase
		var axis := func() -> Array:
			var t := Time.get_ticks_msec() / 1000.0 - born
			var dir := Vector3.FORWARD.rotated(Vector3.UP, start + arm * TAU / arms + sense * t * 0.5)
			return [global_position + dir * 1.5, dir]
		hazards.ray(axis, 20.0, 1.4, 1.2, 3.2, Vector2i(100, 130), 0.45, _main_color, {group = "lord"})
	after(4.4, func() -> void: behavior = "chase")


func _pounce() -> void:
	var target := nearest_player()
	if target == null: return
	var at: Vector3 = target.global_position
	hazards.circle(at, 3.2, 1.0, Vector2i(110, 140), _main_color, {spikes = true})
	model.boss_pose("charge_windup", 1.0)
	after(1.0, func() -> void:
		global_position = Vector3(at.x, global_position.y, at.z)
		model.boss_pose("slam_release", 0.5)
		CameraShake.shake_from(self, at, 0.5, 40.0)
		fire_ring(shot_origin(), 14 + phase * 4, _shot(1, Vector2i(80, 105), 6.0), randf() * TAU))


func _reset_hook() -> void:
	super._reset_hook()
	despawn_support()
