extends EndgameBoss
## Vesperine (8.0/10), the moon-spirit who cursed Moonhollow (docs/ENDGAME.md
## section 8). Her fight follows the moon:
##   Full moon   rings that grow outward in waves, lanterns that drift and curve.
##   Waning      a crescent of light sweeps the square; the villagers rise.
##   New moon    the lights go out: star tears fall on everyone, spirals of
##               lanterns, and the crescent sweeps twice.
const MOON := Color("c8e0ff")
const AMBER := Color("ffb060")
const STAR := Color("a8c8ff")


func _ready() -> void:
	super._ready()
	glow_color = MOON
	glow_alt = AMBER


func _phase_started(index: int) -> void:
	behavior = "spirit" if index < 2 else "skirmish"
	move_speed = 2.6 + index * 0.4
	match index:
		0:
			taunt("\"Hush now. The village is sleeping.\"", 3.0)
			set_cycle(12.0, [[0.6, _moon_waves], [4.4, _lanterns], [7.0, _moon_waves], [9.6, _lanterns]])
		1:
			taunt("\"Wake, my villagers. We have guests.\"", 3.0)
			_villagers(4)
			set_cycle(11.0, [[0.6, _crescent], [4.6, _lanterns], [6.8, _moon_waves], [9.0, _star_tears]])
		2:
			taunt("\"No moon tonight. Only me.\"", 3.0)
			GlowRipples.flood(self, -0.6, 3.0)
			set_cycle(10.0, [[0.6, _star_tears], [2.6, _crescent], [5.2, _lantern_spiral], [7.4, _crescent], [8.8, _star_tears]])


func _rest_line(next: int) -> String:
	return "The moon begins to wane" if next == 1 else "The moon goes dark"


func _villagers(count: int) -> void:
	for k in count:
		var v := spawn_support("hollow_villager", ring_point(TAU * k / count, room_radius() - 3.0), "add")
		if v: arm_summon(v, k * 0.3)


## Rings that grow outward, each a little wider than the last, with turning gaps.
func _moon_waves() -> void:
	model.boss_pose("channel", 2.2)
	var gap := gap_angle()
	for k in 3:
		after(0.5 + k * 0.5, func() -> void:
			fire_ring(shot_origin(), 20 + k * 4, bolt("star_tear", MOON, Vector2i(100, 125), 4.5 + k * 0.6), gap + k * 0.35, 36.0)
			glow_wave(MOON, {speed = 10.0}))


## Paper lanterns that drift out and curve back across you.
func _lanterns() -> void:
	model.boss_pose("cast", 0.8)
	var dir := aim_dir()
	after(0.7, func() -> void:
		for sense: float in [-1.0, 1.0]:
			fire_fan(shot_origin(), dir.rotated(Vector3.UP, sense * 0.9), 4, 12.0,
				bolt("moon_lantern", AMBER, Vector2i(105, 130), 4.2, {turn = -sense * 0.5, magic = true, size = 1.2})))


## A crescent of moonlight sweeps round her.
func _crescent() -> void:
	model.boss_pose("channel", 3.6)
	behavior = "stationary"
	var start := gap_angle() + PI
	var sense := -1.0 if randf() < 0.5 else 1.0
	var born := Time.get_ticks_msec() / 1000.0
	var sweeps := 1 if phase < 2 else 2
	for k in sweeps:
		var arm := k
		var axis := func() -> Array:
			var t := Time.get_ticks_msec() / 1000.0 - born
			var dir := Vector3.FORWARD.rotated(Vector3.UP, start + arm * PI + sense * t * 0.9)
			return [global_position + dir * 1.5, dir]
		hazards.ray(axis, room_radius() + 3.0, 2.6, 1.0, 2.6, Vector2i(130, 160), 0.45, MOON, {group = "crescent"})
	after(3.6, func() -> void: behavior = "skirmish" if phase >= 2 else "spirit")


## Tears of starlight fall on each of you and burst.
func _star_tears() -> void:
	model.boss_pose("summon", 1.4)
	for at in targets(6):
		for k in 3:
			var spot := at + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
			hazards.circle(spot, 2.0, 1.1 + k * 0.4, Vector2i(120, 150), STAR, {spikes = true})
			after(1.15 + k * 0.4, func() -> void:
				var origin := spot
				origin.y = shot_origin().y
				for i in 6: shoot(origin, Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 6.0 + k), bolt("star_tear", STAR, Vector2i(95, 120), 5.0)))


func _lantern_spiral() -> void:
	model.boss_pose("channel", 3.0)
	spiral(4, 22, 2.8, 0.2, bolt("moon_lantern", AMBER, Vector2i(105, 130), 5.0, {magic = true}), randf() * TAU)


func _reset_hook() -> void:
	super._reset_hook()
	despawn_support()
