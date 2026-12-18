class_name TravelMapWorld
extends GameWorld
## Where the character waits while its player is on the travel map (realm
## "map", TravelMapServer): an empty floor out of every world, nobody else in
## it. TravelMapScreen covers it the whole time, opened as the world loads so
## the loading screen reveals the map; leaving the world closes the screen.

const SPAWN_POINT := Vector3.ZERO

## Where the player came from: Esc on the map goes back there.
var came_from := "hall"


func _init(record := {}) -> void:
	realm_id = TravelMapServer.PLACE
	display_name = "The Travel Map"
	spawn_point = SPAWN_POINT
	half_extent = 16
	came_from = str(record.get("from", "hall"))


func _ready() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(32, 1, 32)
	shape.shape = box
	shape.position.y = -0.5
	floor_body.add_child(shape)
	add_child(floor_body)
	var main := get_tree().root.get_node_or_null("Main")
	if main:
		came_from = str(main.get("_map_from")) if str(main.get("_map_from")) != "" else came_from
		var screen := TravelMapScreen.open(main, came_from)
		tree_exiting.connect(func() -> void: if is_instance_valid(screen): screen.queue_free())


func ground_height(_x: float, _z: float) -> float:
	return 0.0


func is_walkable(pos: Vector3) -> bool:
	return pos.is_finite() and maxf(absf(pos.x), absf(pos.z)) < 15.0
