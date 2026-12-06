class_name CastleMap
extends RefCounted
## The playable Hollow Castle (docs/ENDGAME.md), built from the instance seed.
## Everything is fixed except where you start: two of the four camps in the
## Amberwood are picked each run (like Oryx's Castle). From each camp a sunken
## lane winds through the autumn woods between dry-stone banks you cannot
## climb, past two clearings, and the two lanes meet at the Crossing. One paved
## road runs on to the bridgehead, a 76 m bridge crosses the chasm to the gate,
## and inside: the gatehouse, the Guardians' Court (two sealed alcoves in its
## side walls) and Morgrave's throne hall.
##
## North is -z. Floors are at y = 0. A 1 m grid says what each metre is
## (kinds below); in the woods an "open" field (metres from the lane's edge,
## positive inside) shapes the lanes, so their edges curve smoothly between
## grid points (CastleTerrain reads it bilinearly at 0.25 m). Walking, the
## server and the enemies use only the grid (walkable()), which keeps half a
## metre clear of every wall.

enum { WOODS, CHASM, BRIDGE, PARAPET, FLOOR, WALL, CRAG, DAIS }

const MIN := Vector2i(-188, -182)
const MAX := Vector2i(188, 272)  # exclusive
const BANK_HEIGHT := 3.25  # the woods' banks above the lanes (m)
const CHASM_FLOOR := -30.0

## The castle (see the class comment for the walk in).
const ISLAND := Rect2(-52, -172, 104, 132)  # rock the castle stands on, in the chasm
const CHASM_RECT := Rect2(-84, -180, 168, 214)  # z -180..34
const BRIDGE_X := 7.0  # deck x -7..7 (parapets on the outer metre)
const BRIDGE_Z := Vector2(-40, 35)  # reaches the plaza's first row
const PLAZA := Rect2(-16, 33, 32, 24)  # the bridgehead, z 33..57 (its first rows are the bridge's end)
const BRIDGEHEAD := Vector3(0, 0, 44)
const CROSSING := Vector3(0, 0, 100)  # where the two lanes meet
const ASH_GATE_Z := -41.0  # the outer gate, shut until the bridge is cleared
const PASSAGE_X := 6.0  # gatehouse passage x -6..6
const FRONT_Z := Vector2(-52, -40)  # the front wall (and gatehouse)
const GATE_Z := -50.0  # the portcullis that falls behind you in the court
const COURT := Rect2(-30, -101, 60, 49)  # z -101..-52
const COURT_CENTER := Vector3(0, 0, -78)
const ALCOVE_GAP := Vector2(-81, -73)  # z of the openings in the court's side walls
const ALCOVE_PLUG_X := 32.0  # the rubble plugs sit at x = +-32
const ALCOVES := [Vector3(-39, 0, -77), Vector3(39, 0, -77)]  # where the champions wait
const DOOR := Vector3(0, 0, -103)  # the throne door, in the wall z -105..-101
const HALL := Rect2(-24, -146, 48, 41)  # the throne hall's floor, z -146..-105
const ARENA := Vector3(0, 0, -125)  # its middle: Morgrave fights here
const DAIS_Z := Vector2(-157, -146)
const THRONE_SEAT := Vector3(0, 1.0, -152)
const HALL_WALL_X := 24.0  # inner faces of the hall's side walls (turrets on them)
const TURRET_Z := [-112.0, -121.0, -130.0, -139.0]

## The four camps in the Amberwood; two are picked per run.
const CAMPS := [Vector2(-132, 238), Vector2(-162, 136), Vector2(162, 136), Vector2(132, 238)]
const LANE_HALF := 5.0
const ROAD_HALF := 6.0
const CAMP_RADIUS := 11.0
const CLEARING_RADIUS := 12.0

var seed_value := 0
## The two camps of this run (world positions) and their lanes (camp -> Crossing).
var spawns: Array[Vector3] = []
var lanes: Array[PackedVector2Array] = []
## Clearings: {pos: Vector3, radius, lane, t (share of the lane walked)}.
var clearings: Array[Dictionary] = []
## Per lane: the route a warband marches, from its muster clearing to the bridgehead.
var routes: Array = []

var _size := MAX - MIN
var kind := PackedByteArray()
var open := PackedFloat32Array()  # woods: metres inside a lane (negative: into the bank)
var paved := PackedByteArray()  # the road and the plaza (cobbles, not earth)
var height := PackedFloat32Array()  # walls, crags, the dais: their top (m)
var walk := PackedByteArray()
var cliff := PackedByteArray()  # within 3 m of the chasm: rock reaches down to its floor


