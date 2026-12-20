class_name NpcPlaces
extends RefCounted
## Where the trading folk and the extra shops stand (docs/NPCS.md), the same on the
## server (TradeServer checks you are beside one) and on clients (NpcPlaces.build).
##   The Mother Tree's summit: a ring of stalls on the side away from the temple, and the
##     Mother Tree beacon beside them, so the summit is a place you go to, not only climb.
##   The Rootwell (the deep): the Keymaster, the Distiller and Delver round the hub.
##   Towns: the Butcher and the Hunter keep market stalls (VillageFeature.MARKET_SHOPS).
## `kind` is an Exchanges id or a Shops id (ShopKeeper opens the right panel).

const REACH := 6.0
## Treetop, the summit's little settlement: an inn and six houses round a plaza on the side
## away from the temple, doors toward the well, the way to the Mother Tree left open under an
## archway, the Mother Tree beacon at the plaza's edge. Each trader keeps the house behind
## them and stands at its door.
const SUMMIT_Y := 204.3
## The plaza sits on the open, flat side of the plateau: clear of the tree's roots (no house on
## the tree side) and back from the cliff.
const PLAZA := Vector2(22.7, -53.3)  # out past the roots (they reach about 40 m), where the plateau stays flat
const RING := 15.0
## [kind ("" = nobody at the door), house asset ("" = no house: they stand on the plaza),
##  angle round the plaza (deg, 0 = away from the tree), distance for those without a house]
const SUMMIT := [
	["", "res://props/home/grand_tavern", 0.0, 0.0],
	["hunter", "res://props/home/broad_lodge", 62.0, 0.0], ["butcher", "res://props/home/blue_bakery", -62.0, 0.0],
	["pets", "res://props/home/rose_cottage", 112.0, 0.0], ["wizard", "res://props/vesperis/turret_house", -112.0, 0.0],
	["alchemist", "", 150.0, 5.0], ["curio", "", -150.0, 5.0],
]
const ROOTWELL := [["keymaster", 6.8, 0.42], ["distiller", 6.8, 0.42], ["delver", 6.8, 0.42]]

static var _rootwell_cache: Array = []


## Away from the Mother Tree, on the ground.
static func _out() -> Vector2:
	return PLAZA.normalized()


static func _ground(at: Vector2) -> float:
	return SurfaceMap.get_map().ground_y(at.x, at.y)


## A house's closed box from its building.json (solid_size, or footprint and height).
static func house_size(asset: String) -> Vector3:
	var info := VillageFeature.building_info(asset)
	if info.has("solid_size"): return Vector3(info.solid_size[0], info.solid_size[1], info.solid_size[2])
	var fp: Array = info.get("footprint", [8.0, 8.0])
	return Vector3(float(fp[0]), float(info.get("height", 8.0)), float(fp[1]))


## Treetop's houses: [{kind, asset, house (Vector3), yaw, size, pos (the door step), stall: false}].
## The trader spots are those with a kind.
static func summit_houses() -> Array:
	var out: Array = []
	var away := _out()
	for row: Array in SUMMIT:
		var dir := away.rotated(deg_to_rad(float(row[2])))
		if str(row[1]) == "":
			# On the plaza by the well, facing out across it.
			var at := PLAZA + dir * float(row[3])
			out.append({kind = row[0], asset = "", pos = Vector3(at.x, _ground(at), at.y), yaw = atan2(-dir.x, -dir.y) + PI})
			continue
		var size := house_size(str(row[1]))
		var at := PLAZA + dir * (RING + size.z * 0.5)
		var yaw := atan2(dir.x, dir.y)  # the door (-Z) faces the plaza
		var house := Vector3(at.x, _ground(at), at.y)
		var step := PLAZA + dir * (RING - 1.3)
		var door := Vector3(step.x, _ground(step), step.y)
		out.append({kind = row[0], asset = row[1], house = house, yaw = yaw, size = size, pos = door})
	return out


static func summit() -> Array:
	return summit_houses().filter(func(h: Dictionary) -> bool: return str(h.kind) != "")


## Treetop's plaza: the well, benches, lantern posts, cherry trees, the archway: [{kind, pos, yaw}].
static func summit_dressing() -> Array:
	var out: Array = []
	var away := _out()
	out.append({kind = "well", pos = Vector3(PLAZA.x, _ground(PLAZA), PLAZA.y), yaw = atan2(away.x, away.y)})
	for angle: float in [26.0, -26.0, 78.0, -78.0]:  # benches round the well, toward the houses
		var d := away.rotated(deg_to_rad(angle)) * 5.5
		var at := PLAZA + d
		out.append({kind = "bench", pos = Vector3(at.x, _ground(at), at.y), yaw = atan2(d.x, d.y)})
	for k in 7:  # lanterns round the plaza's rim on the houses' side
		var d := away.rotated(deg_to_rad(-120.0 + 240.0 * k / 6.0)) * (RING - 3.0)
		var at := PLAZA + d
		out.append({kind = "lantern", pos = Vector3(at.x, _ground(at), at.y), yaw = 0.0})
	for angle: float in [31.0, -31.0, 87.0, -87.0]:  # cherry trees in the gaps between the houses
		var d := away.rotated(deg_to_rad(angle)) * (RING + 2.5)
		var at := PLAZA + d
		out.append({kind = "tree", pos = Vector3(at.x, _ground(at), at.y), yaw = angle})
	return out


