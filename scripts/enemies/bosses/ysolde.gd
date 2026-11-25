extends EndgameBoss
## Ysolde (9.5/10), Morgrave's queen, in the Tasting Hall of the Reliquary
## (docs/ENDGAME.md). Three acts:
##   The Toast     she walks the hall with two cellar knights: goblet fans, black
##                 wine poured in lanes toward you, wine rings with gaps.
##   The Drinking  she kneels at the great casks and can't be hurt while they
##                 stand; a slow wine spiral turns round her, each cask bursts
##                 into a pool when broken. Then she rises flushed (drunk) and
##                 lurches at you in three short charges.
##   Last Call     hollowed out: counter-turning spirals of wine and glass, the
##                 hall's edge erupts and shrinks the floor, a dash and a full ring.
const WINE := Color("c01830")
const DARK := Color("5a0a18")
const SILVER := Color("dfe6f0")
const GLASS := Color("3a7a4a")
var _drinking := false


func _ready() -> void:
	super._ready()
	glow_color = WINE
	glow_alt = Color("ffc070")


func _phase_started(index: int) -> void:
	_drinking = false
	immune = false
	behavior = "chase"
	move_speed = 2.2 + index * 0.4
	charge_arena_radius = room_radius() + 2.0
	match index:
		0:
			taunt("Ysolde raises her goblet: \"To the King who listened!\"", 3.0)
			for side: float in [-1.0, 1.0]:
				var knight := spawn_support("reliquary_knight", global_position + Vector3(side * 5.0, 0, 3.0), "court", false, true)
				if knight: arm_summon(knight, 0.4)
			set_cycle(13.0, [[0.8, _goblet_fan], [3.0, _pour], [5.6, _wine_ring], [8.4, _goblet_fan], [10.4, _pour]])
		1: _begin_drinking()
		2:
			taunt("\"Last call, my loves.\"", 3.0)
			set_cycle(12.0, [[0.6, _last_call_spiral], [4.4, _shrink_floor], [7.4, _dash_ring], [10.0, _goblet_fan]])


func _rest_line(next: int) -> String:
	return "Ysolde drains her goblet" if next == 1 else "The wine runs out"


func _combat(_delta: float) -> void:
	if _drinking and support("casks").is_empty():
		_drinking = false
		immune = false
		status_text = ""
		model.boss_pose("rise", 1.0)
		behavior = "chase"
		taunt("\"More! Bring MORE!\"", 2.5)
		set_cycle(11.0, [[0.6, _lurch], [4.0, _bottle_burst], [6.6, _pour], [8.6, _pour], [9.6, _wine_ring]])


# --- The Toast -------------------------------------------------------------------------

func _goblet_fan() -> void:
	model.boss_pose("cast", 0.7)
	var dir := aim_dir()
	after(0.6, func() -> void:
		fire_fan(shot_origin(), dir, 7 if phase > 0 else 5, 11.0, bolt("goblet_spin", SILVER, Vector2i(110, 140), 8.5),
			bolt("black_rose", WINE, Vector2i(130, 160), 9.5, {size = 1.2})))


## She pours: three lanes of black wine run toward you, then spit drops sideways.
func _pour() -> void:
	model.boss_pose("summon", 1.2)
	var dir := aim_dir()
	var side := Vector3(-dir.z, 0, dir.x)
	for k: float in [-1.0, 0.0, 1.0]:
		var origin := global_position + side * k * 3.2
		hazards.lane(origin + dir * 9.0, dir, 18.0, 2.0, 1.0, 0.5, Vector2i(130, 160), 0.5, WINE, {height = 0.6})
	after(1.2, func() -> void:
		glow_wave(WINE, {speed = 12.0})
		for k in 6:
			var at := global_position + dir * (3.0 + k * 3.0)
			at.y = shot_origin().y
			for s: float in [-1.0, 1.0]:
				shoot(at, side * s, bolt("wine_glob", DARK, Vector2i(100, 130), 5.0)))


func _wine_ring() -> void:
	model.boss_pose("channel", 1.4)
	var gap := gap_angle() + randf_range(-0.8, 0.8)
	mark_ring_gaps(gap, 40.0, 0.9, WINE)
	after(0.9, func() -> void:
		fire_ring(shot_origin(), 26, bolt("wine_glob", WINE, Vector2i(120, 150), 5.5), gap, 40.0)
		after(0.45, func() -> void: fire_ring(shot_origin(), 26, bolt("bottle_shard", GLASS, Vector2i(110, 140), 6.5), gap + 0.12, 40.0)))


# --- The Drinking ----------------------------------------------------------------------

