class_name RaidEntrances
extends Node3D
## Client side of the Surface: builds each raid entrance (RaidEntrance) once the player
## comes within BUILD of it and frees it again past DROP.
const BUILD := 360.0
const DROP := 460.0
const CHECK := 1.0

var world: IslandWorld
var _built := {}
var _t := 0.0


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0: return
	_t = CHECK
	var player := get_tree().get_first_node_in_group("local_player") as Node3D
	if player == null: return
	var at := player.global_position
	for id: String in RaidSites.SITES:
		var d := Vector2(at.x, at.z).distance_to(RaidSites.SITES[id].at)
		if d < BUILD and not _built.has(id):
			var entrance := RaidEntrance.new(id)
			_built[id] = entrance
			add_child(entrance)
		elif d > DROP and _built.has(id):
			(_built[id] as Node).queue_free()
			_built.erase(id)
