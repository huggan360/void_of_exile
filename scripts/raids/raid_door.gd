class_name RaidDoor
extends Node3D
## A plank double door in a raid doorway (like the Fellowship Valley's HouseDoor):
## interact opens and closes it, it swings away from whoever opened it and closes
## itself once nobody has been near for a while. Keepers on patrol push it open as
## they pass. Closed, it blocks the way. Each game's own; nothing on servers.

const HEIGHT := 3.1
const OPEN_ANGLE := 100.0
const AUTO_CLOSE := 7.0

var width := 4.0
var color := Color("6b4428")
var _leaves: Array[Node3D] = []
var _shape: CollisionShape3D
var _target: InteractionTarget
var _open := false
var _side := 1.0  # which way the leaves swing (towards local +z or -z)
var _swing := 0.0
var _alone := 0.0
var _check := 0.0


## at: the middle of the doorway on the floor; yaw: the door's face turns to local +z.
func _init(at: Vector3, yaw: float, p_width: float) -> void:
	position = at
	rotation.y = yaw
	width = p_width
	name = "RaidDoor"


func _ready() -> void:
	if Net.is_server(): return
	var plank := StandardMaterial3D.new()
	plank.albedo_color = color
	plank.roughness = 1.0
	var batten := StandardMaterial3D.new()
	batten.albedo_color = color.darkened(0.35)
	batten.roughness = 1.0
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("2b2a2e")
	iron.metallic = 0.6
	iron.roughness = 0.45
	var half := width * 0.5
	for side: int in [-1, 1]:
		var hinge := Node3D.new()
		hinge.position = Vector3(side * half, 0, 0)
		add_child(hinge)
		var out := -side  # each leaf reaches from its hinge to the middle
		var planks := maxi(3, roundi(half / 0.32))
		var w := half / planks
		for k in planks:
			_box(hinge, Vector3(out * (w * k + w * 0.5), HEIGHT * 0.5, 0), Vector3(w - 0.02, HEIGHT - (0.0 if k % 2 else 0.06), 0.12), plank)
		for y: float in [0.45, HEIGHT * 0.5, HEIGHT - 0.45]:
			for face: float in [-0.08, 0.08]:
				_box(hinge, Vector3(out * half * 0.5, y, face), Vector3(half - 0.08, 0.16, 0.04), iron if y != HEIGHT * 0.5 else batten)
		for face: float in [-0.1, 0.1]:
			_box(hinge, Vector3(out * (half - 0.22), 1.15, face), Vector3(0.1, 0.22, 0.05), iron)
		_leaves.append(hinge)
	var body := StaticBody3D.new()
	body.collision_layer = Player.OBSTACLE_LAYER
	body.collision_mask = 0
	add_child(body)
	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, HEIGHT, 0.3)
	_shape.shape = box
	_shape.position = Vector3(0, HEIGHT * 0.5, 0)
	body.add_child(_shape)
	_target = InteractionTarget.new()
	_target.position = Vector3(0, 1.1, 0)
	_target.reach = 2.8
	_target.instant = true
	_target.title = "Door"
	_target.activated.connect(_use)
	add_child(_target)
	_label()


func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mesh.mesh = b
	mesh.position = at
	mesh.material_override = material
	mesh.visibility_range_end = 90.0
	parent.add_child(mesh)


func _label() -> void:
	if is_instance_valid(_target): _target.action_text = "Close door" if _open else "Open door"


func _use(who: Node3D) -> void:
	if not _open and is_instance_valid(who):
		# Swing away from whoever opens it.
		_side = 1.0 if to_local(who.global_position).z > 0.0 else -1.0
	set_open(not _open)


func set_open(open: bool) -> void:
	if open == _open: return
	_open = open
	_alone = 0.0
	_shape.disabled = open
	GameAudio.play("fellowship.door_open" if open else "fellowship.door_close", global_position + Vector3.UP * 1.2, {cooldown = 0.2})
	_label()


func _process(delta: float) -> void:
	if _leaves.is_empty(): return
	_swing = move_toward(_swing, 1.0 if _open else 0.0, delta * 1.8)
	var angle := deg_to_rad(OPEN_ANGLE) * smoothstep(0.0, 1.0, _swing) * _side
	_leaves[0].rotation.y = angle
	_leaves[1].rotation.y = -angle
	_check -= delta
	if _check > 0.0: return
	_check = 0.25
	var near_player := false
	var player := get_tree().get_first_node_in_group("local_player") as Node3D
	if player != null: near_player = player.global_position.distance_to(global_position) < 4.0
	# A keeper walking through opens it from its own side.
	for creature: Node in get_tree().get_nodes_in_group("realm_creatures"):
		var c := creature as Node3D
		if c != null and c.global_position.distance_to(global_position) < 3.2:
			if not _open:
				_side = 1.0 if to_local(c.global_position).z > 0.0 else -1.0
				set_open(true)
			near_player = true
			break
	if _open:
		_alone = 0.0 if near_player else _alone + 0.25
		if _alone > AUTO_CLOSE: set_open(false)
