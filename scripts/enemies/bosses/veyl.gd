extends EndgameBoss
## Veyl (10/10), the one who offered, in the Heart of the Hollow Heart
## (docs/ENDGAME.md; our answer to RotMG's Oryx the Mad God 3).
##
## Three Heart-Spires stand round the Heart. All three up: he can't be hurt;
## two: armoured; one: as he is; none: his armour breaks. They rise again
## when he ascends (the Celestial).
##
## Every attack opens with a taunt on the bar and a telegraph, then leads into
## one of three follow-ups by how the party stands: crowding him, keeping far
## off, or spread round the Heart (FOLLOW). Strike hard in an attack's opening
## (STAGGER_SHARE of his health in STAGGER_WINDOW seconds) and he staggers: he
## kneels and takes double damage. When he raises his shield (the Guard), every
## shot that hits it is counted; too many and he answers (the Counter).
##
## Stages: the court (100-60%), the Dance (60%, arms of stars turning), Exalted
## (50%, everything faster), the Celestial (40%, he rises, pillars of light fall,
## the spires return; from then on he leaps to someone before each attack and
## lightning strikes), the Heavens (20%, walls of light between lightning) and
## the end (5%: he stands in the middle while beams sweep the floor).
const GOLD := Color("ffd060")
const WHITE := Color("f4fbff")
const CRIMSON := Color("e0203a")
const SKY := Color("9ad8ff")
const STARS := {red = Color("ff4a5a"), blue = Color("5ab0ff"), green = Color("5aff8a"), grey = Color("c8c8d0"), violet = Color("b070ff")}
const SPIRE_RADIUS := 15.0
const STAGGER_WINDOW := 1.4
const STAGGER_SHARE := 0.025
const COUNTER_AFTER := 10

const TAUNTS := {
	splendor = "THE GROUND QUAKES FROM MY SPLENDOR!",
	cosmos = "THE COSMOS SHALL RAIN MY WRATH UPON YOU!",
	inner_turn = "THERE IS NOWHERE TO HIDE!",
	slashes = "EVERY SLASH CUTS THROUGH YOUR PITIFUL GUARD!",
	fury = "MELT BEFORE MY FURY!",
	shield_bash = "MY SHIELD IS ENOUGH TO BREAK YOU!",
	gaze = "GAZE UPON WHAT YOU GAVE AWAY!",
	control = "YOU CANNOT ESCAPE MY CONTROL!",
	nowhere = "THERE IS NOWHERE TO RUN!",
	guard = "STRIKE ME, IF YOU DARE.",
}
## attack -> {close, far, spread} next attack ("even" picks any of them).
const FOLLOW := {
	splendor = {close = "slashes", far = "cosmos", spread = "inner_turn"},
	cosmos = {close = "fury", far = "gaze", spread = "splendor"},
	inner_turn = {close = "shield_bash", far = "cosmos", spread = "control"},
	slashes = {close = "guard", far = "nowhere", spread = "fury"},
	fury = {close = "slashes", far = "control", spread = "gaze"},
	shield_bash = {close = "fury", far = "splendor", spread = "slashes"},
	gaze = {close = "slashes", far = "guard", spread = "cosmos"},
	control = {close = "guard", far = "inner_turn", spread = "splendor"},
	nowhere = {close = "fury", far = "cosmos", spread = "shield_bash"},
	guard = {close = "inner_turn", far = "gaze", spread = "splendor"},
}

var _next := "splendor"
var _attack := ""
var _wait := 4.0  # seconds to the next attack
var _tempo := 1.0  # Exalted: everything faster
var _opening := 0.0  # seconds of the current attack's opening (stagger window)
var _opening_damage := 0
var _guarding := false
var _guard_hits := 0
var _base_defense := 34
var _ascended := false  # after the Celestial: he leaps before each attack
var _lightning := 0.0
var _lightning_count := 0
var _special := false  # a stage's set piece is running (no ordinary attacks)


func _ready() -> void:
	super._ready()
	glow_color = GOLD
	glow_alt = CRIMSON


func _threshold_reached(next: int) -> void:
	# Only the milestones rest; the court's stages flow straight on.
	if next in [4, 5, 6, 8, 9]:
		if not resting: begin_rest(func() -> void: _enter_phase(next), _rest_line(next))
	else:
		_enter_phase(next)


