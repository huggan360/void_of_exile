class_name MarketHall
extends Node3D
## The Broker's stall (the player market) at the end of the market square's west row. Built clerk entries
## live with their HallWorld; the server also registers the shared Tavern plan.

const ASSET := "res://props/fellowship/market_stall"
const REACH := 4.0
## The Broker stands at the stall's front corner, facing the walk (like the other keepers).
const CLERK := Vector3(2.65, 0, -0.6)
## The last stall of the market square's west row, with the other keepers (HallWorld.MARKET_STALLS).
const STALL_AT := Vector3(-12, 10, 72.0)
const STALL_YAW := -PI * 0.5
static var _clerks := {}
var hall: HallWorld


static func build(world: HallWorld) -> void:
	var stall := MarketHall.new()
	stall.name = "PlayerMarket"
	stall.hall = world
	stall.position = STALL_AT
	stall.rotation.y = STALL_YAW  # Counter faces the walk to the chapel, like the other stalls.
	world.add_child(stall)


## The server currently keeps Tavern players without a RealmInstance or
## HallWorld. Register the shared authored placement without loading its art.
static func register_taverns() -> void:
	_clerks[0] = {realm = "hall", template = true, at = Transform3D(Basis(Vector3.UP, STALL_YAW), STALL_AT) * CLERK}


static func near_clerk(realm: String, at: Vector3) -> bool:
	for record: Dictionary in _clerks.values():
		var same_realm := Campaigns.is_tavern(realm) if record.get("template", false) else str(record.realm) == realm
		if same_realm and at.distance_squared_to(record.at) <= REACH * REACH: return true
	return false


func _ready() -> void:
	_clerks[get_instance_id()] = {realm = Net.realm_of(self), at = to_global(CLERK)}
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ASSET + "/building.json"))
	var prop := VillageHouse.new().setup({asset = ASSET, pos = Vector3.ZERO, colliders = info.get("colliders", [])})
	prop.name = "MarketStall"
	add_child(prop)
	# This stall is rotated by a quarter turn: its 4.4 x 2 m envelope becomes
	# 2 x 4.4 m in the Tavern grid. Keep roaming residents outside its awning.
	if hall.navigation:
		hall.navigation._block_rect(Vector2(position.x, position.z), Vector2(1.0, 2.2) + Vector2.ONE * 0.6)
	hall._mark_footprint(AABB(position - Vector3(1, 0, 2.2), Vector3(2, 2.9, 4.4)), 1)
	if Net.is_server(): return
	var at := hall.to_local(to_global(CLERK))
	var npc := TownNPC.new().setup({role = "market_clerk", pos = at, stationary = true, seed = 8143,
		route = [at], yaw = rotation.y, indoors = true, title = "Broker"}, null)
	npc.name = "MarketClerk"
	hall.add_child(npc)
	var target := InteractionTarget.new()
	target.title = "Broker"
	target.description = "Buy and sell with other players"
	target.action_text = "Trade"
	target.reach = REACH
	target.instant = true
	if ResourceLoader.exists("res://creatures/npc_market_clerk/portrait.png"):
		target.portrait = load("res://creatures/npc_market_clerk/portrait.png")
	target.activated.connect(func(_player: Node3D) -> void:
		var player := get_tree().get_first_node_in_group("local_player")
		var host := get_tree().root.get_node_or_null("Main")
		MarketScreen.open(host if host else get_tree().root, player.get("stats") if player else null, target))
	npc.add_child(target)


func _exit_tree() -> void:
	_clerks.erase(get_instance_id())
