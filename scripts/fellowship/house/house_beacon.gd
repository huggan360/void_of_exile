class_name HouseBeacon
extends Node3D
## A soft green marker over a construction: a ring on the floor, a pale column
## of light and a small "NEW" tag. Shown over something just bought until a
## member uses it (or picks it up), and over the spots a carried construction
## can go to (HouseCarry, smaller and without the tag).

var radius := 1.0
var tag := ""
var color := Color("7dffa8")
var _ring := MeshInstance3D.new()
var _beam := MeshInstance3D.new()
var _label: Label3D
var _clock := 0.0


func _init(p_radius := 1.0, p_tag := "", p_color := Color("7dffa8")) -> void:
	radius = p_radius
	tag = p_tag
	color = p_color


func _ready() -> void:
	if Net.is_server(): return
	var torus := TorusMesh.new()
	torus.inner_radius = radius * 0.86
	torus.outer_radius = radius
	torus.rings = 40
	torus.ring_segments = 6
	_ring.mesh = torus
	_ring.position.y = 0.06
	_ring.scale = Vector3(1, 0.12, 1)
	_ring.material_override = _glow(color, 0.85)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	var column := CylinderMesh.new()
	column.top_radius = radius * 0.92
	column.bottom_radius = radius * 0.92
	column.height = 3.2 if tag != "" else 1.4
	column.cap_top = false
	column.cap_bottom = false
	column.radial_segments = 24
	_beam.mesh = column
	_beam.position.y = column.height * 0.5
	_beam.material_override = _column(color)
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)
	if tag != "":
		_label = Label3D.new()
		_label.text = tag
		_label.font = UIStyle.heading_font()
		_label.font_size = 64
		_label.pixel_size = 0.006
		_label.modulate = color.lightened(0.25)
		_label.outline_size = 12
		_label.outline_modulate = Color(0.02, 0.06, 0.03, 0.8)
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.no_depth_test = true
		_label.fixed_size = false
		_label.position.y = 2.6
		add_child(_label)


func _process(delta: float) -> void:
	_clock += delta
	var pulse := 0.5 + 0.5 * sin(_clock * 3.2)
	_ring.scale = Vector3(1.0 + pulse * 0.08, 0.12, 1.0 + pulse * 0.08)
	if _label: _label.position.y = 2.6 + sin(_clock * 2.0) * 0.08


static func _glow(c: Color, alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(c, alpha)
	mat.emission_enabled = true
	mat.emission = c
	mat.no_depth_test = false
	return mat


## A column that fades upwards (no texture: the shader does it).
static func _column(c: Color) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color;
void fragment() {
	float up = clamp(UV.y, 0.0, 1.0); // 1 at the floor
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.4);
	ALBEDO = tint.rgb;
	ALPHA = up * up * 0.32 * (1.0 - edge * 0.55);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("tint", c)
	return mat
