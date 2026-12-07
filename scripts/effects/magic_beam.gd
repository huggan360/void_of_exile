class_name MagicBeam
extends Node3D
## A beam of magic fire from the caster's hand to what it hits, in the spell's
## colour, for steering spell beams, dragon breath and boss lanes. Damage and
## MP belong to SpellActions; this node only draws.
##   fire       - an open tube of flowing flame (shaders/fire_beam.gdshader)
##                that bursts out of the hand and frays into tongues at the
##                far end, with a thinner white-hot tube inside it. No ball
##                at either end.
##   swings     - Battle FX swing arcs (BattleFX/shader/swing.gdshader) that
##                wind round the beam and ride along it.
##   embers     - sparks streaming out of the hand along the beam.
##   space warp - a swirling lens at the hand that bends the world behind it
##                (SpaceWarp), shockwaves of bent light pulsing out of it, and
##                a bigger one when the beam opens.
## Shown again after hide(), it opens again with a fresh shockwave.

const FIRE := preload("res://shaders/fire_beam.gdshader")
const SWING := preload("res://assets/BinbunVFX_Vol2/BattleFX/shader/swing.gdshader")
const OPEN_TIME := 0.16
const SWINGS := 4
const SWING_TRAVEL := 0.9  # seconds a swing takes to ride the whole beam
const PULSE_EVERY := 0.55
const EMBER_SPEED := 10.0
const LENS_AHEAD := 0.55  # metres along the beam where space bends

static var _ember_tex: GradientTexture2D

static var _swing_noise: NoiseTexture2D

var width := 0.65
var color := Color(0.1, 0.55, 1.0)
var _intensity := 1.0
var _open := 0.0
var _length := 0.0
var _from := Vector3.ZERO
var _to := Vector3.FORWARD
var _built := false
var _painted := Color(0, 0, 0, 0)
var _painted_width := -1.0
var _tubes: Array[MeshInstance3D] = []
var _tube_mats: Array[ShaderMaterial] = []
var _swings: Array[MeshInstance3D] = []
var _swing_mats: Array[ShaderMaterial] = []
var _swing_phase: Array[float] = []
var _swing_roll: Array[float] = []
var _embers: GPUParticles3D
var _ember_mat: StandardMaterial3D
var _lens: SpaceWarp
var _lights: Array[OmniLight3D] = []
var _pulse := 0.0
var _time := 0.0


func _ready() -> void:
	if not BinbunFX.shows(): return
	_built = true
	for hot in [false, true]:
		var mat := ShaderMaterial.new()
		mat.shader = FIRE
		mat.set_shader_parameter("open", 0.0)
		if hot:  # the white-hot heart: thinner, calmer, faster
			mat.set_shader_parameter("wobble", 0.15)
			mat.set_shader_parameter("flow", 11.0)
		var tube := CylinderMesh.new()
		tube.top_radius = 1.0
		tube.bottom_radius = 1.0
		tube.height = 1.0
		tube.radial_segments = 24
		tube.rings = 40
		tube.cap_top = false
		tube.cap_bottom = false
		var mi := MeshInstance3D.new()
		mi.mesh = tube
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 70.0
		add_child(mi)
		_tubes.append(mi)
		_tube_mats.append(mat)
	if _swing_noise == null:
		var source := FastNoiseLite.new()
		source.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		source.frequency = 0.008
		source.fractal_type = FastNoiseLite.FRACTAL_RIDGED
		source.fractal_octaves = 2
		source.domain_warp_enabled = true
		source.domain_warp_amplitude = 20.0
		_swing_noise = NoiseTexture2D.new()
		_swing_noise.noise = source
		_swing_noise.seamless = true
		_swing_noise.generate_mipmaps = false
	for i in SWINGS:
		var mat := ShaderMaterial.new()
		mat.shader = SWING
		mat.set_shader_parameter("noise_texture", _swing_noise)
		mat.set_shader_parameter("noise_scale", Vector2(1, 2))
		mat.set_shader_parameter("noise_scroll", Vector2(0.8, 0))
		mat.set_shader_parameter("noise_shape", 1.0)
		mat.set_shader_parameter("swing_center", 0.9)
		mat.set_shader_parameter("edge_hardness", 0.0)
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE
		var mi := MeshInstance3D.new()
		mi.mesh = plane
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 60.0
		add_child(mi)
		_swings.append(mi)
		_swing_mats.append(mat)
		_swing_phase.append(float(i) / SWINGS)
		_swing_roll.append(randf() * TAU)
	_embers = _make_embers()
	add_child(_embers)
	if SpaceWarp.shows():
		_lens = SpaceWarp.lens(1.0, 0.3, 1.8)
		add_child(_lens)
		_lens.position = Vector3(0, 0, -LENS_AHEAD)  # on the beam just out of the hand, not on the caster
		_lens.set_strength(0.0)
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


func _notification(what: int) -> void:
	# Shown again after a pause: open afresh, with a shockwave.
	if what == NOTIFICATION_VISIBILITY_CHANGED and _built and is_visible_in_tree():
		_open = 0.0
		_pulse = 0.0


func configure(p_color: Color, beam_width := 0.65) -> void:
	color = p_color
	width = beam_width
	if _built and (color != _painted or width != _painted_width): _paint()