func _begin_drinking() -> void:
	_drinking = true
	immune = true
	behavior = "stationary"
	model.boss_pose("kneel", 30.0)
	status_text = "Ysolde drinks - break the great casks"
	var r := room_radius() - 3.0
	for k in 4:
		var at := center() + Vector3.FORWARD.rotated(Vector3.UP, PI * 0.25 + k * PI * 0.5) * r
		var cask := spawn_support("cellar_cask", at, "casks", true, true)
		if cask:
			arm_summon(cask, k * 0.3)
			cask.died.connect(func(_e: Enemy) -> void: _cask_burst(at))
	for k in 3:
		var servant := spawn_support("tasting_steward", center() + Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 3.0) * 6.0, "add")
		if servant: arm_summon(servant, 0.5)
	set_cycle(6.0, [[0.4, _drinking_spiral]])


func _drinking_spiral() -> void:
	spiral(3, 24, 4.8, 0.16, bolt("wine_glob", WINE, Vector2i(110, 140), 4.5), randf() * TAU)


## A broken cask leaves a pool of black wine that burns for a while.
func _cask_burst(at: Vector3) -> void:
	if not is_instance_valid(hazards): return
	hazards.circle(at, 4.2, 0.4, Vector2i(60, 80), WINE, {patch = {time = 14.0, tick = 0.6, damage = Vector2i(40, 55)}})
	glow_burst(at, WINE, {range = 9.0})


func _lurch() -> void:
	model.boss_pose("charge_windup", 0.8)
	var legs := 3
	for k in legs:
		after(0.8 + k * 1.1, func() -> void:
			var dir := aim_dir().rotated(Vector3.UP, randf_range(-0.35, 0.35))
			hazards.lane(global_position + dir * 5.0, dir, 10.0, 2.6, 0.35, 0.0, Vector2i.ZERO, 0.0, WINE)
			after(0.35, func() -> void:
				model.boss_pose("charge", 0.7)
				start_charge(dir, 10.0, 15.0, Vector2i(150, 180), func() -> void:
					fire_ring(shot_origin(), 12, bolt("wine_glob", DARK, Vector2i(110, 140), 5.0), randf() * TAU))))


func _bottle_burst() -> void:
	model.boss_pose("slam_windup", 0.8)
	after(0.8, func() -> void:
		model.boss_pose("slam_release", 0.5)
		fire_fan(shot_origin(), aim_dir(), 9, 9.0, bolt("bottle_shard", GLASS, Vector2i(120, 150), 9.0))
		fire_ring(shot_origin(), 18, bolt("bottle_shard", WINE, Vector2i(110, 140), 5.0), randf() * TAU))


# --- Last Call -------------------------------------------------------------------------

func _last_call_spiral() -> void:
	model.boss_pose("channel", 3.4)
	behavior = "stationary"
	var start := randf() * TAU
	spiral(2, 22, 3.2, 0.2, bolt("wine_glob", WINE, Vector2i(130, 160), 5.5), start)
	spiral(2, 22, 3.2, -0.2, bolt("bottle_shard", GLASS, Vector2i(120, 150), 6.0), start + PI * 0.5)
	after(3.4, func() -> void: behavior = "chase")


## The edge of the hall erupts: a ring of pools closes in.
func _shrink_floor() -> void:
	model.boss_pose("summon", 1.6)
	var r := room_radius()
	var offset := randf() * TAU
	for ring in 2:
		var radius := r - 1.5 - ring * 4.5
		var count := int(radius * 0.9)
		for k in count:
			var at := center() + Vector3.FORWARD.rotated(Vector3.UP, offset + TAU * k / count) * radius
			hazards.circle(at, 2.6, 1.2 + ring * 0.8, Vector2i(150, 190), WINE, {spikes = true})
	after(2.2, func() -> void: glow_wave(WINE, {rings = 2, gap = 0.4}))


func _dash_ring() -> void:
	var target := nearest_player()
	if target == null: return
	var to := target.global_position - global_position
	to.y = 0.0
	hazards.marker(target.global_position, 3.0, 0.8, WINE)
	model.boss_pose("charge_windup", 0.8)
	after(0.8, func() -> void:
		model.boss_pose("charge", 0.6)
		start_charge(to.normalized(), maxf(2.0, to.length() - 1.5), 20.0, Vector2i(160, 190), func() -> void:
			model.boss_pose("slam_release", 0.5)
			fire_ring(shot_origin(), 24, bolt("black_rose", WINE, Vector2i(140, 170), 6.0), randf() * TAU)
			after(0.3, func() -> void: fire_ring(shot_origin(), 24, bolt("goblet_spin", SILVER, Vector2i(120, 150), 5.0), randf() * TAU))))


func _reset_hook() -> void:
	super._reset_hook()
	_drinking = false
	despawn_support()
