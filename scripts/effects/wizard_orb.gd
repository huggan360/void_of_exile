class_name WizardOrb
extends Node3D
## A wizard's orb: a frosted-glass sphere (the Frosted Glass pack,
## assets/BinbunVFX_Vol2/FrostedGlass) round a glowing heart, a soft light and
## a few sparkles drifting in it. On altars, pedestals and lantern posts round
## the world. The glass reads the screen, so it is only drawn within NEAR metres
## (past it a plain glowing sphere stands in); clients only.

const NEAR := 90.0
const GLASS := preload("res://assets/BinbunVFX_Vol2/FrostedGlass/effects/frosted_basic/frosted_basic_02.tres")

var radius := 0.6
var glass_tint := Color(0.8, 0.7, 1.0)
var heart := Color(1.0, 0.8, 0.4)
var _core: MeshInstance3D
var _t := randf() * 10.0


static func make(p_radius: float, p_glass: Color, p_heart: Color, light := true) -> WizardOrb:
	var orb := WizardOrb.new()
	orb.radius = p_radius
	orb.glass_tint = p_glass
	orb.heart = p_heart
	if light and FireFX.shows():
		var l := OmniLight3D.new()
		l.light_color = p_heart.lerp(p_glass, 0.4)
		l.omni_range = p_radius * 9.0
		l.light_energy = 1.2
		l.shadow_enabled = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 60.0
		l.distance_fade_length = 20.0
		orb.add_child(l)
	return orb


func _ready() -> void:
	if not FireFX.shows(): return
	var glass := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 40
	s.rings = 20
	glass.mesh = s
	var m := GLASS.duplicate() as ShaderMaterial
	m.set_shader_parameter("color", glass_tint)
	m.set_shader_parameter("rim_color", glass_tint.lerp(Color.WHITE, 0.6))
	m.set_shader_parameter("rim_amount", 0.45)
	glass.material_override = m
	glass.visibility_range_end = NEAR
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glass)
	# Far away: a plain glowing ball in its place.
	var far := MeshInstance3D.new()
	far.mesh = s
	var fm := StandardMaterial3D.new()
	fm.albedo_color = glass_tint
	fm.emission_enabled = true
	fm.emission = heart.lerp(glass_tint, 0.5)
	fm.emission_energy_multiplier = 1.5
	far.material_override = fm
	far.visibility_range_begin = NEAR
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(far)
	_core = MeshInstance3D.new()
	var cs := SphereMesh.new()
	cs.radius = radius * 0.38
	cs.height = radius * 0.76
	_core.mesh = cs
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.albedo_color = heart * 3.0
	_core.material_override = cm
	_core.visibility_range_end = NEAR
	add_child(_core)
	var sparks := GPUParticles3D.new()
	sparks.amount = 18
	sparks.lifetime = 2.5
	sparks.visibility_range_end = NEAR * 0.6
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius * 0.75
	pm.gravity = Vector3.ZERO
	pm.orbit_velocity_min = 0.1
	pm.orbit_velocity_max = 0.25
	pm.color = heart.lerp(Color.WHITE, 0.4)
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	sparks.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2.ONE * radius * 0.08
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.vertex_color_use_as_albedo = true
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = qm
	sparks.draw_pass_1 = q
	add_child(sparks)


func _process(delta: float) -> void:
	if _core == null: return
	_t += delta
	_core.scale = Vector3.ONE * (0.9 + 0.12 * sin(_t * 2.3))
