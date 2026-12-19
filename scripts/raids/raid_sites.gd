class_name RaidSites
extends RefCounted
## The five raid places on the Surface (docs/RAIDS.md). Each stands at the same spot in
## every realm (the Surface is one baked world): an entrance structure that fits its
## biome, a map marker, and inside a private instance for the party (Dungeons `raid_*`).
##
## Wards are what stands in for an alarm: while any ward still burns, unlocking a hoard
## wakes the place and its keepers come for the chest. Each place names and draws its
## own (`ward`), and has its own verb to put one out.

const ENTRANCE_REACH := 4.5
## Trees, rocks and wild packs keep this far from an entrance (IslandWorld keep-clear).
const CLEAR := 13.0

const SITES := {
	manor = {dungeon = "raid_manor", at = Vector2(-196, -628), biome = "Woods", style = "manor",
		blurb = "A wizard's house the forest took back. Something still lights the candles.",
		ward = "Sentry Candle", wards = "sentry candles", verb = "Snuff", color = Color("ffb070")},
	maze = {dungeon = "raid_maze", at = Vector2(224, 824), biome = "Jungle", style = "maze",
		blurb = "Hedges taller than a house, older than the jungle round them. The idols watch the paths.",
		ward = "Watcher Idol", wards = "watcher idols", verb = "Blindfold", color = Color("8ad65a")},
	fortress = {dungeon = "raid_fortress", at = Vector2(152, -772), biome = "Fosen", style = "fortress",
		blurb = "Ironhold never surrendered. Its dead still keep the walls, and the beacon fires burn.",
		ward = "Beacon Fire", wards = "beacon fires", verb = "Douse", color = Color("6ad0ff")},
	catacombs = {dungeon = "raid_catacombs", at = Vector2(-1300, 872), biome = "Pale Ruins", style = "catacombs",
		blurb = "Stairs into the old dead. They sleep light: one chime and the whole crypt wakes.",
		ward = "Bone Chime", wards = "bone chimes", verb = "Silence", color = Color("d8e8c0")},
	observatory = {dungeon = "raid_observatory", at = Vector2(-1108, -892), biome = "Moonmoor", style = "observatory",
		blurb = "Its astronomers left. Their instruments kept watching, and their seals still hold.",
		ward = "Star Seal", wards = "star seals", verb = "Break", color = Color("bca8ff")},
}
const ORDER := ["manor", "maze", "fortress", "catacombs", "observatory"]

static var _yaws := {}


static func site(id: String) -> Dictionary:
	return SITES.get(id, {})


static func for_dungeon(dungeon: String) -> String:
	for id: String in SITES:
		if SITES[id].dungeon == dungeon: return id
	return ""


## The entrance's foot on the ground.
static func position(id: String) -> Vector3:
	var at: Vector2 = SITES[id].at
	var map := SurfaceMap.get_map()
	return Vector3(at.x, map.ground_y(at.x, at.y), at.y)


## Where the door is (the entrance faces the nearest town).
static func door(id: String) -> Vector3:
	var yaw := facing(id)
	return position(id) + Vector3(sin(yaw), 0, cos(yaw)) * 5.0


## Yaw of the entrance's front: towards the nearest settlement.
static func facing(id: String) -> float:
	if _yaws.has(id): return _yaws[id]
	var at: Vector2 = SITES[id].at
	var best := Vector2.ZERO
	var near := INF
	for s: Dictionary in SurfaceMap.get_map().data.get("settlements", []):
		var c := Vector2(s.center[0], s.center[1])
		if c.distance_to(at) < near:
			near = c.distance_to(at)
			best = c
	var d := best - at
	_yaws[id] = atan2(d.x, d.y) if near < INF else 0.0
	return _yaws[id]


## Points that trees, rocks and packs keep clear of (IslandWorld._keep_clear).
static func keep_clear() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for id: String in SITES:
		var c := position(id)
		out.append(c)
		for k in 6: out.append(c + Vector3(cos(TAU * k / 6.0), 0, sin(TAU * k / 6.0)) * 8.0)
	return out


## The site whose entrance is within reach of `pos`, or "".
static func at_door(pos: Vector3) -> String:
	for id: String in SITES:
		if Vector2(pos.x, pos.z).distance_to(Vector2(door(id).x, door(id).z)) <= ENTRANCE_REACH + 1.5: return id
	return ""
