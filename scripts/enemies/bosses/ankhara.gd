extends EndgameBoss
## Ankhara (8.5/10), the sun lioness of the Sunken Lion Temple
## (docs/ENDGAME.md section 8).
##   Noon      rays of the sun turn round her, gold rings with gaps, scarabs.
##   Radiant   she pounces on the nearest of you and roars a ring; temple cats.
##   Eclipse   the sun goes dark round her: lapis spirals, rays that cross,
##             and pounces one after another.
const GOLD := Color("ffd060")
const LAPIS := Color("3a6aff")
const PALE := Color("ffe9a8")


func _ready() -> void:
	super._ready()
	glow_color = GOLD
	glow_alt = LAPIS


func _phase_started(index: int) -> void:
	behavior = "skirmish"
	move_speed = 2.6 + index * 0.5
	match index:
		0:
			taunt("\"Kneel before the sun.\"", 3.0)
			set_cycle(12.0, [[0.6, _sun_rays], [5.0, _gold_ring], [7.4, _scarabs], [9.4, _gold_ring]])
		1:
			taunt("\"The pride hunts!\"", 3.0)
			for k in 2:
				var cat := spawn_support("gilded_lioness", ring_point(TAU * k / 2.0, 7.0), "add")
				if cat: arm_summon(cat, k * 0.4)
			set_cycle(10.0, [[0.6, _pounce], [2.6, _gold_ring], [4.6, _pounce], [6.8, _sun_rays]])
		2:
			taunt("\"Then let there be NO sun.\"", 3.0)
			GlowRipples.flood(self, -0.5, 3.0)
			set_cycle(10.0, [[0.6, _lapis_spiral], [3.6, _pounce], [5.0, _cross_rays], [8.0, _pounce]])


func _rest_line(next: int) -> String:
	return "Ankhara bares her fangs" if next == 1 else "The sun goes dark"


func _sun_rays() -> void:
	model.boss_pose("channel", 4.4)
	behavior = "stationary"
	var start := randf() * TAU
	var born := Time.get_ticks_msec() / 1000.0
	for k in 4:
		var arm := k
		var axis := func() -> Array:
			var t := Time.get_ticks_msec() / 1000.0 - born
			var dir := Vector3.FORWARD.rotated(Vector3.UP, start + arm * TAU / 4.0 + t * 0.5)
			return [global_position + dir * 1.5, dir]
		hazards.ray(axis, room_radius() + 3.0, 1.6, 1.2, 3.2, Vector2i(130, 165), 0.45, GOLD, {group = "sun"})
	after(4.4, func() -> void: behavior = "skirmish")


func _cross_rays() -> void:
	model.boss_pose("channel", 3.6)
	var aim := gap_angle() + PI
	var born := Time.get_ticks_msec() / 1000.0
	for s: float in [-1.0, 1.0]:
		var side := s
		var axis := func() -> Array:
			var t := Time.get_ticks_msec() / 1000.0 - born
			var dir := Vector3.FORWARD.rotated(Vector3.UP, aim + side * (1.3 - t * 0.5))
			return [global_position + dir * 1.5, dir]
		hazards.ray(axis, room_radius() + 3.0, 1.6, 1.0, 2.8, Vector2i(140, 175), 0.45, LAPIS, {group = "eclipse"})


func _gold_ring() -> void:
	model.boss_pose("summon", 1.0)
	var gap := gap_angle()
	mark_ring_gaps(gap, 40.0, 0.9, GOLD)
	after(0.9, func() -> void:
		fire_ring(shot_origin(), 24, bolt("sun_disc", GOLD, Vector2i(115, 145), 5.5, {magic = true}), gap, 40.0))


func _scarabs() -> void:
	if support("add").size() >= 4: return
	for k in 2:
		var s := spawn_support("scarab_swarm", ring_point(randf() * TAU, room_radius() - 3.0), "add")
		if s: arm_summon(s, k * 0.3)


func _pounce() -> void:
	var target := nearest_player()
	if target == null: return
	var at: Vector3 = target.global_position
	hazards.circle(at, 3.4, 1.0, Vector2i(150, 185), GOLD, {spikes = true})
	model.boss_pose("charge_windup", 1.0)
	after(1.0, func() -> void:
		global_position = Vector3(at.x, global_position.y, at.z)
		model.boss_pose("slam_release", 0.5)
		CameraShake.shake_from(self, at, 0.5, 40.0)
		fire_ring(shot_origin(), 18, bolt("lion_fang", PALE, Vector2i(120, 150), 6.5), randf() * TAU))


func _lapis_spiral() -> void:
	model.boss_pose("channel", 3.0)
	spiral(3, 24, 2.8, 0.2, bolt("lapis_orb", LAPIS, Vector2i(120, 150), 5.0), randf() * TAU)
	spiral(3, 24, 2.8, -0.2, bolt("ankh_ring", GOLD, Vector2i(110, 140), 4.4), randf() * TAU)


func _reset_hook() -> void:
	super._reset_hook()
	despawn_support()