func _init(p_seed: int) -> void:
	seed_value = p_seed
	var cells := _size.x * _size.y
	kind.resize(cells)
	open.resize(cells)
	open.fill(-30.0)
	paved.resize(cells)
	height.resize(cells)
	walk.resize(cells)
	cliff.resize(cells)
	_pick_camps()
	_paint_woods()
	_paint_castle()
	for z in _size.y:
		for x in _size.x:
			var i := z * _size.x + x
			var ok := false
			match kind[i]:
				WOODS: ok = open[i] >= 0.6
				BRIDGE, FLOOR: ok = true
			walk[i] = 1 if ok else 0
	_mark_cliffs()


# --- Queries (metres) -------------------------------------------------------------------

func index(x: int, z: int) -> int:
	if x < MIN.x or z < MIN.y or x >= MAX.x or z >= MAX.y: return -1
	return (z - MIN.y) * _size.x + (x - MIN.x)


func kind_at(x: float, z: float) -> int:
	var i := index(floori(x), floori(z))
	return WOODS if i < 0 else kind[i]


func walkable(x: float, z: float) -> bool:
	var i := index(floori(x), floori(z))
	return i >= 0 and walk[i] == 1


## The woods' open field between metre centres (bilinear), metres.
func open_at(x: float, z: float) -> float:
	var fx := x - 0.5 - MIN.x
	var fz := z - 0.5 - MIN.y
	var ix := clampi(floori(fx), 0, _size.x - 2)
	var iz := clampi(floori(fz), 0, _size.y - 2)
	var tx := clampf(fx - ix, 0.0, 1.0)
	var tz := clampf(fz - iz, 0.0, 1.0)
	var row := iz * _size.x
	var a := lerpf(open[row + ix], open[row + ix + 1], tx)
	var b := lerpf(open[row + _size.x + ix], open[row + _size.x + ix + 1], tx)
	return lerpf(a, b, tz)


func top_at(x: float, z: float) -> float:
	var i := index(floori(x), floori(z))
	if i < 0: return BANK_HEIGHT
	match kind[i]:
		CHASM: return CHASM_FLOOR
		WOODS: return 0.0 if open_at(x, z) > 0.0 else BANK_HEIGHT
		WALL, CRAG, DAIS, PARAPET: return height[i]
	return 0.0


func region_at(pos: Vector3) -> String:
	if pos.z < DOOR.z - 1.0: return "The Hollow Throne"
	if pos.z < FRONT_Z.x: return "The Guardians' Court"
	if pos.z < FRONT_Z.y + 1.0: return "The Gatehouse"
	if pos.z < BRIDGE_Z.y: return "The Last Bridge"
	if pos.z < PLAZA.end.y + 2.0 and absf(pos.x) < 20.0: return "The Bridgehead"
	return "The Amberwood"


func map_color(x: int, z: int) -> Color:
	var i := index(x, z)
	if i < 0: return Color("2a1c14")
	match kind[i]:
		CHASM: return Color("0c0a0c")
		BRIDGE: return Color("8a8790")
		FLOOR:
			if absf(x + 0.5) < 2.0 and z < FRONT_Z.y and z > DAIS_Z.y: return Color("8e1f24")
			return Color("6a6670")
		WALL, PARAPET: return Color("2e2e36")
		DAIS: return Color("8e1f24")
		CRAG: return Color("2a2626")
	if walk[i] == 1: return Color("8a8478") if paved[i] else Color("9a7a52")
	return Color("5e3a1c") if open[i] > -12.0 else Color("3e2614")


# --- The Amberwood ----------------------------------------------------------------------

func _pick_camps() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 13
	var order := [0, 1, 2, 3]
	for i in range(3, 0, -1):
		var j := rng.randi_range(0, i)
		var t: int = order[i]
		order[i] = order[j]
		order[j] = t
	var picks: Array = [order[0], order[1]]
	picks.sort()
	for attempt in 24:
		lanes.clear()
		for k in picks: lanes.append(_lane(CAMPS[k], rng))
		if _lanes_apart(): break
	spawns.clear()
	for k in picks: spawns.append(Vector3(CAMPS[k].x, 0, CAMPS[k].y))
	# Two clearings on each lane, a little to one side, and the warband's road.
	routes.clear()
	for l in lanes.size():
		var lane: PackedVector2Array = lanes[l]
		for t: float in [0.34, 0.68]:
			var p := _along(lane, t)
			var side := _side(lane, t) * (3.0 if t < 0.5 else -3.0)
			clearings.append({pos = Vector3(p.x + side.x, 0, p.y + side.y), radius = CLEARING_RADIUS, lane = l, t = t})
		var route: Array[Vector3] = []
		var start := _index_at(lane, 0.34)
		for i in range(start, lane.size(), 3): route.append(Vector3(lane[i].x, 0, lane[i].y))
		for z in range(int(CROSSING.z) - 8, int(BRIDGEHEAD.z) - 1, -8): route.append(Vector3(0, 0, z))
		route.append(BRIDGEHEAD)
		routes.append(route)


