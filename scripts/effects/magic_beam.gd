class_name MagicBeam
extends Node3D
## The user's GodotBeamVFXFree pack, adapted for steering spell beams and
## boss lanes. Damage/MP are owned by SpellActions; this node only draws.
const SCENE := preload("res://assets/BinbunVFX/beam_vfx/effects/base/base_beam_vfx.tscn")
const OPEN_TIME := 0.18
static var _noise: NoiseTexture2D
var width := 0.65
var color := Color(0.1, 0.55, 1.0)
var _intensity := 1.0
var _open := 0.0
var _length := 0.0
var _effect: Node3D
var _from := Vector3.ZERO
var _to := Vector3.FORWARD
var _lights: Array[OmniLight3D] = []


func _ready() -> void:
	if not BinbunFX.shows(): return
	_effect = SCENE.instantiate()
	# The controller modifies meshes and particle settings: each beam owns them.
	for child in _effect.find_children("*", "GeometryInstance3D", true, false):
		if child.material_override: child.material_override = child.material_override.duplicate()
		child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		child.visibility_range_end = 65.0
		if child is MeshInstance3D and child.mesh: child.mesh = child.mesh.duplicate()
		if child is GPUParticles3D:
			if child.process_material: child.process_material = child.process_material.duplicate()
			if child.draw_pass_1: child.draw_pass_1 = child.draw_pass_1.duplicate()
			child.amount_ratio = SpellFX.quality()
	add_child(_effect)
	_effect.set_physics_process(false)
	if _noise == null:
		var source := FastNoiseLite.new()
		source.seed = 17
		source.frequency = 0.025
		source.fractal_octaves = 3
		source.domain_warp_enabled = true
		source.domain_warp_amplitude = 35.0
		_noise = NoiseTexture2D.new()
		_noise.width = 256
		_noise.height = 256
		_noise.noise = source
		_noise.seamless = true
	_effect.set("noise_texture", _noise)
	_effect.set("noise_twist", 2.8)
	_effect.set("scroll_speed", Vector2(-0.25, 2.0))
	_effect.set("pulse_strength", 0.035)
	_effect.set("pulse_frequency", 28.0)
	_effect.set("pulse_speed", 22.0)
	_effect.set("start_amount", 28)
	_effect.set("end_amount", 24)
	for i in 2:
		var light := OmniLight3D.new()
		light.omni_range = 4.5
		light.shadow_enabled = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = 35.0
		light.distance_fade_length = 15.0
		add_child(light)
		_lights.append(light)
	_paint()
	set_endpoints(_from, _to)
	_effect.set("open_amount", 0.0)


func configure(p_color: Color, beam_width := 0.65) -> void:
	color = p_color
	width = beam_width
	if _effect: _paint()


func _paint() -> void:
	_effect.set("primary_color", color.lerp(Color.WHITE, 0.65))
	_effect.set("secondary_color", color)
	_effect.set("tertiary_color", Color(color.r * 0.1, color.g * 0.1, color.b * 0.18))
	_effect.set("beam_radius", width * 0.22)
	_effect.set("start_radius", width * 0.5)
	_effect.set("start_flare", 1.4)
	var outer := _effect.get_node("BeamPivot/BeamScalor/BeamOuter") as MeshInstance3D
	(outer.mesh as CylinderMesh).top_radius = width * 0.52
	(outer.mesh as CylinderMesh).bottom_radius = width * 0.52
	for light in _lights: light.light_color = color


func set_endpoints(from: Vector3, to: Vector3) -> void:
	_from = from
	_to = to
	_length = from.distance_to(to)
	visible = _length > 0.01
	if not visible or not is_inside_tree(): return
	global_position = from
	var axis := from.direction_to(to)
	var up := Vector3.RIGHT if absf(axis.dot(Vector3.UP)) > 0.98 else Vector3.UP
	global_basis = Basis.looking_at(axis, up)
	if _effect:
		_effect.set("beam_length", _length)
		_effect.call("_set_shader_param", "beam_length", _length)
		_lights[1].position = Vector3(0, 0, -_length)


func set_intensity(value: float) -> void:
	_intensity = clampf(value, 0.0, 1.0)


func _process(delta: float) -> void:
	if not _effect: return
	_open = move_toward(_open, 1.0 if _intensity > 0.05 else 0.0, delta / OPEN_TIME)
	_effect.set("open_amount", _open)
	_effect.set("emission", 1.8 * _intensity)
	for light in _lights: light.light_energy = _open * _intensity * 1.5