func _rest_line(next: int) -> String:
	match next:
		4: return "Veyl lowers his blade. The Heart begins to turn."
		5: return "Veyl is EXALTED"
		6: return "Veyl ascends"
		8: return "The heavens open"
		_: return "Veyl kneels in the light"


func _phase_started(index: int) -> void:
	set_cycle(0.0, [])
	behavior = "chase"
	move_speed = 2.4
	charge_arena_radius = room_radius() + 2.0
	_base_defense = int(boss_def.phases[index].get("defense", def.defense))
	_special = false
	match index:
		0:
			_spires()
			taunt("\"You came all this way to give me the rest of it.\"", 4.0)
			_wait = 3.0
		4: _dance()
		5:
			_tempo = 1.3
			taunt("\"BEHOLD THE GLORY OF A GOD ABOVE ALL OTHERS!\"", 3.5)
			_wait = 2.0
		6: _celestial()
		8:
			taunt("\"THE HEAVENS ARE MINE TO OPEN.\"", 3.5)
			_wait = 2.0
		9: _the_end()


func _spires() -> void:
	despawn_support("spires")
	for k in 3:
		var spire := spawn_support("heart_spire", ring_point(PI + k * TAU / 3.0, SPIRE_RADIUS), "spires", true, true)
		if spire:
			arm_summon(spire, k * 0.4)
			_pips.append({enemy = spire, color = SKY})


## The spires set his armour (and stop all harm while all three stand).
func _apply_spires() -> void:
	var standing := support("spires").size()
	if resting: return
	if not _special and not _guarding: immune = standing >= 3
	defense = _base_defense + (20 if standing == 2 else 0) if standing > 0 else 0
	if standing == 0 and not buffs.has_effect("armour_broken"):
		buffs.add("armour_broken", 86400.0, 1, "spires")
	elif standing > 0:
		buffs.remove("armour_broken", "spires")


func _combat(delta: float) -> void:
	if resting: return
	_apply_spires()
	if _opening > 0.0: _opening -= delta
	if _ascended: _lightning_tick(delta)
	if _special or _guarding: return
	_wait -= delta * _tempo
	if _wait > 0.0: return
	var attack := _next
	_next = _choose_next(attack)
	_begin(attack)


func _choose_next(attack: String) -> String:
	var options: Dictionary = FOLLOW.get(attack, FOLLOW.splendor)
	var stance := party_stance()
	if stance == "even": return options.values()[randi() % options.size()]
	return str(options.get(stance, options.close))


func _begin(attack: String) -> void:
	_attack = attack
	taunt(TAUNTS.get(attack, ""), 2.6)
	_opening = STAGGER_WINDOW
	_opening_damage = 0
	if _ascended and attack != "guard":
		_leap(func() -> void: _run(attack))
		_wait = 1.2
		return
	_run(attack)


func _run(attack: String) -> void:
	var length := 6.0
	match attack:
		"splendor": length = _splendor()
		"cosmos": length = _cosmos()
		"inner_turn": length = _inner_turn()
		"slashes": length = _slashes()
		"fury": length = _fury()
		"shield_bash": length = _shield_bash()
		"gaze": length = _gaze()
		"control": length = _control()
		"nowhere": length = _nowhere()
		"guard": length = _guard()
	_wait += length + 1.2


# --- Staggers, the Guard and the Counter -----------------------------------------------

func _on_hurt(dealt: int) -> void:
	if _opening <= 0.0: return
	_opening_damage += dealt
	if _opening_damage >= max_hp * STAGGER_SHARE:
		_opening = 0.0
		_stagger()


func _stagger() -> void:
	_scheduled.clear()
	hazards.clear()
	behavior = "stationary"
	model.boss_pose("stagger", 3.0)
	status_text = "STAGGERED"
	CameraShake.shake_from(self, global_position, 0.5, boss_def.bar_radius)
	glow_wave(WHITE, {rings = 2, gap = 0.3})
	buffs.add("armour_broken", 3.0, 1, "stagger")
	_wait = 3.4
	after(3.0, func() -> void:
		status_text = ""
		behavior = "chase"
		model.boss_pose("rise", 0.6))


func _on_blocked() -> void:
	if _guarding: _guard_hits += 1


