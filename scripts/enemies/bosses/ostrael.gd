extends EndgameBoss
## Ostrael (9.0/10), the forgotten king of the Sundered Throne (docs/ENDGAME.md
## section 8; a Shatters homage, our own fight).
##   The Court     wide crystal sword arcs, shards raining from the ceiling.
##   Fractured     he slams his sword and the floor shatters into lanes that
##                 turn round him; crystal eyes float in and fire with him.
##   Forgotten     he vanishes and reappears beside one of you before each blow,
##                 double arcs, a crown of shards that orbits him.
const VIOLET := Color("c070ff")
const ICE := Color("8ad8ff")
const SLATE := Color("6a6878")


func _ready() -> void:
	super._ready()
	glow_color = VIOLET
	glow_alt = ICE


func _phase_started(index: int) -> void:
	behavior = "chase"
	move_speed = 2.4 + index * 0.4
	match index:
		0:
			taunt("\"Who disturbs the throne?\"", 3.0)
			set_cycle(11.0, [[0.6, _sword_arcs], [3.2, _shard_rain], [6.0, _sword_arcs], [8.6, _slate_ring]])
		1:
			taunt("\"My kingdom broke. So will you.\"", 3.0)
			for k in 3:
				var eye := spawn_support("prism_eye", ring_point(TAU * k / 3.0, 8.0), "eyes")
				if eye:
					eye.orbit_angle = TAU * k / 3.0
					arm_summon(eye, k * 0.3)
			set_cycle(11.0, [[0.6, _shatter_floor], [4.8, _sword_arcs], [7.0, _shard_rain], [9.2, _slate_ring]])
		2:
			taunt("\"I remember... nothing. Not even mercy.\"", 3.0)
			set_cycle(9.0, [[0.4, _blink_arcs], [3.0, _shard_crown], [5.0, _blink_arcs], [7.4, _shard_rain]])


func _rest_line(next: int) -> String:
	return "The throne cracks" if next == 1 else "The king is forgotten"


## Wide crescents of the crystal sword, three in a row.
func _sword_arcs() -> void:
	for k in 3:
		after(k * 0.7, func() -> void:
			model.boss_pose("cleave_windup" if k % 2 == 0 else "cleave_release", 0.5)
			fire_fan(shot_origin(), aim_dir(), 5, 14.0, bolt("crystal_sword_arc", VIOLET if k % 2 == 0 else ICE, Vector2i(140, 175), 9.5,
				{size = 1.3, pierce_players = true, range = 16.0})))


func _shard_rain() -> void:
	model.boss_pose("summon", 1.4)
	for at in targets(6):
		for k in 3:
			var spot := at + Vector3(randf_range(-3.5, 3.5), 0, randf_range(-3.5, 3.5))
			hazards.circle(spot, 2.0, 1.0 + k * 0.4, Vector2i(130, 165), VIOLET, {spikes = true})


func _slate_ring() -> void:
	model.boss_pose("slam_windup", 0.8)
	var gap := gap_angle()
	mark_ring_gaps(gap, 36.0, 0.8, ICE)
	after(0.8, func() -> void:
		model.boss_pose("slam_release", 0.5)
		fire_ring(shot_origin(), 26, bolt("slate_spike", SLATE, Vector2i(130, 160), 6.0), gap, 36.0))


## The floor shatters into lanes that turn round him.
func _shatter_floor() -> void:
	model.boss_pose("slam_windup", 1.0)
	behavior = "stationary"
	var start := randf() * TAU
	var born := Time.get_ticks_msec() / 1000.0
	for k in 3:
		var arm := k
		var axis := func() -> Array:
			var t := Time.get_ticks_msec() / 1000.0 - born
			var dir := Vector3.FORWARD.rotated(Vector3.UP, start + arm * TAU / 3.0 + t * 0.45)
			return [global_position + dir * 2.0, dir]
		hazards.ray(axis, room_radius() + 3.0, 2.2, 1.2, 3.4, Vector2i(150, 185), 0.45, VIOLET, {group = "shatter"})
	after(1.0, func() -> void:
		model.boss_pose("slam_release", 0.6)
		CameraShake.shake_from(self, global_position, 0.5, boss_def.bar_radius)
		for eye: Enemy in support("eyes"):
			var origin := eye.global_position
			origin.y = shot_origin().y
			fire_fan(origin, aim_dir(origin), 3, 12.0, bolt("throne_shard", ICE, Vector2i(120, 150), 8.0)))
	after(4.6, func() -> void: behavior = "chase")


## He steps out of the air beside one of you and swings twice.
func _blink_arcs() -> void:
	var list := players()
	if list.is_empty(): return
	var p: Node3D = list[randi() % list.size()]
	var at := p.global_position + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
	hazards.marker(at, 2.4, 0.8, VIOLET)
	after(0.8, func() -> void:
		global_position = Vector3(at.x, global_position.y, at.z)
		glow_burst(at, VIOLET)
		_sword_arcs())


## A crown of shards orbits him, then flies out.
func _shard_crown() -> void:
	model.boss_pose("channel", 2.4)
	fire_orbit(global_position, 4.0, 10, 6.0, 1.0, 1.0, bolt("throne_shard", VIOLET, Vector2i(120, 150), 6.0))
	after(1.8, func() -> void: fire_ring(shot_origin(), 20, bolt("crown_shard", ICE, Vector2i(130, 160), 7.0), randf() * TAU))


func _reset_hook() -> void:
	super._reset_hook()
	despawn_support()
