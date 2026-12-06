extends Boss
## Morgrave (about 6.5/10) in the throne hall of the Hollow Castle (CastleMap):
## a 48 x 41 m floor, his throne on the dais to the north, and four arrow banks
## on each side wall (CastleDressing draws them) that his volleys fly from.
##
## Iron Court (100-70%): his greatsword (a marked lane, then a cleaving shard),
##   a fan of iron, the crown ring (gaps marked), a rush down a marked lane;
##   two arrow banks volley across the hall every few seconds.
## Spellblade (70-40%): turning violet spells and a spiral join in, the banks
##   fire from both walls, and dark sigils open under the players.
## Iron Barrage (at 40%): he sits his throne, untouchable, and every bank on
##   one wall fires at once, six times, alternating walls: only the band left
##   unmarked is safe, and it narrows each wave.
## Last Coronation (40-0%): faster, three banks at a time, and from 15% the
##   sigils come with every cycle.
##
## Every volley is telegraphed: the bank's lane lights across the floor (with a
## charge at the wall) for a full second before the bolts leave the wall.

const IRON := Color("8e939f")
const MAGIC := Color("c9a4ff")
const WARNING := Color("ff302d")
const SHOT_CAP := 192
var _ring_angle := 0.0
var _volley_timer := 3.0
var _volley_side := 1.0
var _expiry: Array[float] = []
var _clock := 0.0
var _barrage := false
var _barrage_done := false
var _barrage_step := 0
var _returning := false
var _return_time := 0.0
var _seated := false
var _sigil_timer := 8.0


func _init() -> void:
	holds_middle = true  # fights from the middle of the hall, sidestepping


## The king is already present in the cinematic; never pop in or reset its intro.
func _play_spawn() -> void:
	state = State.IDLE


func _phase_started(index: int) -> void:
	immune = false
	status_text = ""
	face_override = Vector3.ZERO
	behavior = "chase"
	move_speed = 2.6 + index * 0.3
	charge_arena_radius = 19.0
	_volley_timer = 2.5
	match index:
		0: set_cycle(9.0, [[0.4, _sword], [2.6, _iron_fan], [4.6, _ring], [6.6, _rush]])
		1:
			# Hold the threshold so a heavy hit can't skip the barrage.
			hp_floor = ceili(max_hp * 0.41)  # the barrage starts here, before the 40% threshold
			set_cycle(9.5, [[0.3, _magic], [2.0, _sword], [3.8, _ring], [5.4, _sigils], [7.2, _spiral]])
		2: set_cycle(8.0, [[0.3, _sword], [1.8, _magic], [3.2, _ring], [4.4, _spiral], [6.2, _rush]])


func _threshold_reached(next: int) -> void:
	if resting: return
	director.bullets.clear_owner(encounter_id)
	_expiry.clear()
	begin_rest(func() -> void: _enter_phase(next), "Morgrave raises his crown" if next == 1 else "The king draws breath")


func _combat(delta: float) -> void:
	if resting: return
	_clock += delta
	if phase == 1 and not _barrage_done and not _barrage and hp <= hp_floor:
		_begin_barrage()
	if _returning:
		_walk_home(delta)
		return
	if _barrage: return
	_volley_timer -= delta
	if _volley_timer <= 0.0:
		_volley_timer = [6.0, 5.0, 4.2][clampi(phase, 0, 2)]
		var banks := 3 if phase >= 2 else 2
		_volley(_volley_side, banks)
		if phase >= 1: _volley_side = -_volley_side
		else: _volley_side = -_volley_side if randf() < 0.5 else _volley_side
	if phase >= 2 and hp < max_hp * 0.15:
		_sigil_timer -= delta
		if _sigil_timer <= 0.0:
			_sigil_timer = 8.0
			_sigils()


# --- The arrow banks ----------------------------------------------------------------------

## `count` banks on one wall: each lights its lane across the floor, then fires.
func _volley(side: float, count: int) -> void:
	var rows: Array = CastleMap.TURRET_Z.duplicate()
	rows.shuffle()
	for k in mini(count, rows.size()):
		var z: float = rows[k]
		_bank_warning(z, side, 1.2)
		after(1.2, func() -> void: _bank_fire([z - 0.7, z, z + 0.7], side, Vector2i(70, 90), 24.0))


func _bank_warning(z: float, side: float, warn: float) -> void:
	var width := CastleMap.HALL_WALL_X * 2.0
	var dir := Vector3.LEFT if side > 0 else Vector3.RIGHT
	hazards.lane(Vector3(0, 0, z), dir, width, 2.4, warn, 0.0, Vector2i.ZERO, 0.0, IRON,
		{charge_fx = "blank", fx = "dark"})


