@tool
class_name PlanRoad
extends Path3D
## Select this path and use Godot's curve gizmos to move/add road points.
## Save plan records its X/Z line. Rebake grades it into the terrain.

@export_enum("highway", "road", "lane") var kind := "road":
	set(value):
		kind = value
		_draw_path()
var _preview: MeshInstance3D


func _ready() -> void:
	curve_changed.connect(_draw_path)
	_draw_path()


func _draw_path() -> void:
	if not is_inside_tree() or curve == null: return
	if _preview == null:
		_preview = MeshInstance3D.new()
		add_child(_preview)
	var line := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1.0, 0.7, 0.15)
	material.no_depth_test = true
	var pts := curve.get_baked_points()
	if pts.size() >= 2:
		line.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, material)
		for p in pts: line.surface_add_vertex(p + Vector3.UP * 0.2)
		line.surface_end()
	_preview.mesh = line


func to_record() -> Dictionary:
	var points: Array = []
	# Sample handles as well as knots so curved roads survive saving.
	var length := curve.get_baked_length()
	var count := maxi(1, ceili(length / 6.0))
	for i in count + 1:
		var p := to_global(curve.sample_baked(length * i / count))
		points.append([snappedf(p.x, 0.01), snappedf(p.z, 0.01)])
	return {kind = kind, points = points}