## A lane from a camp to the Crossing: a smooth curve through jittered points.
func _lane(camp: Vector2, rng: RandomNumberGenerator) -> PackedVector2Array:
	var end := Vector2(CROSSING.x, CROSSING.z)
	var points: Array[Vector2] = [camp]
	var dir := (end - camp).normalized()
	var across := Vector2(-dir.y, dir.x)
	var stops := 5
	for k in range(1, stops):
		var t := float(k) / stops
		var swing := rng.randf_range(-20.0, 20.0) * sin(t * PI)
		points.append(camp.lerp(end, t) + across * swing)
	points.append(end)
	var out := PackedVector2Array()
	for i in points.size() - 1:
		var p0: Vector2 = points[maxi(0, i - 1)]
		var p1: Vector2 = points[i]
		var p2: Vector2 = points[i + 1]
		var p3: Vector2 = points[mini(points.size() - 1, i + 2)]
		var steps := maxi(4, int(p1.distance_to(p2) / 2.0))
		for s in steps:
			var t := float(s) / steps
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(end)
	return out


## The two lanes must stay apart until they near the Crossing (or the banks
## between them would vanish and they would merge early).
func _lanes_apart() -> bool:
	if lanes.size() < 2: return true
	var a: PackedVector2Array = lanes[0]
	var b: PackedVector2Array = lanes[1]
	var end := Vector2(CROSSING.x, CROSSING.z)
	for p in a:
		if p.distance_to(end) < 34.0: continue
		for q in b:
			if q.distance_to(end) < 34.0: continue
			if p.distance_to(q) < LANE_HALF * 2.0 + 12.0: return false
	return true


func _along(lane: PackedVector2Array, t: float) -> Vector2:
	return lane[_index_at(lane, t)]


func _index_at(lane: PackedVector2Array, t: float) -> int:
	var total := 0.0
	for i in lane.size() - 1: total += lane[i].distance_to(lane[i + 1])
	var walked := 0.0
	for i in lane.size() - 1:
		walked += lane[i].distance_to(lane[i + 1])
		if walked >= total * t: return i + 1
	return lane.size() - 1


func _side(lane: PackedVector2Array, t: float) -> Vector2:
	var i := clampi(_index_at(lane, t), 1, lane.size() - 1)
	var d := (lane[i] - lane[i - 1]).normalized()
	return Vector2(-d.y, d.x)


func _paint_woods() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 4127
	noise.frequency = 0.09
	for lane: PackedVector2Array in lanes:
		for i in lane.size() - 1:
			_segment(lane[i], lane[i + 1], LANE_HALF, false)
	for spawn in spawns: _circle(Vector2(spawn.x, spawn.z), CAMP_RADIUS, false)
	for c: Dictionary in clearings: _circle(Vector2(c.pos.x, c.pos.z), float(c.radius), false)
	_circle(Vector2(CROSSING.x, CROSSING.z), 10.0, true)
	_segment(Vector2(CROSSING.x, CROSSING.z), Vector2(0, PLAZA.end.y - 4.0), ROAD_HALF, true)
	_rect(PLAZA, true)
	# Wobble the lane edges (not the paved road) so the banks read as earth.
	for z in _size.y:
		for x in _size.x:
			var i := z * _size.x + x
			if open[i] > -6.0 and paved[i] == 0:
				open[i] += noise.get_noise_2d(x + MIN.x, z + MIN.y) * 0.9


func _segment(a: Vector2, b: Vector2, half: float, road: bool) -> void:
	var lo := Vector2i(floori(minf(a.x, b.x) - half - 8.0), floori(minf(a.y, b.y) - half - 8.0))
	var hi := Vector2i(ceili(maxf(a.x, b.x) + half + 8.0), ceili(maxf(a.y, b.y) + half + 8.0))
	var ab := b - a
	var len2 := maxf(0.0001, ab.length_squared())
	for z in range(lo.y, hi.y):
		for x in range(lo.x, hi.x):
			var i := index(x, z)
			if i < 0: continue
			var p := Vector2(x + 0.5, z + 0.5)
			var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
			_put(i, half - p.distance_to(a + ab * t), road)


func _circle(c: Vector2, r: float, road: bool) -> void:
	for z in range(floori(c.y - r - 8.0), ceili(c.y + r + 8.0)):
		for x in range(floori(c.x - r - 8.0), ceili(c.x + r + 8.0)):
			var i := index(x, z)
			if i >= 0: _put(i, r - Vector2(x + 0.5, z + 0.5).distance_to(c), road)


func _rect(r: Rect2, road: bool) -> void:
	for z in range(floori(r.position.y) - 8, ceili(r.end.y) + 8):
		for x in range(floori(r.position.x) - 8, ceili(r.end.x) + 8):
			var i := index(x, z)
			if i < 0: continue
			var px := x + 0.5
			var pz := z + 0.5
			var inside := minf(minf(px - r.position.x, r.end.x - px), minf(pz - r.position.y, r.end.y - pz))
			_put(i, inside, road)


