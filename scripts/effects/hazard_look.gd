class_name HazardLook
extends Node3D
## How a boss's ground attack looks; BossHazards decides what it does and when.
## Every hazard speaks one language (shaders/hazard_ground.gdshader):
##   blast circle   - a magic circle (runes, a hexagram); a charge sweeps out
##                    and ignites it, and it goes off when it reaches the rim.
##                    Embers flicker inside when it will leave burning ground.
##   beam lane      - rune bands on its edges; arrows and a fill run the way it
##                    fires, from a standing magic circle at its emitter.
##   burning ground - churning glow and rising embers: stay out.
##   marker         - a dashed turning ring: harmless, only shows a place.
## Firing is a real effect: a light pillar, a shockwave and sparks for a
## blast, a white-hot beam for a lane. Nothing here hurts anyone, and a
## headless server builds no visuals at all.

enum Style { BLAST, BEAM, BURNING, MARKER, ALARM }

const GROUND := preload("res://shaders/hazard_ground.gdshader")
const BEAM := preload("res://shaders/hazard_beam.gdshader")
const PILLAR := preload("res://shaders/hazard_pillar.gdshader")
const SHOCKWAVE := preload("res://shaders/hazard_shockwave.gdshader")
const SPARK := preload("res://shaders/hazard_spark.gdshader")
const SIGIL := preload("res://shaders/hazard_sigil.gdshader")
const LIGHTS_MAX := 4  # flash lights alive at once (a field of blasts shares them)
const BEAM_FLASH := 0.15
const BEAM_HEIGHT := 1.1  # a laser burns at chest height, above the floor
const FADE := 0.25

static var _lights := 0

var color := Color.WHITE
var _mat: ShaderMaterial
var _beams: Array[ShaderMaterial] = []
var _flare: ShaderMaterial
var _burn := 0.0
var _burn_total := 0.0
var _life := -1.0
var _life_total := 0.0
var _width := 1.0
var _length := 1.0
var _height := 0.0


static func shows() -> bool:
	return not Net.is_server() and DisplayServer.get_name() != "headless"


## A circle on the floor: Style.BLAST (lingers: it leaves burning ground) or Style.MARKER.
static func circle(radius: float, p_color: Color, style := Style.BLAST, lingers := false) -> HazardLook:
	var look := HazardLook.new()
	look.color = p_color
	if not shows(): return look
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.08
	look._decal(plane, 0, style)
	look._mat.set_shader_parameter("radius", radius)
	look._mat.set_shader_parameter("lingers", 1.0 if lingers else 0.0)
	look._mat.set_shader_parameter("spin", 1.0 if randf() < 0.5 else -1.0)
	return look


## A strip `length` long along the node's -Z (look_at it where it fires).
## height > 0: it rises as a curtain wall when it fires. alarm: the whole lane pulses.
static func lane(width: float, length: float, p_color: Color, height := 0.0, alarm := false) -> HazardLook:
	var look := HazardLook.new()
	look.color = p_color
	look._width = width
	look._length = length
	look._height = height
	if not shows(): return look
	var plane := PlaneMesh.new()
	plane.size = Vector2(width, length)
	look._decal(plane, 1, Style.ALARM if alarm else Style.BEAM)
	look._mat.set_shader_parameter("lane_size", Vector2(width, length))
	return look


## Burning ground left by a blast: lasts `seconds`, fading out at the end.
static func burning(radius: float, p_color: Color, seconds: float) -> HazardLook:
	var look := circle(radius, p_color, Style.BURNING)
	look._life = seconds
	look._life_total = seconds
	if shows():
		var embers := look._sparks(maxi(10, int(radius * 7.0)), 1.4, false)
		var pm := embers.process_material as ParticleProcessMaterial
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(radius * 0.7, 0.05, radius * 0.7)
		pm.initial_velocity_min = 0.6
		pm.initial_velocity_max = 1.8
		pm.gravity = Vector3(0, 0.4, 0)
		embers.one_shot = false
		embers.explosiveness = 0.0
		embers.emitting = true
	return look


