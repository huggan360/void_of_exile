class_name SpiritWake
extends MeshInstance3D
## A continuous dissolving ribbon follows the spirit's tail in world space.
var target: Node3D
var _points: Array[Vector3] = []
var _left := 0.0

func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/spirit_wake.gdshader")
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _process(delta: float) -> void:
	if not is_instance_valid(target): return
	_left -= delta
	if _left > 0.0: return
	_left = 0.04
	_points.push_front(target.to_global(Vector3(0, 0.3, 1.3)))
	if _points.size() > 28: _points.pop_back()
	if _points.size() < 3: return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in _points.size() - 1:
		var dir := (_points[i + 1] - _points[i]).normalized()
		var side := dir.cross(Vector3.UP).normalized()
		if side.length_squared() < 0.01: side = Vector3.RIGHT
		for corner: Vector2i in [Vector2i(i,0), Vector2i(i,1), Vector2i(i+1,1), Vector2i(i,0), Vector2i(i+1,1), Vector2i(i+1,0)]:
			var age := float(corner.x) / _points.size()
			surface.set_uv(Vector2(age, corner.y))
			surface.add_vertex(_points[corner.x] + side * (corner.y * 2.0 - 1.0) * (0.12 + age * 0.5))
	mesh = surface.commit()
