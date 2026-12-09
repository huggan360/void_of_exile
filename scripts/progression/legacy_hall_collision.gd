class_name LegacyHallCollision
extends GameWorld
## The Tavern is normally scene-free on a server. Read its authored terrain
## and copy only collision shapes for authoritative dashes and crystal reach.
## No NPC simulation, voxel terrain, lighting, navigation or decorative meshes.
var ground: HomeTerrain
var shrine_positions: Array[Vector3] = []

func build() -> void:
	var template := (load("res://scenes/home/tavern.tscn") as PackedScene).instantiate()
	ground = HomeTerrain.from_scene(template)
	var body := StaticBody3D.new()
	body.collision_layer = Player.TERRAIN_LAYER | Player.OBSTACLE_LAYER
	body.collision_mask = 0
	add_child(body)
	_copy_shapes(template, body)
	var market: PackedScene = load("res://scenes/home/prefabs/market.tscn")
	for spec: Array in HallWorld.MARKET_STALLS:
		var stall := market.instantiate()
		var at := Vector3(float(spec[1]), 10, float(spec[2]))
		var frame := Transform3D(Basis(Vector3.UP, -PI*.5 if at.x < 0 else PI*.5), at)
		_copy_shapes(stall, body, frame)
		stall.free()
	if template.has_node("Residents"):
		for marker in template.get_node("Residents").get_children():
			if marker.get("role") != "magician": continue
			var at: Vector3 = marker.position + Vector3(-2, 0, 1.8)
			shrine_positions.append(at)
			var orb := WorldProps.orb_pedestal()
			orb.position = at
			add_child(orb)
	template.free()

func _copy_shapes(template: Node, body: StaticBody3D, frame := Transform3D.IDENTITY) -> void:
	for original: CollisionShape3D in template.find_children("*", "CollisionShape3D", true, false):
		if original.shape == null or original.disabled: continue
		var copy := CollisionShape3D.new()
		copy.shape = original.shape
		copy.transform = frame * HomeTerrain._transform_to(original, template)
		body.add_child(copy)

func ground_height(x: float, z: float) -> float:
	return ground.stand_height(floori(x), floori(z)) if ground else 10.0

func is_walkable(pos: Vector3) -> bool:
	return ground != null and ground.is_land(floori(pos.x), floori(pos.z))
