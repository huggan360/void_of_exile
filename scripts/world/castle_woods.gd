class_name CastleWoods
## The Ashwood round the Hollow Castle, made walkable for the March
## (docs/ENDGAME.md). The scene's ash shelves were scenery at uneven heights;
## a playable castle swaps them for one level ash floor at Y=0 round the chasm,
## a ring road, four player camps and four warband camps, and thins the burned
## forest so there is room to fight. Cinematic stages keep the authored look.
##
## Castle-local metres: the castle stands on its island in the chasm
## (|x| < 97, -97 < z < 65), the bridge runs south from the gate (z 45) to the
## bridgehead (z 100) over a ravine (|x| < 32 up to z 95).

const FLOOR_BLOCK := 50  # ash crust, as the scenery
const FILL_BLOCK := 31
const ROAD_BLOCK := 27
const CLIFF_BLOCK := 31
const EDGE := 192.0
const CLIFF := 8.0  # the outer ash cliff that closes the woods
const CHASM := Rect2(-97, -97, 194, 162)
const RAVINE := Rect2(-32, 65, 64, 31)
const BRIDGEHEAD := Vector3(0, 0, 103)
## The ring road round the chasm (a closed loop) and the spur to the bridgehead.
const LOOP := [Vector2(-125, -125), Vector2(125, -125), Vector2(125, 112), Vector2(-125, 112)]
const ROAD_HALF := 2.5
## Where players land, dealt round-robin (north, west, east, south).
const SPAWNS := [Vector3(0, 0, -152), Vector3(-160, 0, -58), Vector3(160, 0, -58), Vector3(0, 0, 134)]
## Warband camps: where they muster, the road they march, and how long they wait.
const BANDS := [
	{name = "the Northwest Band", at = Vector3(-152, 0, -152), delay = 0.0,
		route = [Vector3(-125, 0, -125), Vector3(-125, 0, 112), Vector3(0, 0, 112), BRIDGEHEAD]},
	{name = "the Northeast Band", at = Vector3(152, 0, -152), delay = 0.0,
		route = [Vector3(125, 0, -125), Vector3(125, 0, 112), Vector3(0, 0, 112), BRIDGEHEAD]},
	{name = "the West Band", at = Vector3(-160, 0, 40), delay = 45.0,
		route = [Vector3(-125, 0, 40), Vector3(-125, 0, 112), Vector3(0, 0, 112), BRIDGEHEAD]},
	{name = "the East Band", at = Vector3(160, 0, 40), delay = 45.0,
		route = [Vector3(125, 0, 40), Vector3(125, 0, 112), Vector3(0, 0, 112), BRIDGEHEAD]},
]
const CAMP_CLEAR := 11.0
const SPAWN_CLEAR := 9.0


static func in_woods(x: float, z: float) -> bool:
	if absf(x) >= EDGE - CLIFF or absf(z) >= EDGE - CLIFF: return false
	return not CHASM.has_point(Vector2(x, z)) and not RAVINE.has_point(Vector2(x, z))


## Distance from (x, z) to the ring road or its spur, in metres.
static func road_distance(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := INF
	for i in LOOP.size():
		best = minf(best, _segment(p, LOOP[i], LOOP[(i + 1) % LOOP.size()]))
	best = minf(best, _segment(p, Vector2(0, 112), Vector2(BRIDGEHEAD.x, BRIDGEHEAD.z)))
	for band: Dictionary in BANDS:
		var start := Vector2(band.at.x, band.at.z)
		var first: Vector3 = band.route[0]
		best = minf(best, _segment(p, start, Vector2(first.x, first.z)))
	return best


static func _segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(0.001, ab.length_squared()), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Kept clear of props: roads, camps and the players' landing spots.
static func keep_clear(x: float, z: float) -> bool:
	if road_distance(x, z) < ROAD_HALF + 2.5: return true
	var p := Vector2(x, z)
	for band: Dictionary in BANDS:
		if p.distance_to(Vector2(band.at.x, band.at.z)) < CAMP_CLEAR: return true
	for spawn: Vector3 in SPAWNS:
		if p.distance_to(Vector2(spawn.x, spawn.z)) < SPAWN_CLEAR: return true
	return false


## The woods' floor brushes, put under the authored scene (which wins where they meet).
static func floor_brushes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pieces: Array[Rect2] = [
		Rect2(-EDGE, -EDGE, EDGE - 97, EDGE * 2), Rect2(97, -EDGE, EDGE - 97, EDGE * 2),
		Rect2(-97, -EDGE, 194, EDGE - 97), Rect2(-97, 96, 194, EDGE - 96),
		Rect2(-97, 65, 65, 31), Rect2(32, 65, 65, 31)]
	for r in pieces:
		out.append({bounds = AABB(Vector3(r.position.x, -16, r.position.y), Vector3(r.size.x, 15, r.size.y)), block = FILL_BLOCK, checker = false})
		out.append({bounds = AABB(Vector3(r.position.x, -1, r.position.y), Vector3(r.size.x, 1, r.size.y)), block = FLOOR_BLOCK, checker = false, walk = true})
	# The ring road and the spurs from the warband camps, one metre squares.
	var road := {}
	for zi in range(-int(EDGE), int(EDGE)):
		for xi in range(-int(EDGE), int(EDGE)):
			if not in_woods(xi + 0.5, zi + 0.5): continue
			if road_distance(xi + 0.5, zi + 0.5) <= ROAD_HALF: road[Vector2i(xi, zi)] = true
	# Merge runs along x into strips (fewer brushes for the bake).
	for zi in range(-int(EDGE), int(EDGE)):
		var xi := -int(EDGE)
		while xi < int(EDGE):
			if not road.has(Vector2i(xi, zi)):
				xi += 1
				continue
			var start := xi
			while road.has(Vector2i(xi, zi)): xi += 1
			out.append({bounds = AABB(Vector3(start, -1, zi), Vector3(xi - start, 1, 1)), block = ROAD_BLOCK, checker = false})
	# The ash cliff that closes the woods.
	for side: Array in [[Vector3(-EDGE, -16, -EDGE), Vector3(CLIFF, 30, EDGE * 2)], [Vector3(EDGE - CLIFF, -16, -EDGE), Vector3(CLIFF, 30, EDGE * 2)],
			[Vector3(-EDGE, -16, -EDGE), Vector3(EDGE * 2, 30, CLIFF)], [Vector3(-EDGE, -16, EDGE - CLIFF), Vector3(EDGE * 2, 30, CLIFF)]]:
		out.append({bounds = AABB(side[0], side[1]), block = CLIFF_BLOCK, checker = false, solid = true})
	return out


## Whether an authored forest prop stays in a playable castle: off the roads and
## camps, and a little over half of the rest (so there is room between trunks).
static func keeps_prop(prop: Node3D) -> bool:
	var at := prop.position
	if not in_woods(at.x, at.z): return true
	if keep_clear(at.x, at.z): return false
	var kind := str(prop.get("kind"))
	var h := absi(hash(Vector2i(roundi(at.x * 3.0), roundi(at.z * 3.0)))) % 100
	match kind:
		"fallen_log": return h < 35
		"embers": return h < 70
		_: return h < 58