func _put(i: int, value: float, road: bool) -> void:
	if value > open[i]:
		open[i] = value
	if road and value > -0.5: paved[i] = 1


# --- The chasm, the bridge and the castle -----------------------------------------------

func _paint_castle() -> void:
	_fill(CHASM_RECT, CHASM)
	_fill(ISLAND, CRAG, 1.6)
	# The castle: the front wall and gatehouse, the court, the hall.
	_fill(Rect2(-50, FRONT_Z.x, 100, FRONT_Z.y - FRONT_Z.x), WALL, 11.0)
	for side in [-1.0, 1.0]:
		_fill(Rect2(side * 6.0 - (10.0 if side < 0 else 0.0), -54, 10, 15), WALL, 17.0)  # gate towers
		_fill(Rect2(side * 47.0 - 5.0, -55, 10, 10), WALL, 15.0)  # front corner towers
	_fill(Rect2(-34, -105, 68, 53), WALL, 10.0)  # the court's walls (hollowed below)
	_fill(COURT, FLOOR)
	_fill(Rect2(-PASSAGE_X, FRONT_Z.x, PASSAGE_X * 2.0, FRONT_Z.y - FRONT_Z.x), FLOOR)
	for side in [-1.0, 1.0]:
		var x0 := 30.0 if side > 0 else -34.0
		_fill(Rect2(x0, ALCOVE_GAP.x, 4, ALCOVE_GAP.y - ALCOVE_GAP.x), FLOOR)  # the openings (plugged)
		var ax := 34.0 if side > 0 else -46.0
		_fill(Rect2(ax, -86, 12, 18), WALL, 10.0)
		_fill(Rect2(ax + (0.0 if side > 0 else 2.0), -84, 10, 14), FLOOR)  # the alcoves
		_fill(Rect2(side * 34.0 - 4.0, -109, 8, 8), WALL, 14.0)  # towers where court meets hall
	_fill(Rect2(-28, -162, 56, 61), WALL, 14.0)  # the hall's walls
	_fill(HALL, FLOOR)
	_fill(Rect2(-PASSAGE_X, -105, PASSAGE_X * 2.0, 4), FLOOR)  # the throne door
	_fill(Rect2(-14, DAIS_Z.x, 28, DAIS_Z.y - DAIS_Z.x), DAIS, 1.0)
	for side in [-1.0, 1.0]:
		_fill(Rect2(side * 26.0 - 5.0, -167, 10, 10), WALL, 18.0)  # the hall's back towers
	# The bridge and its parapets; the parapet along the plaza's chasm edge.
	_fill(Rect2(-BRIDGE_X, BRIDGE_Z.x, BRIDGE_X * 2.0, BRIDGE_Z.y - BRIDGE_Z.x), BRIDGE)
	for side in [-1.0, 1.0]:
		_fill(Rect2(side * (BRIDGE_X - 0.5) - 0.5, BRIDGE_Z.x, 1, BRIDGE_Z.y - BRIDGE_Z.x), PARAPET, 1.3)
		_fill(Rect2(side * 12.0 - 5.0, 34, 10, 1), PARAPET, 1.3)  # along the plaza's brink


func _fill(r: Rect2, k: int, h := 0.0) -> void:
	for z in range(floori(r.position.y), ceili(r.end.y)):
		for x in range(floori(r.position.x), ceili(r.end.x)):
			var i := index(x, z)
			if i < 0: continue
			kind[i] = k
			height[i] = h


## Separable dilation of the chasm by 3 m, only round the chasm's rectangle.
func _mark_cliffs() -> void:
	var lo := Vector2i(floori(CHASM_RECT.position.x) - 4, floori(CHASM_RECT.position.y) - 4)
	var hi := Vector2i(ceili(CHASM_RECT.end.x) + 4, ceili(CHASM_RECT.end.y) + 4)
	var w := hi.x - lo.x
	var rows := PackedByteArray()
	rows.resize(w * (hi.y - lo.y))
	for z in range(lo.y, hi.y):
		for x in range(lo.x, hi.x):
			var hit := 0
			for dx in range(-3, 4):
				var j := index(x + dx, z)
				if j >= 0 and kind[j] == CHASM:
					hit = 1
					break
			rows[(z - lo.y) * w + x - lo.x] = hit
	for z in range(lo.y, hi.y):
		for x in range(lo.x, hi.x):
			var i := index(x, z)
			if i < 0 or kind[i] == CHASM: continue
			for dz in range(-3, 4):
				var zz := z + dz
				if zz >= lo.y and zz < hi.y and rows[(zz - lo.y) * w + x - lo.x] == 1:
					cliff[i] = 1
					break
