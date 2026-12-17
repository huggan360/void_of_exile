class_name PetYardFence
extends Node3D
## The Pet Yard on a fellowship plot: a fenced paddock that grows with its
## level (the anchor gives its full size; level 1 uses about half of it),
## laid from the pet_fence prop with a gate facing the house's lawn.

const FENCE := "res://props/fellowship/pet_fence"
const GATE := "res://props/fellowship/pet_yard_gate"
const PIECE := 2.0

var level := 1
var full := Vector2(14, 24)


func _init(p_level: int, anchor: Array) -> void:
	level = p_level
	if anchor.size() >= 6: full = Vector2(float(anchor[4]), float(anchor[5]))


func _ready() -> void:
	if Net.is_server(): return
	var share := clampf(0.5 + 0.125 * (level - 1), 0.5, 1.0)
	var w := snappedf(full.x * share, PIECE)
	var d := snappedf(full.y * share, PIECE)
	var nx := int(w / PIECE)
	var nz := int(d / PIECE)
	for i in nx:
		var x := -w * 0.5 + (i + 0.5) * PIECE
		_piece(FENCE, Vector3(x, 0, -d * 0.5), 0.0)
		# The gate in the middle of the side facing the lawn (+Z).
		_piece(GATE if i == nx / 2 else FENCE, Vector3(x, 0, d * 0.5), 0.0)
	for i in nz:
		var z := -d * 0.5 + (i + 0.5) * PIECE
		_piece(FENCE, Vector3(-w * 0.5, 0, z), PI * 0.5)
		_piece(FENCE, Vector3(w * 0.5, 0, z), PI * 0.5)
	# A trough and a toy for every level.
	if FileAccess.file_exists("res://props/pets/food_bowl/rig.json"):
		_piece("res://props/pets/food_bowl", Vector3(-w * 0.3, 0, -d * 0.3), 0.0)


func _piece(asset: String, at: Vector3, yaw: float) -> void:
	if not FileAccess.file_exists(asset + "/rig.json"): return
	add_child(VillageHouse.new().setup({asset = asset, pos = at, yaw = yaw, solid_size = Vector3.ZERO}))
