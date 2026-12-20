extends Boss
## The Forgotten's three bosses (ForgottenEnemies): black, with dark magic that has white in
## it. They share these patterns in their own measure:
##   Grief          slow rings of ink and wisps that drift, mourners called in the second stage
##   The Mire King  heavy aimed spreads, mud pools on the ground, charges in the last stage
##   The Unwept     the hardest: everything faster and denser, spiralling quills, eclipse orbs
const INK := Color("101014")
const PALE := Color("e8ecf2")
var _spin := 0.0


func _phase_started(index: int) -> void:
	behavior = "stationary"
	charge_arena_radius = 12.0
	match boss_def.id:
		"forgotten_mire":
			match index:
				0: set_cycle(10.0, [[0.4, _spread], [3.0, _mud], [6.0, _spread], [8.2, _ring]])
				1: set_cycle(11.0, [[0.4, _spread], [2.6, _mud], [5.0, _ring], [7.5, _spread], [9.2, _mud]])
				_: set_cycle(12.0, [[0.4, _charge], [3.4, _spread], [5.6, _mud], [7.6, _charge], [10.0, _ring]])
		"forgotten_unwept":
			match index:
				0: set_cycle(9.0, [[0.3, _quills], [2.6, _eclipse], [5.0, _quills], [7.2, _ring]])
				1:
					_mourners(2)
					set_cycle(9.5, [[0.3, _quills], [2.2, _eclipse], [4.2, _ring], [6.2, _quills], [8.0, _eclipse]])
				_: set_cycle(10.0, [[0.3, _quills], [1.8, _eclipse], [3.4, _ring], [5.0, _quills], [6.6, _mud], [8.2, _eclipse]])
		_:  # Grief
			match index:
				0: set_cycle(11.0, [[0.5, _ring], [3.5, _wisps], [7.0, _ring], [9.0, _spread]])
				1:
					_mourners(2)
					set_cycle(12.0, [[0.5, _ring], [3.0, _wisps], [6.0, _spread], [9.0, _wisps]])
				_: set_cycle(12.0, [[0.5, _wisps], [2.5, _ring], [5.0, _eclipse], [8.0, _wisps], [10.0, _ring]])


func _threshold_reached(next: int) -> void:
	if not resting: begin_rest(func() -> void: _enter_phase(next), "%s gathers the grey" % boss_def.enemy_name)


func _hard() -> float:
	return 1.25 if boss_def.id == "forgotten_unwept" else 1.0


func _dark(model_id: String, damage: Vector2i, speed: float, extra := {}) -> Dictionary:
	var shot := Boss.shot("orb", INK, Vector2i(int(damage.x * _hard()), int(damage.y * _hard())), speed, 0.24, 18.0,
		{voxel_model = "boss_projectiles/" + model_id, authored_projectile = true, pixel_projectile = true, size = 0.95, magic = true})
	shot.merge(extra, true)
	return shot


## A ring of ink, turning a little each time.
func _ring() -> void:
	model.boss_pose("cast", 1.0)
	pulse_glow(1.2, 0.6)
	_spin += TAU / 30.0
	var spin := _spin
	var count := int(16 * _hard())
	after(0.7, func() -> void:
		for i in count:
			shoot(shot_origin(), Vector3.FORWARD.rotated(Vector3.UP, spin + TAU * i / count), _dark("abyss_ink", Vector2i(70, 90), 5.0)))


## Slow white wisps that drift toward whoever is nearest.
func _wisps() -> void:
	model.boss_pose("summon", 1.2)
	var dir := aim_dir()
	after(0.8, func() -> void:
		fire_fan(shot_origin(), dir, int(7 * _hard()), 14.0, _dark("ghost_wisp", Vector2i(60, 80), 4.0, {color = PALE, turn = 0.25, range = 22.0})))


## A heavy aimed spread.
func _spread() -> void:
	model.boss_pose("throw", 1.0)
	var dir := aim_dir()
	face_override = dir
	after(0.75, func() -> void:
		fire_fan(shot_origin(), dir, 5, 12.0, _dark("black_quill", Vector2i(85, 110), 7.0))
		face_override = Vector3.ZERO)


## Spiralling quills (the Unwept).
func _quills() -> void:
	model.boss_pose("cast", 1.4)
	for k in 6:
		after(0.4 + k * 0.16, func() -> void:
			_spin += 0.42
			for i in 4:
				shoot(shot_origin(), Vector3.FORWARD.rotated(Vector3.UP, _spin + TAU * i / 4.0), _dark("black_quill", Vector2i(70, 95), 6.5)))


## Big eclipse orbs that burst into a ripple where they land.
func _eclipse() -> void:
	model.boss_pose("pound", 1.2)
	for at: Vector3 in targets(3):
		hazards.circle(at, 2.6, 1.3, Vector2i(int(80 * _hard()), int(100 * _hard())), PALE)
	after(1.3, func() -> void:
		cast_ripple(global_position, {radius = 11.0, speed = 5.0, damage_min = int(60 * _hard()), damage_max = int(80 * _hard()), knockback = 0.2}, INK, players(), []))


## Mud pools under the players (the Mire King).
func _mud() -> void:
	model.boss_pose("pound", 1.2)
	for at: Vector3 in targets(4):
		hazards.circle(at, 3.0, 1.2, Vector2i(int(70 * _hard()), int(90 * _hard())), Color("4a3a2a"))


func _charge() -> void:
	var direction := aim_dir()
	var end := in_arena(global_position + direction * 12.0, 11.0)
	var distance := global_position.distance_to(end)
	if distance < 1.0: return
	direction = (end - global_position).normalized()
	face_override = direction
	model.boss_pose("charge_windup", 1.2)
	hazards.lane(global_position + direction * distance * 0.5, direction, distance, 2.8, 1.2, 0.0, Vector2i.ZERO, 0.0, PALE)
	after(1.2, func() -> void:
		model.boss_pose("charge", 1.4)
		start_charge(direction, distance, 7.5, Vector2i(90, 120), func() -> void:
			face_override = Vector3.ZERO
			model.boss_pose("idle", 0.5)))


func _mourners(count: int) -> void:
	status_text = "The grey mourners come"
	for i in count:
		var side := -1.0 if i % 2 == 0 else 1.0
		var helper := spawn_support("forgotten_wraith", encounter_center + Vector3(side * 7, 0, 3), "mourners", true)
		if helper: arm_summon(helper)
	after(2.0, func() -> void: status_text = "")


func _reset_hook() -> void:
	_spin = 0.0
	despawn_support("mourners")
	model.boss_pose("idle", 0.1)


## The players' positions, at most `count`.
func targets(count := 4) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for player in players():
		if out.size() >= count: break
		out.append(player.global_position)
	return out
