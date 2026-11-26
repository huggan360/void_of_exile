class_name EndgameBoss
extends SurfaceBoss
## Shared by the endgame's bosses (docs/ENDGAME.md): Ysolde, the four courtiers
## and Veyl. Taunts on the boss bar before big attacks, the arena's middle, and
## a read of how the party stands (close, far or spread out), which Veyl uses
## to pick his next attack.

var _taunt_serial := 0


func _init() -> void:
	holds_middle = true  # fights from the middle, sidestepping (Boss._hold_move)


## Shows `line` on the boss bar for `hold` seconds (everyone near sees it).
func taunt(line: String, hold := 2.6) -> void:
	_taunt_serial += 1
	var serial := _taunt_serial
	status_text = line
	GameAudio.emit_from("boss_riser", self, {source_id = encounter_id, cooldown = 0.5, max_distance = 70.0, align_end = 0.8})
	after(hold, func() -> void:
		if serial == _taunt_serial and status_text == line: status_text = "")


## The middle of its room (where it woke).
func center() -> Vector3:
	var c := encounter_center if encounter_center != Vector3.ZERO else _home
	c.y = global_position.y
	return c


## "close" (the party crowds it), "far" (they keep their distance), "spread"
## (scattered round the room) or "even".
func party_stance() -> String:
	var list := players()
	if list.is_empty(): return "even"
	var total := 0.0
	var widest := 0.0
	for a in list:
		total += Vector2(a.global_position.x - global_position.x, a.global_position.z - global_position.z).length()
		for b in list:
			widest = maxf(widest, a.global_position.distance_to(b.global_position))
	var mean := total / list.size()
	if list.size() > 1 and widest > 18.0: return "spread"
	if mean < 8.0: return "close"
	if mean > 13.0: return "far"
	return "even"


## A point on the floor `radius` from the middle at `angle` (radians).
func ring_point(angle: float, radius: float) -> Vector3:
	return center() + Vector3.FORWARD.rotated(Vector3.UP, angle) * radius


## The nearest living player, or null.
func nearest_player() -> Node3D:
	var best: Node3D = null
	for p in players():
		if best == null or p.global_position.distance_to(global_position) < best.global_position.distance_to(global_position): best = p
	return best


## Fires `count` shots in a spiral over `time` seconds (arms evenly spaced).
func spiral(arms: int, steps: int, time: float, turn: float, attack: Dictionary, start := 0.0) -> void:
	for s in steps:
		after(time * s / steps, func() -> void:
			for a in arms:
				shoot(shot_origin(), Vector3.FORWARD.rotated(Vector3.UP, start + turn * s + TAU * a / arms), attack))
