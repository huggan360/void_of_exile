extends EndgameBoss
## Morgrave's guardians in the Guardians' Court (CastleEncounter), always two
## at once, each with its own bar (the HUD shows a pair side by side).
##
## Oathsworn Knights (castle_knight): iron and discipline, each keeps to its
## own post. Shield Bash (a lane, then a charge down it), Oath Fan (a fan of
## iron bolts), Oath Ring (a ring with two marked gaps), Quake (a circle round
## itself: step out). When one knight falls, the other swears vengeance:
## faster and every attack doubled up.
##
## Ashen Champions (castle_champion): fire and weight, they stride out of the
## alcoves. Hammerfall (a burning circle under every player), Flame Wheel (a
## spiral), Leap (a marked landing, then a blast where it lands) and Cross of
## Ash (four lanes through itself, + then x).
##
## Every attack shows its warning first; none follow a player after that.

const IRON := Color("aeb3c0")
const STEEL := Color("dfe6f2")
const FIRE := Color("ff7a2a")
const EMBER := Color("ffb347")

var _knight := true
var _tempo := 1.0
var _avenging := false
var _ring := 0.0
var _cross := false


func _ready() -> void:
	super._ready()
	_knight = def.id == "castle_knight"
	glow_color = STEEL if _knight else FIRE


## Never woken by a stray shot or the pack: CastleEncounter starts the fight
## when they have risen (no boss intro).
func activate() -> void:
	pass


func _phase_started(index: int) -> void:
	behavior = "chase"
	move_speed = (2.5 if _knight else 2.2) * _tempo
	charge_arena_radius = 22.0
	if index == 1 and not _avenging:
		taunt("\"For the King!\"" if _knight else "\"Burn with me!\"", 2.2)
		_tempo = maxf(_tempo, 1.15)
	_set_kit()


func _set_kit() -> void:
	var t := 1.0 / _tempo
	if _knight:
		set_cycle(8.0 * t, [[0.3 * t, _bash], [2.5 * t, _fan], [4.2 * t, _oath_ring], [6.0 * t, _quake]])
	else:
		set_cycle(9.0 * t, [[0.4 * t, _hammerfall], [2.8 * t, _wheel], [5.0 * t, _leap], [7.0 * t, _cross_of_ash]])


## The other guardian fell: this one fights harder (CastleEncounter calls it).
func partner_fell() -> void:
	if _avenging or state != State.ACTIVE: return
	_avenging = true
	_tempo = 1.35
	move_speed *= 1.2
	taunt("\"You will pay for my brother!\"" if _knight else "\"Then I burn for two!\"", 2.6)
	pulse_glow(1.6, 1.0)
	_set_kit()


func _threshold_reached(next: int) -> void:
	_enter_phase(next)


# --- The knights ----------------------------------------------------------------------

func _bash() -> void:
	var dir := aim_dir()
	behavior = "stationary"
	face_override = dir
	model.boss_pose("charge_windup", 0.9 * _tempo_time())
	hazards.lane(global_position + dir * 8.0, dir, 16.0, 3.2, 0.9 * _tempo_time(), 0.0, Vector2i.ZERO, 0.0, STEEL, {charge_fx = "blank"})
	after(0.9 * _tempo_time(), func() -> void:
		model.boss_pose("cleave_release", 0.6)
		start_charge(dir, 16.0, 15.0, Vector2i(85, 115), func() -> void:
			behavior = "chase"
			face_override = Vector3.ZERO))


func _fan() -> void:
	model.boss_pose("windup", 0.5)
	var origin := shot_origin()
	var dir := aim_dir()
	after(0.5, func() -> void:
		model.boss_pose("release", 0.3)
		fire_fan(origin, dir, 5, 11.0, _iron(Vector2i(55, 75), 12.0))
		if _avenging: after(0.35, func() -> void: fire_fan(origin, dir, 4, 11.0, _iron(Vector2i(55, 75), 10.0))))


func _oath_ring() -> void:
	_ring += 0.6
	mark_ring_gaps(_ring, 50.0, 0.9, STEEL)
	model.boss_pose("cast", 0.9)
	after(0.9, func() -> void: fire_ring(shot_origin(), 22, _iron(Vector2i(50, 70), 9.0), _ring, 50.0))


func _quake() -> void:
	model.boss_pose("slam_windup", 1.0)
	hazards.circle(global_position, 5.5, 1.0 * _tempo_time(), Vector2i(95, 125), IRON, {spikes = true})
	after(1.0 * _tempo_time(), func() -> void: model.boss_pose("slam_release", 0.6))
	if _avenging:
		var p := nearest_player()
		if p: hazards.circle(p.global_position, 3.5, 1.3, Vector2i(80, 100), IRON)


func _iron(damage: Vector2i, speed: float) -> Dictionary:
	return shot("needle", IRON, damage, speed, 0.2, 30.0,
		{voxel_model = "boss_projectiles/iron_bolt", authored_projectile = true, pixel_projectile = true, projectile_glow = 0.2})


# --- The champions ----------------------------------------------------------------------

func _hammerfall() -> void:
	model.boss_pose("slam_windup", 1.2)
	var opts := {fx = "explosion"}
	if _avenging: opts.patch = {time = 2.5, tick = 0.6, damage = Vector2i(20, 28)}
	for p in players():
		hazards.circle(p.global_position, 3.2, 1.2 * _tempo_time(), Vector2i(100, 135), FIRE, opts)
	after(1.2 * _tempo_time(), func() -> void: model.boss_pose("slam_release", 0.6))


func _wheel() -> void:
	model.boss_pose("spin", 1.6)
	var start := randf() * TAU
	spiral(5 if _avenging else 4, 10, 1.6, 0.22 * (1.0 if randf() < 0.5 else -1.0), _flame(Vector2i(55, 75), 9.0), start)


func _leap() -> void:
	var p := nearest_player()
	if p == null: return
	var land := clear_point(in_arena(p.global_position, 20.0), 1.0)
	model.boss_pose("charge_windup", 1.1)
	behavior = "stationary"
	hazards.circle(land, 4.5, 1.1 * _tempo_time(), Vector2i(115, 150), FIRE, {fx = "explosion", spikes = true})
	after(0.95 * _tempo_time(), func() -> void:
		global_position = Vector3(land.x, global_position.y, land.z)
		model.boss_pose("slam_release", 0.7)
		after(0.3, func() -> void:
			behavior = "chase"
			for k in 8: shoot(shot_origin(), Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 8.0 + 0.2), _flame(Vector2i(50, 65), 8.0))))


func _cross_of_ash() -> void:
	_cross = not _cross
	model.boss_pose("cast", 1.0)
	var origin := global_position
	for k in 4:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, k * PI * 0.5 + (PI * 0.25 if _cross else 0.0))
		hazards.lane(origin + dir * 11.0, dir, 22.0, 2.6, 1.0 * _tempo_time(), 0.35, Vector2i(85, 110), 0.5, FIRE, {fx = "explosion"})


func _flame(damage: Vector2i, speed: float) -> Dictionary:
	return shot("orb", FIRE, damage, speed, 0.24, 30.0,
		{magic = true, voxel_model = "boss_projectiles/fire_orb", authored_projectile = true, pixel_projectile = true, projectile_glow = 0.9})


func _tempo_time() -> float:
	return clampf(1.0 / _tempo, 0.75, 1.0)


func _death_started() -> void:
	model.boss_pose("kneel", boss_def.death_time + 1.0)


func _reset_hook() -> void:
	_avenging = false
	_tempo = 1.0
	model.boss_pose("idle", 0.1)