func _guard() -> float:
	_guarding = true
	_guard_hits = 0
	immune = true
	behavior = "stationary"
	model.boss_pose("channel", 4.0)
	after(4.0, func() -> void:
		_guarding = false
		immune = false
		behavior = "chase"
		model.boss_pose("rise", 0.5)
		if _guard_hits >= COUNTER_AFTER: _counter())
	return 4.0


## Too many shots into his shield: he answers everyone at once.
func _counter() -> void:
	taunt("\"YOU STRUCK MY SHIELD. NOW BEAR IT.\"", 2.5)
	for k in 3:
		after(k * 0.35, func() -> void:
			fire_ring(shot_origin(), 32, bolt("offer_lance", GOLD, Vector2i(180, 220), 7.0 + k,
				{armor_piercing = true, effects = [{id = "quiet", duration = 3.0}], effect_source = "Veyl's counter"}), k * 0.1))
	_wait += 2.0


# --- The attacks (each returns how long it takes) -----------------------------------

func _star(color: String, speed: float, extra := {}) -> Dictionary:
	var a := bolt("offer_star_" + color, STARS[color], Vector2i(150, 190), speed, {size = 1.1})
	a.merge(extra, true)
	return a


## Quake bombs fall right, left, behind and ahead of him in turn.
func _splendor() -> float:
	model.boss_pose("slam_windup", 1.2)
	var face := aim_dir()
	var order := [face.rotated(Vector3.UP, -PI * 0.5), face.rotated(Vector3.UP, PI * 0.5), -face, face]
	if phase >= 5: order.append(face.rotated(Vector3.UP, -PI * 0.5))
	for k in order.size():
		var at: Vector3 = global_position + order[k] * 9.0
		hazards.circle(at, 6.5, 1.2 + k * 0.7 / _tempo, Vector2i(160, 200), GOLD, {spikes = true})
		after(1.2 + k * 0.7 / _tempo, func() -> void:
			model.boss_pose("slam_release", 0.4)
			glow_burst(at, GOLD, {range = 10.0})
			CameraShake.shake_from(self, at, 0.35, 30.0)
			var origin := at
			origin.y = shot_origin().y
			fire_ring(origin, 12, bolt("splendor_bomb", GOLD, Vector2i(140, 175), 5.5), randf() * TAU))
	return 1.2 + order.size() * 0.7 / _tempo


## Stars of every colour fall on everyone and burst.
func _cosmos() -> float:
	model.boss_pose("summon", 2.0)
	var colors := STARS.keys()
	var waves := 3 if phase < 5 else 4
	for w in waves:
		for at in targets(8):
			var spot := at + Vector3(randf_range(-2.0, 2.0), 0, randf_range(-2.0, 2.0)) * float(w)
			var color: String = colors[(w + randi()) % colors.size()]
			hazards.circle(spot, 2.4, 1.1 + w * 0.6 / _tempo, Vector2i(150, 190), STARS[color])
			after(1.1 + w * 0.6 / _tempo, func() -> void:
				var origin := spot
				origin.y = shot_origin().y
				for i in 6: shoot(origin, Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 6.0 + w * 0.5), _star(color, 6.0)))
	return 1.4 + waves * 0.6 / _tempo


## Four lanes of light turn round him; slip between them.
func _inner_turn() -> float:
	model.boss_pose("channel", 5.0)
	behavior = "stationary"
	var start := randf() * TAU
	var sense := -1.0 if randf() < 0.5 else 1.0
	var born := Time.get_ticks_msec() / 1000.0
	var speed := 0.5 * _tempo
	for k in 4:
		var arm := k
		var axis := func() -> Array:
			var t := Time.get_ticks_msec() / 1000.0 - born
			var dir := Vector3.FORWARD.rotated(Vector3.UP, start + arm * TAU / 4.0 + sense * t * speed)
			return [global_position + dir * 2.0, dir]
		hazards.ray(axis, room_radius() + 4.0, 1.8, 1.4, 3.6, Vector2i(170, 210), 0.45, WHITE, {group = "turn"})
	after(5.0, func() -> void: behavior = "chase")
	return 5.0