func _paint() -> void:
	_painted = color
	_painted_width = width
	# The spell's colour as a fire palette: dark rim, its own colour, a pale core.
	var edge := color.darkened(0.45)
	var core := color.lerp(Color.WHITE, 0.6)
	for k in _tube_mats.size():
		var m := _tube_mats[k]
		var hot := k == 1
		m.set_shader_parameter("edge_color", color if hot else edge)
		m.set_shader_parameter("fire_color", core if hot else color)
		m.set_shader_parameter("core_color", Color.WHITE if hot else core)
	for m in _swing_mats:
		m.set_shader_parameter("primary_color", core)
		m.set_shader_parameter("secondary_color", color)
		m.set_shader_parameter("tertiary_color", edge)
		m.set_shader_parameter("emission", 3.2)
	_ember_mat.albedo_color = core * 1.8
	var ramp := (_embers.process_material as ParticleProcessMaterial)
	ramp.color = Color.WHITE
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(color.r, color.g, color.b, 0.0))
	g.add_point(0.35, core)
	var gt := GradientTexture1D.new()
	gt.gradient = g
	ramp.color_ramp = gt
	(_embers.process_material as ParticleProcessMaterial).emission_sphere_radius = width * 0.18
	if _lens: _lens.scale = Vector3.ONE * width * 3.2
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
	if not _built: return
	for k in _tubes.size():
		var r := width * (0.5 if k == 0 else 0.17)
		# The tube's +Y runs forward (-Z), from the hand to the target.
		_tubes[k].basis = Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(r, _length, r))
		_tubes[k].position = Vector3(0, 0, -_length * 0.5)
		_tube_mats[k].set_shader_parameter("beam_length", _length)
	_lights[1].position = Vector3(0, 0, -_length)
	_embers.lifetime = maxf(0.15, _length / EMBER_SPEED)


func set_intensity(value: float) -> void:
	_intensity = clampf(value, 0.0, 1.0)


func _process(delta: float) -> void:
	if not _built or not visible: return
	_time += delta
	var was_closed := _open <= 0.0
	_open = move_toward(_open, 1.0 if _intensity > 0.05 else 0.0, delta / OPEN_TIME)
	var power := _intensity * smoothstep(0.0, 0.6, _open)
	for m in _tube_mats:
		m.set_shader_parameter("open", _open)
		m.set_shader_parameter("intensity", (0.75 if m == _tube_mats[1] else 0.55) * _intensity)
	_embers.emitting = power > 0.3
	for light in _lights: light.light_energy = power * 1.6
	_ride_swings(delta, power)
	# The hand bends space: a swirling lens, a shockwave as the beam opens and
	# smaller ones pulsing out while it burns.
	if _lens: _lens.set_strength(power * (0.85 + 0.15 * sin(_time * 9.0)))
	if was_closed and _open > 0.0 and _intensity > 0.05:
		SpaceWarp.shockwave(self, to_global(Vector3(0, 0, -LENS_AHEAD)), width * 3.6, 0.5, false, 0.45)
		_pulse = PULSE_EVERY
	_pulse -= delta
	if _pulse <= 0.0 and power > 0.5:
		_pulse = PULSE_EVERY
		SpaceWarp.shockwave(self, to_global(Vector3(0, 0, -LENS_AHEAD)), width * 2.4, 0.45, false, 0.3)


## Each swing rides from the hand to the far end while it sweeps its arc,
## rolled round the beam, then starts again at the hand at a new angle.
func _ride_swings(delta: float, power: float) -> void:
	var reach := _length * _open
	for i in _swings.size():
		_swing_phase[i] += delta / SWING_TRAVEL
		if _swing_phase[i] >= 1.0:
			_swing_phase[i] -= 1.0
			_swing_roll[i] = randf() * TAU
		var t := _swing_phase[i]
		var size := width * lerpf(2.2, 3.2, t)
		_swing_roll[i] += delta * 7.0 * (1.0 if i % 2 == 0 else -1.0)
		var swing := _swings[i]
		swing.visible = power > 0.05 and reach > 0.5
		if not swing.visible: continue
		# The plane's normal lies along the beam; it rolls round the beam's axis.
		swing.basis = Basis(Vector3.BACK, _swing_roll[i]) * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(size, 1.0, size))
		swing.position = Vector3(0, 0, -lerpf(0.4, maxf(0.6, reach - 0.4), t))
		var m := _swing_mats[i]
		m.set_shader_parameter("swing_factor", fmod(t * 2.0, 1.0))
		# Fade in out of the hand and out before the far end.
		var fade := smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.75, 1.0, t)) * power
		m.set_shader_parameter("edge_position", lerpf(0.7, 0.04, fade))


func _make_embers() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = maxi(8, roundi(48 * SpellFX.quality()))
	p.lifetime = 0.9
	p.local_coords = true
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-2, -2, -40), Vector3(4, 4, 42))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.12
	pm.direction = Vector3(0, 0, -1)
	pm.spread = 7.0
	pm.initial_velocity_min = EMBER_SPEED * 0.85
	pm.initial_velocity_max = EMBER_SPEED * 1.1
	pm.gravity = Vector3.ZERO
	pm.radial_accel_min = 0.6
	pm.radial_accel_max = 1.6
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 2.5
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	p.process_material = pm
	_ember_mat = StandardMaterial3D.new()
	_ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ember_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ember_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ember_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_ember_mat.vertex_color_use_as_albedo = true
	_ember_mat.disable_receive_shadows = true
	if _ember_tex == null:  # a soft round spark, not a square
		_ember_tex = GradientTexture2D.new()
		_ember_tex.fill = GradientTexture2D.FILL_RADIAL
		_ember_tex.fill_from = Vector2(0.5, 0.5)
		_ember_tex.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.3, Color(1, 1, 1, 0.7))
		_ember_tex.gradient = g
		_ember_tex.width = 32
		_ember_tex.height = 32
	_ember_mat.albedo_texture = _ember_tex
	var quad := QuadMesh.new()
	quad.size = Vector2(0.13, 0.13)
	quad.material = _ember_mat
	p.draw_pass_1 = quad
	return p
