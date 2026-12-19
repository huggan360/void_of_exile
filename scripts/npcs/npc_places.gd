class_name NpcPlaces
extends RefCounted
## Where the trading folk and the extra shops stand (docs/NPCS.md), the same on the
## server (TradeServer checks you are beside one) and on clients (NpcPlaces.build).
##   The Mother Tree's summit: a ring of stalls on the side away from the temple, and the
##     Mother Tree beacon beside them, so the summit is a place you go to, not only climb.
##   The Rootwell (the deep): the Keymaster, the Distiller and Old Hesk round the hub.
##   Towns: the Butcher and the Hunter keep market stalls (VillageFeature.MARKET_SHOPS).
## `kind` is an Exchanges id or a Shops id (ShopKeeper opens the right panel).

const REACH := 6.0
## The summit plateau (Mother Tree at the origin, the temple to the south-west).
const SUMMIT_Y := 204.3
const SUMMIT := [
	["hunter", 44.0, 0.42], ["butcher", 46.0, 0.80], ["pets", 46.0, 1.18], ["wizard", 45.0, 1.56],
	["alchemist", 44.0, -0.04], ["curio", 46.0, -0.42], ["premium", 46.0, -0.80],
]
const BEACON := Vector2(58.0, 26.0)
## The Rootwell hub, round the deck's middle: [kind, radius, angle offset from its sector].
const ROOTWELL := [["keymaster", 6.8, 0.42], ["distiller", 6.8, 0.42], ["delver", 6.8, 0.42]]

static var _rootwell_cache: Array = []


static func summit() -> Array:
	var out: Array = []
	var map := SurfaceMap.get_map()
	for row: Array in SUMMIT:
		var a := float(row[2])
		var at := Vector2(cos(a), sin(a)) * float(row[1])
		var yaw := atan2(at.x, at.y)  # the stall's front (-Z) faces the tree
		var stall := Vector3(at.x, map.ground_y(at.x, at.y), at.y)
		var keeper := stall + Basis(Vector3.UP, yaw) * VillageFeature.STALL_KEEPER
		keeper.y = map.ground_y(keeper.x, keeper.z)
		out.append({kind = row[0], pos = keeper, yaw = yaw, stall = stall})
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
	return {name = "The Mother Tree", biome = Biomes.WOODS, pos = Vector3(BEACON.x, map.ground_y(BEACON.x, BEACON.y), BEACON.y),
		arrive = Vector3(BEACON.x - 3.0, map.ground_y(BEACON.x - 3.0, BEACON.y + 2.0), BEACON.y + 2.0), color = Color("ffd27a")}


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
		for spot: Dictionary in NpcPlaces.summit() + NpcPlaces.rootwell():
			if spot.has("stall"):
				add_child(VillageHouse.new().setup({asset = "res://props/town/market", pos = spot.stall, yaw = spot.yaw,
					scale = 1.0, solid_size = VillageFeature.STALL_SIZE, solid_offset = Vector3(0, VillageFeature.STALL_SIZE.y * 0.5, 0)}))
			var keeper := ShopKeeper.place(self, str(spot.kind), Transform3D(Basis(Vector3.UP, float(spot.yaw)), spot.pos))
			keeper.target.reach = 4.5