## Three wide crescents of the blade, each a little later.
func _slashes() -> float:
	var count := 3 if phase < 5 else 4
	for k in count:
		after(k * 0.75 / _tempo, func() -> void:
			model.boss_pose("cleave_windup" if k % 2 == 0 else "cleave_release", 0.5)
			var dir := aim_dir()
			fire_fan(shot_origin(), dir, 7, 13.0, bolt("exalted_blade", WHITE, Vector2i(170, 210), 10.0, {size = 1.3, armor_piercing = true, range = 16.0})))
	return count * 0.75 / _tempo + 0.6


## Shotguns of red stars: two, then a breath.
func _fury() -> float:
	model.boss_pose("cast", 2.2)
	for k in 3:
		after(0.4 + k * 0.45 / _tempo, func() -> void:
			fire_fan(shot_origin(), aim_dir(), 9, 6.5, _star("red", 11.0)))
	after(1.9 / _tempo, func() -> void:
		fire_ring(shot_origin(), 16, _star("violet", 6.0, {effects = [{id = "dexterity", amount = -10, duration = 3.0}], effect_source = "Veyl's fury"}), randf() * TAU))
	return 2.6 / _tempo


## He charges behind his shield, shedding shots, and they come back.
func _shield_bash() -> float:
	var dir := aim_dir()
	model.boss_pose("charge_windup", 0.9)
	hazards.lane(global_position + dir * 10.0, dir, 20.0, 3.6, 0.9, 0.0, Vector2i.ZERO, 0.0, CRIMSON)
	after(0.9, func() -> void:
		model.boss_pose("charge", 1.0)
		for k in 4:
			after(k * 0.22, func() -> void:
				for s: float in [-1.0, 1.0]: shoot(shot_origin(), dir.rotated(Vector3.UP, s * PI * 0.5), _star("grey", 7.0, {returns = 0.6, range = 16.0})))
		start_charge(dir, 20.0, 19.0, Vector2i(180, 220), func() -> void:
			model.boss_pose("charge_recover", 0.6)
			fire_ring(shot_origin(), 20, _star("blue", 5.5, {effects = [{id = "speed", amount = -6, duration = 2.0}], effect_source = "Veyl's shield"}), randf() * TAU)))
	return 2.8


## Lances that silence, aimed one at each of you.
func _gaze() -> float:
	model.boss_pose("channel", 1.6)
	for p in players():
		var at: Vector3 = p.global_position
		hazards.marker(at, 1.6, 0.9, GOLD)
	after(0.9, func() -> void:
		for p in players():
			var dir := aim_dir(global_position)
			var to: Vector3 = p.global_position - global_position
			to.y = 0.0
			if to.length() > 0.1: dir = to.normalized()
			fire_fan(shot_origin(), dir, 3, 5.0, bolt("offer_lance", GOLD, Vector2i(170, 210), 13.0,
				{effects = [{id = "quiet", duration = 2.5}], effect_source = "Veyl's gaze", pierce_players = true})))
	return 1.8


## Weakening stars, then he walks you down slowly, firing.
func _control() -> float:
	model.boss_pose("summon", 1.0)
	fire_ring(shot_origin(), 24, _star("green", 4.5, {effects = [{id = "attack", amount = -10, duration = 4.0}], effect_source = "Veyl's control"}), randf() * TAU)
	move_speed = 1.6
	for k in 5:
		after(1.0 + k * 0.8 / _tempo, func() -> void:
			fire_fan(shot_origin(), aim_dir(), 5, 9.0, _star("grey", 8.0)))
	after(5.0, func() -> void: move_speed = 2.4)
	return 5.0


## He leaps to the nearest of you and lands in a ring of stars.
func _nowhere() -> float:
	var target := nearest_player()
	if target == null: return 1.0
	var at: Vector3 = target.global_position
	hazards.circle(at, 4.0, 1.1, Vector2i(190, 230), CRIMSON, {spikes = true})
	model.boss_pose("charge_windup", 1.1)
	after(1.1, func() -> void:
		global_position = Vector3(at.x, global_position.y, at.z)
		model.boss_pose("slam_release", 0.6)
		CameraShake.shake_from(self, at, 0.6, 40.0)
		fire_ring(shot_origin(), 24, _star("red", 6.5, {returns = 0.5, range = 18.0}), randf() * TAU))
	return 2.0


