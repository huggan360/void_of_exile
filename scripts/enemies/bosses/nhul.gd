extends EndgameBoss
## Nhul (9.5/10), the void beneath the Lost Vaults (docs/ENDGAME.md section 8;
## a Lost Halls homage, our own fight).
##   Waking     void tendrils that curl, marble lances, a halo of shards that
##              orbits it and flies out.
##   Waking more  void eyes open round the hall (it can't be hurt while three
##              stand), cracks of void run across the floor.
##   Unbound    everything at once: double tendril spirals, cracks, lances, and
##              the choir's silencing notes.
const VOID := Color("8a4aff")
const DEEP := Color("4a1a8a")
const MARBLE := Color("ffffff")
var _eyes_up := false


func _ready() -> void:
	super._ready()
	glow_color = VOID
	glow_alt = MARBLE


func _phase_started(index: int) -> void:
	_eyes_up = false
	immune = false
	behavior = "stationary" if index == 1 else "chase"
	move_speed = 2.0 + index * 0.4
	match index:
		0:
			taunt("Something vast stirs under the marble", 3.0)
			set_cycle(12.0, [[0.6, _tendrils], [3.4, _shard_halo], [6.4, _lances], [9.0, _tendrils]])
		1:
			taunt("Eyes open in the void", 3.0)
			_open_eyes()
			set_cycle(10.0, [[0.6, _void_cracks], [3.6, _tendrils], [6.4, _choir], [8.4, _void_cracks]])
		2:
			taunt("THE VAULTS WERE NEVER LOCKED. THEY WERE A LID.", 4.0)
			GlowRipples.flood(self, -0.7, 3.0)
			set_cycle(10.0, [[0.4, _double_spiral], [3.2, _void_cracks], [5.0, _lances], [6.6, _shard_halo], [8.6, _choir]])


func _rest_line(next: int) -> String:
	return "The void opens its eyes" if next == 1 else "Nhul is unbound"


func _combat(_delta: float) -> void:
	if _eyes_up and not resting:
		var left := support("eyes").size()
		immune = left >= 3
		if left == 0:
			_eyes_up = false
			immune = false
			behavior = "chase"
			status_text = ""


func _open_eyes() -> void:
	_eyes_up = true
	status_text = "The void eyes shield it - close them"
	for k in 3:
		var eye := spawn_support("void_eye", ring_point(TAU * k / 3.0, room_radius() - 4.0), "eyes", true, true)
		if eye: arm_summon(eye, k * 0.3)


func _tendrils() -> void:
	model.boss_pose("cast", 0.8)
	var dir := aim_dir()
	after(0.7, func() -> void:
		for sense: float in [-1.0, 1.0]:
			fire_fan(shot_origin(), dir.rotated(Vector3.UP, sense * 0.5), 5, 9.0,
				bolt("void_tendril", VOID, Vector2i(120, 150), 7.0, {turn = -sense * 0.55, magic = true})))


func _lances() -> void:
	model.boss_pose("cleave_windup", 0.7)
	var dir := aim_dir()
	after(0.7, func() -> void:
		model.boss_pose("cleave_release", 0.4)
		fire_fan(shot_origin(), dir, 7, 8.0, bolt("marble_lance", MARBLE, Vector2i(140, 175), 12.0, {pierce_players = true})))


## A halo of marble shards orbits it, then flies out.
func _shard_halo() -> void:
	model.boss_pose("channel", 2.6)
	fire_orbit(global_position, 4.5, 12, 6.0, 1.2, -1.0, bolt("marble_shard", MARBLE, Vector2i(115, 145), 6.0))
	after(2.0, func() -> void: fire_ring(shot_origin(), 22, bolt("void_orb", VOID, Vector2i(125, 155), 6.0, {magic = true}), randf() * TAU))


## Cracks of void split the floor in a star from it.
func _void_cracks() -> void:
	model.boss_pose("slam_windup", 1.2)
	var start := randf() * TAU
	var r := room_radius()
	for k in 6:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, start + TAU * k / 6.0)
		hazards.lane(global_position + dir * r * 0.5, dir, r, 1.8, 1.2, 1.2, Vector2i(150, 185), 0.5, DEEP, {height = 0.6})
	after(1.2, func() -> void:
		model.boss_pose("slam_release", 0.5)
		glow_wave(VOID, {speed = 14.0}))


## The choir's notes: a sweeping arc that silences.
func _choir() -> void:
	model.boss_pose("summon", 1.2)
	var dir := aim_dir()
	for k in 9:
		after(k * 0.08, func() -> void:
			shoot(shot_origin(), dir.rotated(Vector3.UP, deg_to_rad(-48.0 + k * 12.0)),
				bolt("choir_note", MARBLE, Vector2i(110, 140), 8.0, {effects = [{id = "quiet", duration = 1.5}], effect_source = "The void choir"})))


func _double_spiral() -> void:
	model.boss_pose("channel", 3.0)
	var start := randf() * TAU
	spiral(3, 24, 2.8, 0.2, bolt("void_tendril", VOID, Vector2i(125, 155), 5.5, {magic = true}), start)
	spiral(3, 24, 2.8, -0.2, bolt("marble_shard", MARBLE, Vector2i(115, 145), 5.0), start + PI / 3.0)


func _reset_hook() -> void:
	super._reset_hook()
	_eyes_up = false
	despawn_support()