## A blast goes off at `pos`: a column of light, a shockwave and sparks.
## shards: a harder burst of sparks thrown high.
static func blast(parent: Node, pos: Vector3, radius: float, p_color: Color, shards := false) -> void:
	if not shows() or not is_instance_valid(parent) or not parent.is_inside_tree(): return
	var fx := HazardLook.new()
	fx.color = p_color
	parent.add_child(fx)
	fx.global_position = pos
	fx._blast(radius, shards)


## Warning progress, 0 when it appears to 1 when it fires.
func warn(k: float) -> void:
	if _mat: _mat.set_shader_parameter("progress", clampf(k, 0.0, 1.0))


## A lane fires: the beam burns for `seconds`. beam = false (a lane that only
## marks where something else strikes, like Morgrave's bolt volleys): it keeps
## pulsing as a danger floor instead, with no laser.
func fire(seconds: float, beam := true) -> void:
	_burn = 0.0
	_burn_total = maxf(seconds, 0.05)
	if not _mat: return
	if not beam:
		_mat.set_shader_parameter("progress", 1.0)
		return
	_mat.set_shader_parameter("fired", 1.0)  # the floor under it glows scorched
	if _height > 0.0:
		# A curtain: a wall of light standing on the lane.
		var wall := _beam_sheet(Vector2(_length, _height), true)
		wall.position.y = _height * 0.5
		wall.basis = Basis(Vector3.UP, PI * 0.5)
		return
	# A plasma laser at chest height: two crossed sheets read as a tube from any
	# angle, with a flaring emitter at the end it fires from.
	var thick := clampf(_width * 0.8, 0.45, 1.6)
	var upright := _beam_sheet(Vector2(_length, thick), false)
	upright.position.y = BEAM_HEIGHT
	upright.basis = Basis(Vector3.UP, PI * 0.5)
	var flat := _beam_sheet(Vector2(_length, thick), false)
	flat.position.y = BEAM_HEIGHT
	flat.basis = Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5)
	# The magic circle it fires from, standing across the beam.
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * thick * 3.2
	_flare = ShaderMaterial.new()
	_flare.shader = SIGIL
	_flare.set_shader_parameter("tint", color)
	var flare := MeshInstance3D.new()
	flare.mesh = quad
	flare.material_override = _flare
	flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flare.position = Vector3(0, BEAM_HEIGHT, _length * 0.5)
	add_child(flare)
	_flash_light(maxf(_width, 2.0) * 2.0, 0.2, 3.0)


func _process(delta: float) -> void:
	if _burn_total > 0.0:
		_burn += delta
		var k := 1.0 + 1.4 * (1.0 - smoothstep(0.0, BEAM_FLASH, _burn))
		k *= 1.0 - smoothstep(_burn_total - FADE, _burn_total, _burn)
		for m in _beams: m.set_shader_parameter("intensity", k)
		if _flare: _flare.set_shader_parameter("intensity", k * (0.85 + 0.15 * sin(_burn * 40.0)))
		if _mat: _mat.set_shader_parameter("fade", clampf(k, 0.0, 1.0))
	if _life >= 0.0:
		_life -= delta
		if _mat: _mat.set_shader_parameter("fade", smoothstep(0.0, FADE * 2.0, _life) * smoothstep(0.0, FADE, _life_total - _life))


func _decal(plane: PlaneMesh, shape: int, style: int) -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = GROUND
	_mat.set_shader_parameter("tint", color)
	_mat.set_shader_parameter("shape", shape)
	_mat.set_shader_parameter("style", style)
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.sorting_offset = 0.5
	add_child(mi)


