class_name FellowshipChestModel
extends Node3D
## A fellowship chest in the house: the same chest as the Chambers' vault
## (LootBag "vault": a hollow body with plank seams and bands, and a hinged
## lid), a little bigger for an upgraded chest. Its lid swings open while a
## player stands at it. The shared-storage bag that holds the items is never
## drawn (FellowshipStorage spawns it hidden); before, it showed as a second,
## bigger chest in front of a smaller, different one.

const OPEN_RADIUS := 2.0

var level := 1
## Off while carried over the player's head (HouseCarry).
var opens := true
var _lid := Node3D.new()
var _open := 0.0
var _was_near := false


func _init(p_level := 1) -> void:
	level = maxi(1, p_level)


func _ready() -> void:
	var meshes := LootBag._meshes_for("vault")
	var model := Node3D.new()
	add_child(model)
	var body := _part(meshes[0])
	body.position = Vector3(-16.5, -1.0, -16.5) * LootBag.VOXEL
	model.add_child(body)
	_lid.position = Vector3(0, 16, 9.5) * LootBag.VOXEL
	var top := _part(meshes[1])
	top.position = Vector3(-16.5, -1.0, -26.0) * LootBag.VOXEL
	_lid.add_child(top)
	model.add_child(_lid)
	model.scale = Vector3.ONE * float(LootBag.SIZES.vault) * (1.0 + 0.08 * (level - 1))


func _part(mesh: Mesh) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = VoxModel.material()
	part.scale = Vector3.ONE * LootBag.VOXEL
	return part


func _process(delta: float) -> void:
	var near := false
	var player := get_tree().get_first_node_in_group("local_player") as Node3D
	if opens and player:
		var d := Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z).length()
		near = d < OPEN_RADIUS and absf(player.global_position.y - global_position.y) < 1.5
	if near != _was_near:
		_was_near = near
		GameAudio.play("fellowship.chest_open" if near else "fellowship.chest_close", global_position, {cooldown = 0.4})
	_open = move_toward(_open, 1.0 if near else 0.0, delta * 2.6)
	_lid.rotation.x = deg_to_rad(105.0) * smoothstep(0.0, 1.0, _open)
