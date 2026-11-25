extends EndgameBoss
## Brannoc (Wing of Iron), the war chief who took the King's army
## (docs/ENDGAME.md; after RotMG's Chief Beisa). Star-maces thrown in arcs that
## come back, a shield charge, elite squads (brute, falconer, cutthroat) called
## to the hall, and at the rally his banner marks where the maces will fall.
const STEEL := Color("c8d0dc")
const CRIMSON := Color("c03030")
const BRONZE := Color("d08a3a")


func _ready() -> void:
	super._ready()
	glow_color = CRIMSON
	glow_alt = BRONZE


func _phase_started(index: int) -> void:
	immune = false
	behavior = "chase"
	move_speed = 2.6 + index * 0.5
	charge_arena_radius = room_radius() + 2.0
	match index:
		0:
			taunt("Brannoc slams his shield: \"Form ranks!\"", 3.0)
			_squad(["elite_brute", "elite_falconer"])
			set_cycle(12.0, [[0.6, _star_maces], [3.0, _shield_charge], [6.0, _sword_arc], [8.4, _star_maces], [10.0, _sword_arc]])
		1:
			taunt("\"RALLY TO THE BANNER!\"", 3.0)
			_squad(["elite_brute", "elite_falconer", "elite_cutthroat"])
			set_cycle(11.0, [[0.6, _ballistic_stars], [3.6, _shield_charge], [6.2, _star_maces], [8.4, _sword_arc]])
		2:
			taunt("\"I will NOT fall to rabble!\"", 3.0)
			set_cycle(8.5, [[0.4, _shield_charge], [2.6, _star_ring], [4.2, _sword_arc], [5.6, _star_maces], [7.2, _sword_arc]])


func _rest_line(next: int) -> String:
	return "Brannoc plants his war banner" if next == 1 else "Brannoc makes his last stand"


func _squad(ids: Array) -> void:
	for k in ids.size():
		var at := ring_point(TAU * k / ids.size() + randf(), room_radius() - 3.0)
		var elite := spawn_support(str(ids[k]), at, "add")
		if elite: arm_summon(elite, 0.4 * k)


## Spiked star-maces thrown in a fan; they slow, turn and come back.
func _star_maces() -> void:
	model.boss_pose("cast", 0.7)
	var dir := aim_dir()
	after(0.6, func() -> void:
		fire_fan(shot_origin(), dir, 5, 14.0, bolt("star_mace", STEEL, Vector2i(140, 170), 9.0, {size = 1.25, returns = 0.6, range = 22.0})))


func _shield_charge() -> void:
	var dir := aim_dir()
	model.boss_pose("charge_windup", 1.0)
	hazards.lane(global_position + dir * 9.0, dir, 18.0, 3.2, 1.0, 0.0, Vector2i.ZERO, 0.0, CRIMSON)
	after(1.0, func() -> void:
		model.boss_pose("charge", 0.9)
		start_charge(dir, 18.0, 17.0, Vector2i(170, 210), func() -> void:
			model.boss_pose("charge_recover", 0.6)
			for s: float in [-1.0, 1.0]:
				fire_fan(shot_origin(), dir.rotated(Vector3.UP, s * PI * 0.5), 4, 12.0, bolt("falcon_feather", STEEL, Vector2i(120, 150), 8.0))))


## A wide sawtooth swing in front of him.
func _sword_arc() -> void:
	model.boss_pose("cleave_windup", 0.8)
	var dir := aim_dir()
	hazards.lane(global_position + dir * 4.0, dir, 8.0, 7.0, 0.8, 0.0, Vector2i.ZERO, 0.0, CRIMSON)
	after(0.8, func() -> void:
		model.boss_pose("cleave_release", 0.5)
		fire_fan(shot_origin(), dir, 11, 9.0, bolt("banner_spear", CRIMSON, Vector2i(150, 185), 10.0, {range = 14.0})))


## The banner marks where maces will land; each bursts into a ring.
func _ballistic_stars() -> void:
	model.boss_pose("summon", 1.4)
	for at in targets(4):
		for k in 2:
			var spot := at + Vector3(randf_range(-4.0, 4.0), 0, randf_range(-4.0, 4.0))
			hazards.circle(spot, 2.6, 1.4 + k * 0.5, Vector2i(150, 185), BRONZE, {spikes = true})
			after(1.45 + k * 0.5, func() -> void:
				glow_burst(spot, BRONZE)
				var origin := spot
				origin.y = shot_origin().y
				for i in 8: shoot(origin, Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0), bolt("star_mace", STEEL, Vector2i(120, 150), 5.0)))


func _star_ring() -> void:
	model.boss_pose("slam_windup", 0.8)
	after(0.8, func() -> void:
		model.boss_pose("slam_release", 0.5)
		CameraShake.shake_from(self, global_position, 0.4, boss_def.bar_radius)
		fire_ring(shot_origin(), 20, bolt("star_mace", STEEL, Vector2i(140, 170), 6.5, {returns = 0.5, range = 18.0}), randf() * TAU))


func _reset_hook() -> void:
	super._reset_hook()
	despawn_support()
