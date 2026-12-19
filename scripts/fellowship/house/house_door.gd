class_name HouseDoor
extends Node3D
## The fellowship house's front door: two plank leaves in the doorway, painted
## the fellowship's Door colour. Fellows open and close it with interact; it
## swings outward and closes itself once nobody has been near for a while.
## Visitors find it locked. Closed, it blocks the way. Each game's own (like
## the plot gate). Lives in the house shell's space (lifted with the house).

const HALF_WIDTH := 0.875  # the opening is 14 voxels wide
const HEIGHT := 2.6
const FACE_Z := 1.0  # the front wall's outer face
const OPEN_ANGLE := 95.0
const AUTO_CLOSE := 8.0

var house: FellowshipHouse
var center_x := -8.0
var color := Color("6b4a2b")
var _leaves: Array[Node3D] = []
var _materials: Array[StandardMaterial3D] = []
var _shape: CollisionShape3D
var _target: InteractionTarget
var _open := false
var _swing := 0.0
var _alone := 0.0


func _init(p_house: FellowshipHouse, p_center_x: float, p_color: Color) -> void:
	house = p_house
	center_x = p_center_x
	color = p_color
	name = "HouseDoor"


func _ready() -> void:
	if Net.is_server(): return
	var plank := StandardMaterial3D.new()
	var batten := StandardMaterial3D.new()
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("2b2622")
	iron.metallic = 0.6
	iron.roughness = 0.5
	for m: StandardMaterial3D in [plank, batten]: m.roughness = 1.0
	_materials = [plank, batten]
	set_color(color)
	for side: int in [-1, 1]:
		var hinge := Node3D.new()
		hinge.position = Vector3(center_x + side * HALF_WIDTH, 0, FACE_Z)
		add_child(hinge)
		var out := -side  # the leaf reaches from its hinge to the middle
		# Three upright planks with hairline gaps, two battens outside, a ring.
		for k in 3:
			var w := HALF_WIDTH / 3.0
			_box(hinge, Vector3(out * (w * k + w * 0.5), HEIGHT * 0.5, -0.06), Vector3(w - 0.015, HEIGHT, 0.1), plank)
		for y: float in [0.5, HEIGHT - 0.5]:
			_box(hinge, Vector3(out * HALF_WIDTH * 0.5, y, -0.0), Vector3(HALF_WIDTH - 0.06, 0.14, 0.05), batten)
		_box(hinge, Vector3(out * (HALF_WIDTH - 0.14), 1.05, 0.02), Vector3(0.06, 0.16, 0.05), iron)
		_leaves.append(hinge)
	var body := StaticBody3D.new()
	body.collision_layer = Player.OBSTACLE_LAYER
	body.collision_mask = 0
	add_child(body)
	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(HALF_WIDTH * 2.0, HEIGHT, 0.3)
	_shape.shape = box
	_shape.position = Vector3(center_x, HEIGHT * 0.5, FACE_Z - 0.15)
	body.add_child(_shape)
	_target = InteractionTarget.new()
	_target.position = Vector3(center_x, 1.1, FACE_Z)
	_target.reach = 2.6
	_target.instant = true
	_target.activated.connect(func(_p: Node3D) -> void: _use())
	add_child(_target)
	_label()


func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> void:
	var mesh := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mesh.mesh = b
	mesh.position = at
	mesh.material_override = material
	mesh.visibility_range_end = 120.0
	parent.add_child(mesh)


## The Door colour (Style page): planks in it, battens a shade darker.
func set_color(c: Color) -> void:
	color = c
	if _materials.size() == 2:
		_materials[0].albedo_color = c
		_materials[1].albedo_color = c.darkened(0.3)


func _label() -> void:
	if not is_instance_valid(_target): return
	var mine := is_instance_valid(house) and house.mine
	_target.title = "Door"
	_target.description = "" if mine else "Only its fellows open it."
	_target.action_text = ("Close door" if _open else "Open door") if mine else "Locked"


func _use() -> void:
	if not (is_instance_valid(house) and house.mine):
		GameAudio.play("ui.error", Vector3.INF, {cooldown = 0.3})
		house._say("The door is locked. Only [%s]'s fellows open it." % str(house.wire.get("name", "")))
		return
	set_open(not _open)


func set_open(open: bool) -> void:
	if open == _open: return
	_open = open
	_alone = 0.0
	_shape.disabled = open
	GameAudio.play("fellowship.door_open" if open else "fellowship.door_close", to_global(Vector3(center_x, 1.2, FACE_Z)), {cooldown = 0.2})
	_label()


func _process(delta: float) -> void:
	_swing = move_toward(_swing, 1.0 if _open else 0.0, delta * 1.8)
	var angle := deg_to_rad(OPEN_ANGLE) * smoothstep(0.0, 1.0, _swing)
	if _leaves.size() == 2:
		_leaves[0].rotation.y = -angle  # the left leaf swings out to the left
		_leaves[1].rotation.y = angle
	if _open:
		var player := get_tree().get_first_node_in_group("local_player") as Node3D
		var near := player != null and player.global_position.distance_to(to_global(Vector3(center_x, 0, FACE_Z))) < 4.0
		_alone = 0.0 if near else _alone + delta
		if _alone > AUTO_CLOSE: set_open(false)