func _beam_sheet(size: Vector2, curtain: bool) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	var m := ShaderMaterial.new()
	m.shader = BEAM
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("length_m", size.x)
	m.set_shader_parameter("soft_top", 1.0 if curtain else 0.0)
	m.set_shader_parameter("intensity", 2.4)
	_beams.append(m)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _blast(radius: float, shards: bool) -> void:
	# The magic circle flares white-hot and swells as it goes off.
	var sigil := HazardLook.circle(radius, color)
	add_child(sigil)
	sigil.position.y = 0.02
	sigil.warn(1.0)
	var sigil_mat := sigil._mat
	var swell := create_tween().set_parallel()
	swell.tween_method(func(v: float) -> void: sigil_mat.set_shader_parameter("flash", v), 1.0, 0.0, 0.4)
	swell.tween_method(func(v: float) -> void: sigil_mat.set_shader_parameter("fade", v), 1.0, 0.0, 0.5).set_ease(Tween.EASE_IN)
	swell.tween_property(sigil, "scale", Vector3(1.22, 1.0, 1.22), 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	# The column of light.
	var tall := clampf(radius * 2.2, 4.0, 10.0)
	var tube := CylinderMesh.new()
	tube.top_radius = radius * 0.8
	tube.bottom_radius = radius * 0.9
	tube.height = tall
	tube.cap_top = false
	tube.cap_bottom = false
	tube.radial_segments = 28
	tube.rings = 1
	var pillar_mat := ShaderMaterial.new()
	pillar_mat.shader = PILLAR
	pillar_mat.set_shader_parameter("tint", color)
	pillar_mat.set_shader_parameter("height", tall)
	var pillar := MeshInstance3D.new()
	pillar.mesh = tube
	pillar.material_override = pillar_mat
	pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pillar.position.y = tall * 0.5
	add_child(pillar)
	# The shockwave along the floor.
	var ring_mat := ShaderMaterial.new()
	ring_mat.shader = SHOCKWAVE
	ring_mat.set_shader_parameter("tint", color)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 3.0  # the wave stops at 0.85 of it: about 1.3 x the blast
	var ring := MeshInstance3D.new()
	ring.mesh = plane
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.07
	add_child(ring)
	var sparks := _sparks(clampi(int(radius * (16.0 if shards else 10.0)), 16, 72), 0.8, shards)
	(sparks.process_material as ParticleProcessMaterial).emission_sphere_radius = radius * 0.7
	sparks.emitting = true
	_flash_light(radius * 2.6 + 2.0, 0.3, 5.0)
	var tween := create_tween().set_parallel()
	tween.tween_method(func(v: float) -> void: pillar_mat.set_shader_parameter("intensity", v), 2.6, 0.0, 0.5).set_ease(Tween.EASE_OUT)
	tween.tween_property(pillar, "scale", Vector3(1.15, 1.0, 1.15), 0.5).from(Vector3(0.55, 0.6, 0.55)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	ring_mat.set_shader_parameter("thickness", 0.05)
	tween.tween_method(func(v: float) -> void: ring_mat.set_shader_parameter("wave", v), 0.35, 0.85, 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_method(func(v: float) -> void: ring_mat.set_shader_parameter("intensity", v), 1.4, 0.0, 0.45)
	get_tree().create_timer(1.2).timeout.connect(queue_free)


func _sparks(amount: int, life: float, shards: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.92
	p.emitting = false
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 1.0
	pm.direction = Vector3.UP
	pm.spread = 30.0 if shards else 45.0
	pm.initial_velocity_min = 7.0 if shards else 4.0
	pm.initial_velocity_max = 14.0 if shards else 9.0
	pm.gravity = Vector3(0, -18.0, 0)
	pm.damping_min = 1.0
	pm.damping_max = 3.0
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.12, 0.45) if shards else Vector2(0.18, 0.18)
	var m := ShaderMaterial.new()
	m.shader = SPARK
	m.set_shader_parameter("tint", color)
	quad.material = m
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-12, -2, -12), Vector3(24, 16, 24))
	add_child(p)
	return p


func _flash_light(reach: float, seconds: float, energy: float) -> void:
	if _lights >= LIGHTS_MAX: return
	_lights += 1
	var light := OmniLight3D.new()
	light.light_color = color.lightened(0.2)
	light.omni_range = reach
	light.light_energy = energy
	light.shadow_enabled = false
	light.position.y = 1.2
	add_child(light)
	var tween := create_tween()
	tween.tween_property(light, "light_energy", 0.0, seconds).set_ease(Tween.EASE_OUT)
	tween.finished.connect(func() -> void:
		_lights -= 1
		light.queue_free())
	# A light freed with its blast still gives its place back.
	light.tree_exiting.connect(func() -> void: if tween.is_valid() and tween.is_running(): _lights -= 1)
