class_name MagicBeam
extends Node3D
## One shared mesh carries the core and its orbiting filaments. Endpoints may be
## updated each frame; geometry and material are shared throughout its life.
static var _ribbons: ArrayMesh
var _visual: MeshInstance3D
var _material: ShaderMaterial
var width := 0.65

func _ready() -> void:
	_material = ShaderMaterial.new()
	_material.shader = preload("res://shaders/magic_beam.gdshader")
	if not _ribbons: _ribbons = _make_ribbons()
	_visual = MeshInstance3D.new()
	_visual.mesh = _ribbons
	_visual.material_override = _material
	_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_visual)

static func _make_ribbons() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for strand in 4:
		for i in 32:
			var y0 := float(i) / 32.0
			var y1 := float(i + 1) / 32.0
			for v: Vector2 in [Vector2(0, y0), Vector2(1, y0), Vector2(1, y1), Vector2(0, y0), Vector2(1, y1), Vector2(0, y1)]:
				surface.set_uv(v)
				surface.set_color(Color(float(strand) / 3.0, 0, 0, 1))
				var across := v.x * 2.0 - 1.0
				surface.add_vertex(Vector3(across, v.y, 0))
	return surface.commit()

func configure(color: Color, beam_width := 0.65) -> void:
	width = beam_width
	_material.set_shader_parameter("tint", color)
	_material.set_shader_parameter("core_color", color.lerp(Color.WHITE, 0.8))

func set_endpoints(from: Vector3, to: Vector3) -> void:
	var offset := to - from
	var length := offset.length()
	visible = length > 0.01
	if not visible: return
	var axis := offset / length
	var helper := Vector3.RIGHT if absf(axis.dot(Vector3.UP)) > 0.98 else Vector3.UP
	var x := helper.cross(axis).normalized()
	global_transform = Transform3D(Basis(x * width, axis * length, x.cross(axis).normalized() * width), from)

func set_intensity(value: float) -> void:
	_material.set_shader_parameter("intensity", value)