## The three in the deep stand between the arms of the hub, inside the furniture ring.
static func rootwell() -> Array:
	if not _rootwell_cache.is_empty(): return _rootwell_cache
	var cavern: Dictionary = SurfaceMap.get_map().data.get("cavern", {})
	var bearings: Array[float] = []
	for entry: Dictionary in cavern.get("entrances", []): bearings.append(fposmod(deg_to_rad(float(entry.get("angle", 0.0))), TAU))
	bearings.sort()
	if bearings.is_empty(): return []
	for i in ROOTWELL.size():
		var row: Array = ROOTWELL[i]
		var k := i % bearings.size()
		var next := bearings[(k + 1) % bearings.size()]
		if next < bearings[k]: next += TAU
		var a := (bearings[k] + next) * 0.5 + float(row[2])
		var radial := Vector3(cos(a), 0, sin(a))
		var pos := radial * float(row[1]) + Vector3.UP * MountainCavern.DECK
		_rootwell_cache.append({kind = row[0], pos = pos, yaw = atan2(radial.x, radial.z)})
	return _rootwell_cache


## The Mother Tree beacon (IslandWorld.beacon_spots appends it to the baked ones).
static func beacon() -> Dictionary:
	var map := SurfaceMap.get_map()
	var dir := _out().rotated(deg_to_rad(90.0))  # beside the well, inside the plaza
	var at := PLAZA + dir * 8.0
	var back := PLAZA + dir * 5.0
	return {name = "The Mother Tree", biome = Biomes.WOODS, pos = Vector3(at.x, map.ground_y(at.x, at.y), at.y),
		arrive = Vector3(back.x, map.ground_y(back.x, back.y), back.y), color = Color("ffd27a")}


## Whether `pos` is beside one of `kind` in this Surface world (fixed spots and town stalls).
static func near(kind: String, pos: Vector3, world: GameWorld) -> bool:
	if not world is IslandWorld: return false
	for spot: Dictionary in summit() + rootwell():
		if str(spot.kind) == kind and (spot.pos as Vector3).distance_to(pos) <= REACH: return true
	for village: VillageFeature in (world as IslandWorld).generator.villages:
		if Vector2(village.center).distance_to(Vector2(pos.x, pos.z)) > 160.0: continue
		for market: Dictionary in village.markets:
			if str(market.shop) == kind and Vector2(market.pos.x, market.pos.z).distance_to(Vector2(pos.x, pos.z)) <= REACH: return true
	return false


## Client: the summit's stalls and keepers and the three in the deep, built once the
## player comes within BUILD of the Mother Mount's middle.
class Builder extends Node3D:
	const BUILD := 320.0
	var world: IslandWorld
	var _built := false
	var _t := 0.0

	func _process(delta: float) -> void:
		_t -= delta
		if _built or _t > 0.0: return
		_t = 1.0
		var player := get_tree().get_first_node_in_group("local_player") as Node3D
		if player == null or Vector2(player.global_position.x, player.global_position.z).length() > BUILD: return
		_built = true
		for prop: Dictionary in NpcPlaces.summit_dressing():
			var node: Node3D
			match str(prop.kind):
				"arch": node = WorldProps.archway(9.0, 6.5)
				"lantern": node = WorldProps.lantern_post(3.4, true, true, true)
				"tree": node = WorldProps.cherry_tree(1.4)
				"planter": node = WorldProps.planter(2.2, hash(prop.pos))
				"bench": node = WorldProps.bench(2.2, "bench:treetop:%d" % hash(prop.pos))
				_: node = VillageHouse.new().setup({asset = "res://props/town/well", pos = Vector3.ZERO, yaw = 0.0,
					solid_size = Vector3(2.2, 1.2, 2.2), solid_offset = Vector3(0, 0.6, 0)})
			node.position = prop.pos
			node.rotation.y = float(prop.yaw)
			add_child(node)
		for house: Dictionary in NpcPlaces.summit_houses():
			if str(house.asset) != "":
				var size: Vector3 = house.size
				add_child(VillageHouse.new().setup({asset = house.asset, pos = house.house, yaw = house.yaw, scale = 1.0,
					solid_size = size, solid_offset = Vector3(0, size.y * 0.5, 0)}))
			if str(house.kind) != "":
				var keeper := ShopKeeper.place(self, str(house.kind), Transform3D(Basis(Vector3.UP, float(house.yaw)), house.pos))
				keeper.target.reach = 4.0
		for spot: Dictionary in NpcPlaces.rootwell():
			var keeper := ShopKeeper.place(self, str(spot.kind), Transform3D(Basis(Vector3.UP, float(spot.yaw)), spot.pos))
			keeper.target.reach = 4.5
