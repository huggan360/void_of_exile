class_name MagicBeam
extends Node3D
## A plasma beam (hold-Space beam spells, wisp bolts), built in layers after
## the concept art: a white-hot core pulsing with power (plasma_beam_core), a
## ragged sheath of twisting plasma with lightning crackling through it
## (plasma_beam_outer), the air round it bent and dragged along
## (beam_warp), whirling rings and a flare at the caster's hands, and at the
## far end a ragged crown of light with sparks spraying back and a light.
## It runs out from the caster when it opens. Visual only; callers hit things.
##   configure(color, width); set_endpoints(from, to) every frame; set_intensity(0..1)

const CORE := preload("res://shaders/plasma_beam_core.gdshader")
const OUTER := preload("res://shaders/plasma_beam_outer.gdshader")
const WARP := preload("res://shaders/beam_warp.gdshader")
const SWIRL := preload("res://shaders/swirl_ring.gdshader")
const CROWN := preload("res://shaders/beam_crown.gdshader")
const SPARK := preload("res://shaders/hazard_spark.gdshader")
const OPEN_TIME := 0.18

var width := 0.65
var color := Color(0.4, 0.8, 1.0)
var _intensity := 1.0
var _open := 0.0
var _length := 1.0
var _built := false
var _stretch: Node3D
var _beam_mats: Array[ShaderMaterial] = []
var _glow_mats: Array[ShaderMaterial] = []
var _core: MeshInstance3D
var _outer: MeshInstance3D
var _warp: MeshInstance3D
var _swirls: Array[MeshInstance3D] = []
var _crown: MeshInstance3D
var _flare: MeshInstance3D
var _flow: GPUParticles3D
var _splash: GPUParticles3D
var _light_from: OmniLight3D
var _light_to: OmniLight3D


func _ready() -> void:
	if Net.is_server(): return
	_build()


func configure(p_color: Color, beam_width := 0.65) -> void:
	color = p_color
	width = beam_width
	if _built: _paint()


func set_endpoints(from: Vector3, to: Vector3) -> void:
	var offset := to - from
	_length = offset.length()
	visible = _length > 0.01
	if not visible or not is_inside_tree(): return
	var axis := offset / _length
	var helper := Vector3.RIGHT if absf(axis.dot(Vector3.UP)) > 0.98 else Vector3.UP
	var x := helper.cross(axis).normalized()
	global_transform = Transform3D(Basis(x, axis, x.cross(axis).normalized()), from)
	if _built: _shape()


func set_intensity(value: float) -> void:
	_intensity = value
	if _built: _paint_intensity()


func _process(delta: float) -> void:
	if not _built: return
	_open = minf(1.0, _open + delta / OPEN_TIME) if _intensity > 0.05 else maxf(0.0, _open - delta / OPEN_TIME)
	for m in _beam_mats: m.set_shader_parameter("open", ease(_open, 0.5))
	for k in _swirls.size():
		var ring := _swirls[k]
		ring.rotate_object_local(Vector3.UP, delta * (4.0 + k * 2.5) * (1.0 if k % 2 == 0 else -1.0))
	var flicker := 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.05)
	_light_from.light_energy = 2.5 * _intensity * flicker
	_light_to.light_energy = 3.0 * _intensity * flicker * float(_open > 0.95)


func _build() -> void:
	_built = true
	_stretch = Node3D.new()
	add_child(_stretch)
	_core = _tube(CORE, 0.32, 12)
	_outer = _tube(OUTER, 1.0, 24)
	_warp = _tube(WARP, 1.7, 16)
	for k in 3:
		var torus := TorusMesh.new()
		torus.inner_radius = 0.92
		torus.outer_radius = 1.0
		torus.rings = 64
		torus.ring_segments = 6
		var m := _mat(SWIRL, _glow_mats)
		m.set_shader_parameter("seed", float(k) * 0.37)
		m.set_shader_parameter("arcs", 1.0 + k)
		m.set_shader_parameter("spin", 6.0 + k * 3.0)
		var ring := MeshInstance3D.new()
		ring.mesh = torus
		ring.material_override = m
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		_swirls.append(ring)
	_flare = _billboard(SPARK, 1.0)
	_crown = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_crown.mesh = quad
	_crown.material_override = _mat(CROWN, _glow_mats)
	_crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_crown)
	_flow = _sparks(40, 0.45, false)
	_splash = _sparks(30, 0.4, true)
	_light_from = OmniLight3D.new()
	_light_from.omni_range = 5.0
	add_child(_light_from)
	_light_to = OmniLight3D.new()
	_light_to.omni_range = 5.0
	add_child(_light_to)
	_paint()
	_paint_intensity()
	_shape()