func _bank_fire(lanes: Array, side: float, damage: Vector2i, speed: float, waves := 2) -> void:
	if state != State.ACTIVE: return
	var attack := shot("needle", IRON, damage, speed, 0.2, CastleMap.HALL_WALL_X * 2.0 + 1.0,
		{voxel_model = "boss_projectiles/iron_bolt", authored_projectile = true, pixel_projectile = false, projectile_glow = 0.2})
	var dir := Vector3.LEFT if side > 0 else Vector3.RIGHT
	var x := side * (CastleMap.HALL_WALL_X - 0.6)
	for w in waves:
		after(w * 0.16, func() -> void:
			_expiry = _expiry.filter(func(t: float) -> bool: return t > _clock)
			for z: float in lanes:
				if _expiry.size() >= SHOT_CAP: return
				shoot(Vector3(x, 1.0, z), dir, attack)
				_expiry.append(_clock + CastleMap.HALL_WALL_X * 2.0 / speed + 0.2))


# --- The Iron Barrage ---------------------------------------------------------------------

func _begin_barrage() -> void:
	_barrage = true
	_barrage_step = 0
	_returning = true
	_return_time = 0.0
	immune = true
	status_text = "Morgrave returns to his throne"
	_scheduled.clear()
	_charge = {}
	hazards.clear()
	director.bullets.clear_owner(encounter_id)
	_expiry.clear()
	set_cycle(0.0, [])


func _walk_home(delta: float) -> void:
	_return_time += delta
	var throne: Vector3 = director.world.to_global(CastleMap.THRONE_SEAT)
	steer_to(throne, 6.0)
	if Vector2(global_position.x - throne.x, global_position.z - throne.z).length() < 8.0 or _return_time > 3.5:
		global_position = throne
		velocity = Vector3.ZERO
		_returning = false
		_seated = true
		behavior = "stationary"
		scripted_move = Vector3.ZERO
		face_override = Vector3.BACK
		_facing = PI
		model.rotation.y = PI
		model.boss_pose("sit", 120.0)
		status_text = "Iron Barrage - stand in the band the banks leave dark"
		after(1.0, _barrage_wave)


func _barrage_wave() -> void:
	if _barrage_step >= 6:
		_end_barrage()
		return
	var hall := CastleMap.HALL
	var safe: float = [16.0, 13.0, 11.0, 9.0, 8.0, 7.0][_barrage_step]
	var lo := hall.position.y + 1.0
	var hi := hall.end.y - 1.0
	var start := randf_range(lo, hi - safe)
	var side := 1.0 if _barrage_step % 2 == 0 else -1.0
	var warn := maxf(0.9, 1.6 - _barrage_step * 0.12)
	# The danger: the floor either side of the safe band, flashing red.
	for band: Vector2 in [Vector2(lo - 0.5, start), Vector2(start + safe, hi + 0.5)]:
		if band.y - band.x < 0.5: continue
		hazards.lane(Vector3(0, 0, (band.x + band.y) * 0.5), Vector3.RIGHT, CastleMap.HALL_WALL_X * 2.0, band.y - band.x,
			warn, 0.9, Vector2i.ZERO, 0.0, WARNING, {warning_fill = true})
	var rows: Array = []
	var z := lo
	while z <= hi:
		if z < start - 0.3 or z > start + safe + 0.3: rows.append(z)
		z += 0.9
	after(warn, func() -> void: _bank_fire(rows, side, Vector2i(140, 180), 30.0, 2))
	_barrage_step += 1
	after(warn + 1.9, _barrage_wave)


func _end_barrage() -> void:
	_seated = false
	hazards.clear()
	model.boss_pose("rise", 1.0)
	status_text = "Morgrave takes up his blade"
	after(1.0, func() -> void:
		_barrage = false
		_barrage_done = true
		immune = false
		hp_floor = 0
		status_text = ""
		face_override = Vector3.ZERO
		behavior = "chase"
		_volley_timer = 2.0
		set_cycle(9.5, [[0.3, _magic], [2.0, _sword], [3.8, _ring], [5.4, _sigils], [7.2, _spiral]]))


# --- His own attacks ----------------------------------------------------------------------

func _iron_fan() -> void:
	model.boss_pose("cast", 0.65)
	var origin := shot_origin()
	var direction := aim_dir()
	after(0.65, func() -> void:
		fire_fan(origin, direction, 7 if phase == 2 else 5, 13.0, _metal(Vector2i(60, 80), 13.0)))


