extends EndgameBoss
## Malverne (8.5/10), master of the harvest cult in Thornhall Manor
## (docs/ENDGAME.md section 8; a Cultist Hideout homage, our own fight).
##   The Feast     sickles thrown in fans that come back, candle wax rings.
##   The Ritual    he stands in the middle and can't be hurt while his four
##                 acolytes chant at the corners; burning wicker crosses the hall.
##   The Burning   the wicker idol behind him catches fire: scythe charges and
##                 flaming rings, crows from the rafters.
const CRIMSON := Color("c03030")
const FLAME := Color("ff7a2a")
const WAX := Color("ff8a4a")
var _ritual := false


func _ready() -> void:
	super._ready()
	glow_color = FLAME
	glow_alt = CRIMSON


func _phase_started(index: int) -> void:
	_ritual = false
	immune = false
	behavior = "skirmish"
	move_speed = 2.6 + index * 0.4
	charge_arena_radius = room_radius() + 2.0
	match index:
		0:
			taunt("\"Welcome to the feast. You ARE the feast.\"", 3.0)
			set_cycle(11.0, [[0.6, _sickles], [3.0, _wax_ring], [5.4, _sickles], [8.0, _wicker_lines]])
		1: _begin_ritual()
		2:
			taunt("\"BURN WITH THE HARVEST!\"", 3.0)
			for k in 3:
				var crow := spawn_support("crow_familiar", ring_point(TAU * k / 3.0, 6.0), "add")
				if crow: arm_summon(crow, k * 0.2)
			set_cycle(9.0, [[0.4, _scythe_charge], [2.6, _burning_ring], [4.4, _sickles], [6.4, _scythe_charge], [8.0, _wax_ring]])


func _rest_line(next: int) -> String:
	return "Malverne begins the rite" if next == 1 else "The idol catches fire"


func _combat(_delta: float) -> void:
	if _ritual and support("acolytes").is_empty():
		_ritual = false
		immune = false
		status_text = ""
		behavior = "skirmish"
		model.boss_pose("rise", 0.8)
		taunt("\"You... interrupted my rite.\"", 2.5)
		set_cycle(10.0, [[0.6, _sickles], [2.4, _wicker_lines], [5.0, _wax_ring], [7.4, _scythe_charge]])


func _begin_ritual() -> void:
	_ritual = true
	immune = true
	behavior = "stationary"
	model.boss_pose("channel", 60.0)
	status_text = "The rite: snuff out the four acolytes"
	var r := room_radius() - 3.0
	for k in 4:
		var acolyte := spawn_support("candle_acolyte", center() + Vector3.FORWARD.rotated(Vector3.UP, PI * 0.25 + k * PI * 0.5) * r, "acolytes", true, true)
		if acolyte: arm_summon(acolyte, k * 0.2)
	set_cycle(7.0, [[0.6, _wicker_lines], [3.6, _wax_ring]])


## Sickles thrown in a fan: they fly out, stop and come back.
func _sickles() -> void:
	model.boss_pose("cast", 0.6)
	var dir := aim_dir()
	after(0.55, func() -> void:
		fire_fan(shot_origin(), dir, 7, 11.0, bolt("sickle", CRIMSON, Vector2i(110, 140), 10.0, {returns = 0.55, range = 18.0})))


func _wax_ring() -> void:
	model.boss_pose("summon", 1.0)
	var gap := gap_angle()
	mark_ring_gaps(gap, 40.0, 0.9, WAX)
	after(0.9, func() -> void:
		fire_ring(shot_origin(), 24, bolt("candle_wax", WAX, Vector2i(105, 130), 5.5,
			{effects = [{id = "speed", amount = -3, duration = 1.5}], effect_source = "Hot wax"}), gap, 40.0))


## Lines of burning wicker cross the hall, one after another.
func _wicker_lines() -> void:
	var r := room_radius()
	var dir := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	var side := Vector3(-dir.z, 0, dir.x)
	for k in 4:
		var offset := -r * 0.75 + k * r * 0.5
		# The wicker keeps burning for a while after it lights.
		hazards.lane(center() + side * offset, dir, r * 2.0, 2.0, 1.0 + k * 0.6, 2.4, Vector2i(110, 140), 0.6, FLAME, {height = 0.8})


func _scythe_charge() -> void:
	var dir := aim_dir()
	model.boss_pose("charge_windup", 0.9)
	hazards.lane(global_position + dir * 8.0, dir, 16.0, 3.0, 0.9, 0.0, Vector2i.ZERO, 0.0, FLAME)
	after(0.9, func() -> void:
		model.boss_pose("charge", 0.8)
		start_charge(dir, 16.0, 17.0, Vector2i(150, 180), func() -> void:
			fire_ring(shot_origin(), 16, bolt("wicker_ember", FLAME, Vector2i(110, 140), 6.0), randf() * TAU)))


func _burning_ring() -> void:
	model.boss_pose("slam_windup", 0.8)
	after(0.8, func() -> void:
		model.boss_pose("slam_release", 0.5)
		for k in 2:
			after(k * 0.35, func() -> void: fire_ring(shot_origin(), 22, bolt("wicker_ember", FLAME if k == 0 else CRIMSON, Vector2i(120, 150), 5.5 + k), k * 0.14)))


func _reset_hook() -> void:
	super._reset_hook()
	_ritual = false
	despawn_support()
