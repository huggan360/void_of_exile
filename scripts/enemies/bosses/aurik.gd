extends EndgameBoss
## Aurik (Wing of Gold), the treasurer who took the King's gold (docs/ENDGAME.md;
## after RotMG's Treasurer Gemsbok). Coins spiral and curve off him; gilded
## decoys in his shape stand up round the vault and fire with him (shoot the
## real one); the vault rains coin on marked squares; cutthroats slip in.
const GOLD := Color("ffc84a")
const SILVER := Color("dfe6f0")
const RUBY := Color("ff4a6a")


func _ready() -> void:
	super._ready()
	glow_color = GOLD
	glow_alt = SILVER


func _phase_started(index: int) -> void:
	immune = false
	behavior = "skirmish"
	move_speed = 2.4 + index * 0.45
	match index:
		0:
			taunt("Aurik counts you: \"Every one of you has a price.\"", 3.0)
			set_cycle(12.0, [[0.6, _coin_spiral], [3.6, _coin_toss], [5.6, _decoys], [8.0, _coin_toss], [9.8, _gem_shotgun]])
		1:
			taunt("\"The vault opens. Mind your heads.\"", 3.0)
			set_cycle(11.0, [[0.5, _vault_rain], [2.8, _cutthroats], [4.2, _coin_toss], [6.4, _coin_spiral], [8.8, _vault_rain]])
		2:
			taunt("\"No... NO! It's all MINE!\"", 3.0)
			set_cycle(9.0, [[0.4, _gem_shotgun], [1.6, _coin_nova], [3.6, _decoys], [4.6, _vault_rain], [6.6, _gem_shotgun], [7.6, _coin_toss]])


func _rest_line(next: int) -> String:
	return "Aurik opens the vault" if next == 1 else "The treasurer is bankrupt"


func _coin_spiral() -> void:
	model.boss_pose("channel", 3.0)
	spiral(4, 20, 2.8, 0.19, bolt("gold_coin", GOLD, Vector2i(110, 140), 6.0), randf() * TAU)


## Coins tossed in arcs that curve back across you.
func _coin_toss() -> void:
	model.boss_pose("cast", 0.6)
	var dir := aim_dir()
	after(0.5, func() -> void:
		for sense: float in [-1.0, 1.0]:
			fire_fan(shot_origin(), dir.rotated(Vector3.UP, sense * 0.5), 4, 9.0,
				bolt("silver_coin", SILVER, Vector2i(110, 140), 8.5, {turn = -sense * 0.6})))


func _gem_shotgun() -> void:
	model.boss_pose("cleave_windup", 0.6)
	var dir := aim_dir()
	after(0.6, func() -> void:
		model.boss_pose("cleave_release", 0.4)
		fire_fan(shot_origin(), dir, 9, 7.0, bolt("gem_shard", RUBY, Vector2i(130, 165), 11.0)))


## Gilded decoys in his shape stand up round the vault and fire coin rings.
func _decoys() -> void:
	if support("decoys").size() >= 3: return
	model.boss_pose("summon", 1.2)
	taunt("\"Which of us is real? Pay to find out.\"", 2.4)
	var r := room_radius() - 4.0
	var start := randf() * TAU
	for k in 3 - support("decoys").size():
		var decoy := spawn_support("coin_decoy", ring_point(start + TAU * k / 3.0, r), "decoys", true, true)
		if decoy: arm_summon(decoy, k * 0.25)


## Coin rains on marked squares round each of you.
func _vault_rain() -> void:
	model.boss_pose("summon", 1.4)
	for at in targets(6):
		for k in 3:
			var spot := at + Vector3(randf_range(-3.5, 3.5), 0, randf_range(-3.5, 3.5))
			hazards.circle(spot, 2.0, 1.2 + k * 0.35, Vector2i(140, 175), GOLD, {spikes = true})
			after(1.25 + k * 0.35, func() -> void:
				glow_burst(spot, GOLD)
				var origin := spot
				origin.y = shot_origin().y
				for i in 6: shoot(origin, Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 6.0 + k), bolt("gold_coin", GOLD, Vector2i(100, 130), 5.0)))


func _cutthroats() -> void:
	if support("add").size() >= 3: return
	for k in 2:
		var at := ring_point(randf() * TAU, room_radius() - 2.0)
		var cut := spawn_support("elite_cutthroat", at, "add")
		if cut: arm_summon(cut, 0.4 * k)


func _coin_nova() -> void:
	model.boss_pose("slam_windup", 0.9)
	var gap := gap_angle()
	mark_ring_gaps(gap, 36.0, 0.9, GOLD)
	after(0.9, func() -> void:
		model.boss_pose("slam_release", 0.5)
		for k in 3:
			after(k * 0.3, func() -> void:
				fire_ring(shot_origin(), 28, bolt("gold_coin" if k % 2 == 0 else "silver_coin", GOLD if k % 2 == 0 else SILVER,
					Vector2i(130, 160), 5.0 + k * 0.6), gap + k * 0.1, 36.0)))


func _reset_hook() -> void:
	super._reset_hook()
	despawn_support()