func _sword() -> void:
	model.boss_pose("cleave_windup", 0.9)
	var direction := aim_dir()
	var origin := shot_origin() + direction * 1.8
	behavior = "stationary"
	face_override = direction
	hazards.lane(origin + direction * 12.0, direction, 24.0, 5.6, 0.9, 0.0, Vector2i.ZERO, 0.0, IRON, {charge_fx = "dark"})
	after(0.9, func() -> void:
		model.boss_pose("cleave_release", 0.5)
		var shard := _metal(Vector2i(100, 130), 11.0)
		shard.voxel_model = "boss_projectiles/iron_cleave"
		shard.half_extents = Vector3(2.8, 0.24, 0.7)
		shard.radius = 2.8
		shard.size = 1.0
		shard.effects = [{id = "attack", amount = -8, duration = 2.5}]
		shard.effect_source = "Morgrave dread cleave"
		shoot(origin, direction, shard)
		behavior = "chase"
		face_override = Vector3.ZERO)


func _magic() -> void:
	model.boss_pose("cast", 0.7)
	for sense in [-1.0, 1.0]:
		fire_fan(shot_origin(), aim_dir().rotated(Vector3.UP, sense * 0.25), 4, 17.0,
			shot("orb", MAGIC, Vector2i(55, 75), 9.0, 0.18, 34.0,
			{magic = true, turn = sense * 0.28, voxel_model = "boss_projectiles/king_spell", authored_projectile = true, pixel_projectile = true}))


func _ring() -> void:
	_ring_angle += 0.43
	GameAudio.emit_from("boss_riser", self, {source_id = encounter_id, cooldown = 0.5, max_distance = 64.0, align_end = .8})
	mark_ring_gaps(_ring_angle, 40.0, 0.8, MAGIC)
	after(0.8, func() -> void:
		fire_ring(shot_origin(), 26 if phase == 2 else 22,
			shot("orb", MAGIC, Vector2i(55, 75), 8.0, 0.2, 36.0,
			{magic = true, voxel_model = "boss_projectiles/king_spell", authored_projectile = true, pixel_projectile = true}), _ring_angle, 40.0))


## Dark sigils open under each player, then burst.
func _sigils() -> void:
	model.boss_pose("cast", 1.0)
	pulse_glow(1.2, 0.8)
	for p in players():
		hazards.circle(p.global_position, 3.0, 1.3, Vector2i(85, 110), MAGIC, {fx = "dark", magic = true})


func _spiral() -> void:
	model.boss_pose("cast", 1.6)
	pulse_glow(1.2, 0.7)
	var origin := shot_origin()
	var angle := _ring_angle
	for step in 8:
		var offset := angle + step * 0.24
		after(0.7 + step * 0.12, func() -> void:
			for arm in 4:
				shoot(origin, Vector3.FORWARD.rotated(Vector3.UP, offset + arm * TAU / 4.0), _metal(Vector2i(55, 75), 10.0)))
	_ring_angle += 0.6


func _rush() -> void:
	var direction := aim_dir()
	var origin := global_position
	behavior = "stationary"
	face_override = direction
	model.boss_pose("cleave_windup", 1.0)
	hazards.lane(origin + direction * 8.0, direction, 16.0, 4.4, 1.0, 0.0, Vector2i.ZERO, 0.0, IRON, {charge_fx = "dark"})
	after(1.0, func() -> void:
		model.boss_pose("cleave_release", 0.8)
		start_charge(direction, 16.0, 14.0, Vector2i(105, 140), func() -> void:
			behavior = "chase"
			face_override = Vector3.ZERO))


func _metal(damage: Vector2i, speed: float) -> Dictionary:
	return shot("needle", IRON, damage, speed, 0.2, 36.0,
		{voxel_model = "boss_projectiles/iron_bolt", authored_projectile = true, pixel_projectile = true, projectile_glow = 0.15})


func _death_started() -> void:
	_seated = false
	face_override = Vector3.ZERO
	model.boss_pose("kneel", boss_def.death_time + 1.0)


func _dying_update(_k: float) -> void:
	model.scale = Vector3.ONE * def.model_scale


func _reset_hook() -> void:
	_returning = false
	_seated = false
	_barrage = false
	_barrage_done = false
	_barrage_step = 0
	_clock = 0.0
	_expiry.clear()
	_volley_timer = 3.0
	model.boss_pose("idle", 0.1)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not mirror and _seated:
		face_override = Vector3.BACK
		_facing = PI
		model.rotation.y = PI
		if model._boss_pose_left < 2.0: model.boss_pose("sit", 120.0)


func net_visuals() -> Array:
	return [_seated]


func mirror_visuals(extra: Array) -> void:
	if extra.is_empty(): return
	var seated := bool(extra[0])
	if seated:
		model.rotation.y = PI
		if not _seated or model._boss_pose_name != "sit" or model._boss_pose_left < 2.0:
			model.boss_pose("sit", 120.0)
	elif _seated:
		model.boss_pose("rise", 1.0)
	_seated = seated