## After the Celestial: before an attack he leaps to someone.
func _leap(then: Callable) -> void:
	var list := players()
	if list.is_empty():
		then.call()
		return
	var p: Node3D = list[randi() % list.size()]
	var at := p.global_position + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
	hazards.marker(at, 2.6, 0.7, SKY)
	after(0.7, func() -> void:
		global_position = Vector3(at.x, global_position.y, at.z)
		glow_burst(at, SKY)
		then.call())


# --- The stages' set pieces -----------------------------------------------------------

## The Dance: he stands in the middle and arms of stars turn round the Heart.
func _dance() -> void:
	_special = true
	behavior = "stationary"
	global_position = Vector3(center().x, global_position.y, center().z)
	model.boss_pose("channel", 9.0)
	taunt("\"DANCE FOR ME.\"", 3.0)
	spiral(5, 50, 8.0, 0.14, _star("violet", 5.0), randf() * TAU)
	spiral(5, 50, 8.0, -0.11, _star("blue", 4.2), randf() * TAU)
	after(9.0, func() -> void:
		_special = false
		behavior = "chase"
		_wait = 1.0)


## The Celestial: he rises above the Heart, pillars of light fall in sweeps,
## and the spires come back. Afterwards he leaps before every attack.
func _celestial() -> void:
	_special = true
	immune = true
	behavior = "stationary"
	global_position = Vector3(center().x, global_position.y, center().z)
	model.boss_pose("summon", 10.0)
	taunt("\"I GAVE YOUR KING EVERYTHING. I WILL TAKE IT BACK FROM YOU.\"", 4.0)
	var r := room_radius()
	for wave in 5:
		var offset := randf() * TAU
		for k in 14:
			var at := ring_point(offset + TAU * k / 14.0 + wave * 0.2, r * (0.25 + 0.15 * wave))
			hazards.circle(at, 2.2, 1.4 + wave * 1.3, Vector2i(180, 220), WHITE, {spikes = true})
	after(7.5, _spires)
	after(8.0, func() -> void:
		_special = false
		_ascended = true
		immune = false
		behavior = "chase"
		_wait = 1.0)


## Lightning strikes at random round the Heart; in the Heavens every third
## strike draws a wall of light between two of them.
func _lightning_tick(delta: float) -> void:
	_lightning -= delta
	if _lightning > 0.0: return
	_lightning = randf_range(1.6, 2.6) / _tempo
	var r := room_radius()
	var at := ring_point(randf() * TAU, sqrt(randf()) * (r - 2.0))
	hazards.circle(at, 2.0, 0.8, Vector2i(170, 210), SKY, {fx = "electric"})
	_lightning_count += 1
	if phase >= 8 and _lightning_count % 3 == 0:
		var a := ring_point(randf() * TAU, r - 1.0)
		var b := ring_point(randf() * TAU, r - 1.0)
		hazards.segment(a, b, 1.6, 1.2, 2.2, Vector2i(200, 240), 0.4, WHITE, {height = 3.0})


## The end: he stands in the middle while two beams sweep the whole floor.
func _the_end() -> void:
	_special = true
	_ascended = false
	behavior = "stationary"
	global_position = Vector3(center().x, global_position.y, center().z)
	model.boss_pose("channel", 600.0)
	taunt("\"...it was only ever... an offer...\"", 5.0)
	var born := Time.get_ticks_msec() / 1000.0
	for k in 2:
		var arm := k
		var axis := func() -> Array:
			var t := Time.get_ticks_msec() / 1000.0 - born
			var dir := Vector3.FORWARD.rotated(Vector3.UP, arm * PI + t * 0.4)
			return [global_position + dir * 2.0, dir]
		hazards.ray(axis, room_radius() + 4.0, 2.2, 2.0, 600.0, Vector2i(150, 190), 0.5, GOLD, {group = "end"})
	set_cycle(3.2, [[0.5, func() -> void: fire_ring(shot_origin(), 18, _star("grey", 4.5), randf() * TAU)]])


func _death_started() -> void:
	super._death_started()
	despawn_support()
	_special = true


func _reset_hook() -> void:
	super._reset_hook()
	_tempo = 1.0
	_ascended = false
	_guarding = false
	_special = false
	_next = "splendor"
	_wait = 4.0
	despawn_support()
	buffs.remove("armour_broken", "spires")