func _tube(shader: Shader, radius: float, sides: int) -> MeshInstance3D:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5 * radius
	cyl.bottom_radius = 0.5 * radius
	cyl.height = 1.0
	cyl.radial_segments = sides
	cyl.rings = 48
	cyl.cap_top = false
	cyl.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.material_override = _mat(shader, _beam_mats)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stretch.add_child(mi)
	return mi


func _mat(shader: Shader, into: Array[ShaderMaterial]) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	into.append(m)
	return m


func _billboard(shader: Shader, size: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = _mat(shader, _glow_mats)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _sparks(amount: int, life: float, splash: bool) -> GPUParticles3D:
	var m := _mat(SPARK, _glow_mats)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.08
	quad.material = m
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE if splash else ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_sphere_radius = 0.2
	pm.direction = Vector3.DOWN if splash else Vector3.UP
	pm.spread = 70.0 if splash else 8.0
	pm.initial_velocity_min = 3.0 if splash else 8.0
	pm.initial_velocity_max = 8.0 if splash else 16.0
	pm.gravity = Vector3.ZERO
	pm.damping_min = 3.0
	pm.damping_max = 6.0
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = quad
	p.amount = amount
	p.lifetime = life
	p.local_coords = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 40, 6))
	add_child(p)
	return p


func _paint() -> void:
	var bright := color.lerp(Color.WHITE, 0.75)
	var deep := Color(color.r * 0.25, color.g * 0.25, color.b * 0.25)
	for m in _beam_mats + _glow_mats:
		m.set_shader_parameter("primary_color", bright if m.shader == OUTER else color)
		m.set_shader_parameter("secondary_color", color)
		m.set_shader_parameter("tertiary_color", deep)
		m.set_shader_parameter("ring_color", color)
		m.set_shader_parameter("tint", color)
	_light_from.light_color = color.lerp(Color.WHITE, 0.3)
	_light_to.light_color = color.lerp(Color.WHITE, 0.3)


func _paint_intensity() -> void:
	for m in _beam_mats + _glow_mats: m.set_shader_parameter("intensity", _intensity)
	for m in _glow_mats: m.set_shader_parameter("hot", 3.0 * _intensity)
	_flow.emitting = _intensity > 0.2
	_splash.emitting = _intensity > 0.2


## Stretches the tubes over the length and places the rings, flare and crown.
func _shape() -> void:
	var w := width
	_stretch.scale = Vector3(w, _length, w)
	_stretch.position = Vector3(0, _length * 0.5, 0)
	for m in _beam_mats: m.set_shader_parameter("beam_length", _length)
	for k in _swirls.size():
		var ring := _swirls[k]
		var size := w * (1.3 + k * 0.45)
		ring.position = Vector3(0, 0.25 + k * 0.32, 0)
		ring.scale = Vector3(size, size, size)
		ring.basis = Basis(Vector3.RIGHT, 0.15 * (k - 1)).scaled(Vector3.ONE * size)
	_flare.scale = Vector3.ONE * w * 3.2
	_crown.position = Vector3(0, _length, 0)
	_crown.scale = Vector3.ONE * w * 2.8
	_crown.basis = Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3.ONE * w * 2.8)
	var box := _flow.process_material as ParticleProcessMaterial
	box.emission_box_extents = Vector3(w * 0.4, _length * 0.45, w * 0.4)
	_flow.position = Vector3(0, _length * 0.5, 0)
	_splash.position = Vector3(0, _length, 0)
	_light_to.position = Vector3(0, _length - 0.3, 0)
