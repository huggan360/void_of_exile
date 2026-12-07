@tool
class_name PlanProp
extends Node3D
## One hand-placed thing in the world editor (tools/world_editor): move and turn
## it with the gizmos, pick its kind and settings in the Inspector; the world
## editor's Save writes it to realm/surface/plan.json (WorldPlan).

@export_enum("lantern", "lantern_cool", "fire_pole", "archway", "orb_pedestal", "stone_post", "obelisk", "cherry_tree", "bench")
var kind := "lantern":
	set(v):
		kind = v
		_rebuild()
## Stand on the ground under it in the game (off: keep this exact height).
@export var on_ground := true
## Kind settings: height, span, palette ("fire", "holy", "frost", "ghost", "void"), size.
@export var params := {}:
	set(v):
		params = v
		_rebuild()

var _visual: Node3D


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree(): return
	if is_instance_valid(_visual): _visual.queue_free()
	_visual = WorldPlan.make(kind, params)
	if _visual != null: add_child(_visual)


func to_record() -> Dictionary:
	var p := global_position
	var rec := {type = kind, at = [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)],
		yaw = snappedf(rotation.y, 0.001), ground = on_ground}
	if not params.is_empty(): rec.params = params
	if not is_equal_approx(scale.x, 1.0): rec.scale = snappedf(scale.x, 0.01)
	return rec
