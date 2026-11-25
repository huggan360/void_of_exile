extends EndgameBoss
## Orsolt (Wing of Words), the chancellor who took the King's word
## (docs/ENDGAME.md; after RotMG's Chancellor Dammah). Rifts open round his hall
## and fire with him; when he reads a Decree he can't be hurt and lines of
## script sweep the floor, each with one gap to slip through; at the end his
## head splits and his cranium hunts you.
const VIOLET := Color("b070ff")
const TEAL := Color("5ff0e0")
const INK := Color("2a1a4a")
var _reading := false


func _ready() -> void:
	super._ready()
	glow_color = VIOLET
	glow_alt = TEAL


func _phase_started(index: int) -> void:
	_reading = false
	immune = false
	behavior = "skirmish"
	move_speed = 2.6 + index * 0.4
	match index:
		0:
			taunt("Orsolt unrolls his scroll: \"So noted.\"", 2.6)
			set_cycle(12.0, [[0.6, _quill_volley], [2.6, _open_rifts], [4.6, _glyph_rows], [7.6, _quill_volley], [9.6, _rift_volley]])
		1: _decree()
		2:
			taunt("\"The King's word was MINE to keep!\"", 3.0)
			var cranium := spawn_support("orsolt_cranium", global_position + Vector3(0, 0, 3), "add")
			if cranium: arm_summon(cranium)
			set_cycle(10.0, [[0.5, _open_rifts], [1.4, _rift_volley], [3.2, _glyph_rows], [5.6, _quill_volley], [7.4, _rift_volley], [8.6, _quill_volley]])


func _rest_line(next: int) -> String:
	return "Orsolt clears his throat" if next == 1 else "The chancellor loses his head"


func _quill_volley() -> void:
	model.boss_pose("cast", 0.6)
	var dir := aim_dir()
	after(0.5, func() -> void:
		fire_fan(shot_origin(), dir, 7, 8.0, bolt("quill_bolt", VIOLET, Vector2i(120, 150), 10.0))
		after(0.25, func() -> void: fire_fan(shot_origin(), dir, 6, 8.0, bolt("quill_bolt", TEAL, Vector2i(120, 150), 9.0))))


## Up to four rifts stand round the hall (two before his head splits).
func _open_rifts() -> void:
	var cap := 2 if phase < 2 else 4
	var have := support("rifts").size()
	if have >= cap: return
	model.boss_pose("summon", 1.2)
	var r := room_radius() - 3.0
	var start := randf() * TAU
	for k in cap - have:
		var rift := spawn_support("rift_portal", ring_point(start + TAU * k / (cap - have), r), "rifts", true, true)
		if rift: arm_summon(rift, k * 0.3)


## Every rift fires at the nearest of you, with him.
func _rift_volley() -> void:
	model.boss_pose("channel", 0.9)
	after(0.7, func() -> void:
		for rift: Enemy in support("rifts"):
			var origin := rift.global_position
			origin.y = shot_origin().y
			fire_fan(origin, aim_dir(origin), 3, 12.0, bolt("rift_bolt", VIOLET, Vector2i(120, 150), 8.0))
		fire_ring(shot_origin(), 16, bolt("rift_bolt", TEAL, Vector2i(110, 140), 5.5), randf() * TAU))


## Rows of glowing script across the floor, written one after another.
func _glyph_rows() -> void:
	model.boss_pose("cast", 1.4)
	var dir := aim_dir()
	var side := Vector3(-dir.z, 0, dir.x)
	var r := room_radius()
	for row in 4:
		var at := global_position + dir * (4.0 + row * 4.0)
		hazards.lane(at, side, r * 2.0, 1.4, 0.8 + row * 0.35, 0.3, Vector2i(140, 170), 0.5, TEAL)
		after(0.8 + row * 0.35, func() -> void:
			var origin := at
			origin.y = shot_origin().y
			for s: float in [-1.0, 1.0]:
				shoot(origin, side * s, bolt("decree_glyph", TEAL, Vector2i(120, 150), 7.0)))


## He reads a decree: he can't be hurt, and lines of script sweep the hall
## from one wall to the other, each with one gap (find it).
func _decree() -> void:
	_reading = true
	immune = true
	behavior = "stationary"
	model.boss_pose("channel", 9.5)
	taunt("\"By decree of the Hollow Heart...\"", 9.0)
	var r := room_radius()
	var dir := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	var side := Vector3(-dir.z, 0, dir.x)
	for line in 7:
		var gap := randf_range(-r * 0.6, r * 0.6)
		var along := -r + 1.0 + line * (2.0 * r - 2.0) / 6.0
		var warn := 1.0 + line * 1.05
		for part: float in [-1.0, 1.0]:
			# The line in two pieces, leaving a 4 m gap at `gap`.
			var from := gap + part * 2.0
			var to := part * r
			var length := absf(to - from)
			var mid := (from + to) * 0.5
			hazards.lane(center() + dir * along + side * mid, side, length, 1.6, warn, 0.4, Vector2i(170, 210), 0.5, VIOLET, {height = 1.2})
	after(8.6, func() -> void:
		_reading = false
		immune = false
		behavior = "skirmish"
		model.boss_pose("rise", 0.8)
		set_cycle(11.0, [[0.6, _open_rifts], [1.6, _quill_volley], [3.4, _rift_volley], [5.6, _glyph_rows], [8.4, _quill_volley]]))


func _reset_hook() -> void:
	super._reset_hook()
	_reading = false
	despawn_support()
