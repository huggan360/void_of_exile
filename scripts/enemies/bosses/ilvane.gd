extends EndgameBoss
## Ilvane (Wing of Faith), the archbishop who took the King's faith
## (docs/ENDGAME.md; after RotMG's Archbishop Leucoryx). Half dawn, half dusk.
## An Orb of Dawn and an Orb of Dusk float round his hall: while the dawn orb
## lives he heals and his slow white orbs come thicker; while the dusk orb lives
## his black lances come faster. He turns to dawn at 66% and dusk at 33%.
const DAWN := Color("fff0b0")
const SUN := Color("ffd060")
const DUSK := Color("8a4aff")
const NIGHT := Color("2a1a4a")


func _ready() -> void:
	super._ready()
	glow_color = DAWN
	glow_alt = DUSK


func _phase_started(index: int) -> void:
	immune = false
	behavior = "skirmish"
	move_speed = 2.4 + index * 0.3
	_orbs()
	match index:
		0:
			taunt("Ilvane lifts his mace: \"Kneel, and be forgiven.\"", 3.0)
			set_cycle(12.0, [[0.6, _dawn_orbs], [3.0, _dusk_lances], [5.4, _halo], [7.6, _dawn_orbs], [9.8, _dusk_lances]])
		1:
			glow_color = DAWN
			taunt("\"Dawn breaks over the faithless!\"", 3.0)
			set_cycle(11.0, [[0.6, _sun_rays], [5.0, _dawn_orbs], [7.4, _halo], [9.0, _dawn_orbs]])
		2:
			glow_color = DUSK
			taunt("\"And night falls on the rest.\"", 3.0)
			set_cycle(10.0, [[0.6, _dusk_rays], [4.2, _dusk_lances], [5.6, _dusk_lances], [7.2, _halo], [8.4, _dusk_lances]])


func _rest_line(next: int) -> String:
	return "Ilvane turns to the dawn" if next == 1 else "Ilvane turns to the dusk"


func _combat(delta: float) -> void:
	# The Orb of Dawn mends him while it lives.
	if not resting and not support("dawn").is_empty():
		heal(max_hp * 0.004 * delta, max_hp)


## Both orbs return at each stage.
func _orbs() -> void:
	despawn_support("dawn")
	despawn_support("dusk")
	for spec in [["orb_of_dawn", "dawn", 0.0], ["orb_of_dusk", "dusk", PI]]:
		var orb := spawn_support(spec[0], ring_point(float(spec[2]), 7.0), spec[1], false, true)
		if orb:
			orb.orbit_angle = float(spec[2])
			arm_summon(orb, 0.5)


func _dawn_power() -> int:
	return 2 if not support("dawn").is_empty() else 1


func _dusk_power() -> int:
	return 2 if not support("dusk").is_empty() else 1


## Slow white orbs that curve inward, more while the dawn orb lives.
func _dawn_orbs() -> void:
	model.boss_pose("cast", 0.8)
	var dir := aim_dir()
	after(0.7, func() -> void:
		for sense: float in [-1.0, 1.0]:
			fire_fan(shot_origin(), dir.rotated(Vector3.UP, sense * 0.7), 3 * _dawn_power(), 9.0,
				bolt("dawn_orb", DAWN, Vector2i(120, 150), 4.8, {magic = true, turn = -sense * 0.35, size = 1.15})))


## Fast black lances, faster and thicker while the dusk orb lives.
func _dusk_lances() -> void:
	model.boss_pose("cleave_windup", 0.5)
	var dir := aim_dir()
	after(0.5, func() -> void:
		model.boss_pose("cleave_release", 0.4)
		for k in _dusk_power():
			after(k * 0.25, func() -> void:
				fire_fan(shot_origin(), dir, 5, 10.0, bolt("dusk_lance", DUSK, Vector2i(140, 170), 12.0 + k * 1.5, {pierce_players = true}))))


## A halo ripples out from him; the ring behind it has two gaps.
func _halo() -> void:
	model.boss_pose("summon", 1.2)
	var gap := gap_angle()
	mark_ring_gaps(gap, 40.0, 1.0, SUN)
	after(1.0, func() -> void:
		cast_ripple(global_position, {radius = room_radius(), speed = 9.0, damage_min = 110, damage_max = 140, magic = true}, SUN, players(), [])
		fire_ring(shot_origin(), 24, bolt("halo_ring", SUN, Vector2i(120, 150), 5.5, {magic = true}), gap, 40.0))


## Three rays of the sun turn round him.
func _sun_rays() -> void:
	model.boss_pose("channel", 4.6)
	behavior = "stationary"
	var start := randf() * TAU
	var sense := -1.0 if randf() < 0.5 else 1.0
	var born := Time.get_ticks_msec() / 1000.0
	for k in 3:
		var arm := k
		var axis := func() -> Array:
			var t := Time.get_ticks_msec() / 1000.0 - born
			var dir := Vector3.FORWARD.rotated(Vector3.UP, start + arm * TAU / 3.0 + sense * t * 0.55)
			return [global_position + dir * 1.5, dir]
		hazards.ray(axis, room_radius() + 4.0, 1.6, 1.2, 3.4, Vector2i(150, 185), 0.45, SUN, {group = "sun"})
	after(4.6, func() -> void: behavior = "skirmish")


## Dusk: two black rays sweep toward each other while lances fly.
func _dusk_rays() -> void:
	model.boss_pose("channel", 4.0)
	behavior = "stationary"
	var aim := gap_angle() + PI
	var born := Time.get_ticks_msec() / 1000.0
	for s: float in [-1.0, 1.0]:
		var side := s
		var axis := func() -> Array:
			var t := Time.get_ticks_msec() / 1000.0 - born
			var dir := Vector3.FORWARD.rotated(Vector3.UP, aim + side * (1.4 - t * 0.45))
			return [global_position + dir * 1.5, dir]
		hazards.ray(axis, room_radius() + 4.0, 1.4, 1.0, 3.0, Vector2i(160, 195), 0.45, DUSK, {group = "dusk"})
	after(1.2, _dusk_lances)
	after(4.0, func() -> void: behavior = "skirmish")


func _reset_hook() -> void:
	super._reset_hook()
	despawn_support()
