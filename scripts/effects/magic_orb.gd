class_name MagicOrb
extends Node3D
## A shot of pure magic (wand shots, spell bolts, magic touches on arrows and
## tridents), after the energy-ball concept art: a ball of energy with a rim,
## an inner swirl and a star-bright core in its element's look
## (magic_orb.gdshader), a soft halo, a turning star flare, a ragged
## streaming tail along its flight (magic_tail.gdshader), a trail of sparkles
## and, for special items, its own light. Fire shots are FireFX fireballs.
## burst() is its impact: flash, shockwave, sparks, light.

enum Element { ARCANE, FROST, STORM, VOID, HOLY, NATURE, VENOM, BLOOD, FIRE }

const ORB := preload("res://shaders/magic_orb.gdshader")
const TAIL := preload("res://shaders/magic_tail.gdshader")
const SPARK := preload("res://shaders/hazard_spark.gdshader")
const SHOCKWAVE := preload("res://shaders/hazard_shockwave.gdshader")
const LIGHTS_MAX := 8

static var _lights := 0

var color_a := Color(0.4, 0.7, 1.0)
var color_b := Color(0.85, 0.95, 1.0)
var element := Element.ARCANE
var size := 0.3
var _tail_mat: ShaderMaterial
var _tail: MeshInstance3D
var _flare: MeshInstance3D
var _last := Vector3.INF
var _speed := 0.0
var _light: OmniLight3D


static func shows() -> bool:
	return not Net.is_server() and DisplayServer.get_name() != "headless"


## An item's element, from its name.
static func element_of(item: Item) -> int:
	if item == null: return Element.ARCANE
	var id := item.id.to_lower()
	for pair: Array in [[["fire", "dragon", "ember", "cinder", "satan", "lava", "pyre", "flame", "cindrella"], Element.FIRE],
			[["frost", "ice", "winter", "barrow", "rime", "snow"], Element.FROST],
			[["storm", "filament", "spindle", "spark", "thunder"], Element.STORM],
			[["void", "blue", "eclipse", "hollow", "dark", "night", "unmade", "requiem"], Element.VOID],
			[["divine", "holy", "sun", "golden", "gold", "silver", "prism"], Element.HOLY],
			[["mycelium", "spore", "jade", "fallenwood", "root", "bloom", "leaf"], Element.NATURE],
			[["venom", "poison", "toxic"], Element.VENOM],
			[["blood", "madness", "rose"], Element.BLOOD]]:
		for key: String in pair[0]:
			if key in id: return int(pair[1])
	return Element.ARCANE


## A magic shot's look for an item (its projectile colours and element).
static func for_item(item: Item, p_size := 0.3, lit := false) -> Node3D:
	var p: Dictionary = item.projectile if item else {}
	var a: Color = p.get("color", Color(0.5, 0.75, 1.0))
	var b: Color = p.get("color2", a.lerp(Color.WHITE, 0.55))
	var el := element_of(item)
	if el == Element.FIRE: return FireFX.fireball(p_size * 1.1)
	return make(a, b, el, p_size, lit)


static func make(a: Color, b: Color, p_element: int, p_size := 0.3, lit := false) -> MagicOrb:
	var orb := MagicOrb.new()
	orb.color_a = a
	orb.color_b = b.lerp(Color.WHITE, 0.2)
	orb.element = p_element
	orb.size = p_size
	if shows(): orb._build(lit)
	return orb


func _build(lit: bool) -> void:
	var seed_value := randf() * 50.0
	var sphere := SphereMesh.new()
	sphere.radius = size
	sphere.height = size * 2.0
	sphere.radial_segments = 20
	sphere.rings = 10
	var m := ShaderMaterial.new()
	m.shader = ORB
	m.set_shader_parameter("color_a", color_a)
	m.set_shader_parameter("color_b", color_b)
	m.set_shader_parameter("element", element)
	m.set_shader_parameter("seed", seed_value)
	var ball := MeshInstance3D.new()
	ball.mesh = sphere
	ball.material_override = m
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ball)
	_billboard(size * 4.2, color_a, 1.2)  # the soft halo
	_flare = _billboard(size * 3.2, color_b, 3.5)  # the star
	var quad := QuadMesh.new()
	quad.size = Vector2(size * 2.6, size * 9.0)
	quad.center_offset = Vector3(0, size * 4.3, 0)
	_tail_mat = ShaderMaterial.new()
	_tail_mat.shader = TAIL
	_tail_mat.set_shader_parameter("color_a", color_a)
	_tail_mat.set_shader_parameter("color_b", color_b)
	_tail_mat.set_shader_parameter("seed", seed_value)
	_tail = MeshInstance3D.new()
	_tail.mesh = quad
	_tail.material_override = _tail_mat
	_tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tail.visible = false
	add_child(_tail)
	var trail := _sparkles(24, 0.55, size)
	trail.local_coords = false
	trail.emitting = true
	if lit and _lights < LIGHTS_MAX:
		_lights += 1
		_light = OmniLight3D.new()
		_light.light_color = color_a.lerp(Color.WHITE, 0.3)
		_light.light_energy = 1.6
		_light.omni_range = 3.0 + size * 6.0
		add_child(_light)
		tree_exiting.connect(func() -> void: _lights -= 1)


func _billboard(diameter: float, tint: Color, hot: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * diameter
	var m := ShaderMaterial.new()
	m.shader = SPARK
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("hot", hot)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _sparkles(amount: int, life: float, s: float) -> GPUParticles3D:
	var m := ShaderMaterial.new()
	m.shader = SPARK
	m.set_shader_parameter("tint", color_b)
	m.set_shader_parameter("hot", 3.0)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * maxf(0.05, s * 0.35)
	quad.material = m
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = s * 0.7
	pm.spread = 180.0
	pm.initial_velocity_min = 0.3
	pm.initial_velocity_max = 1.2
	pm.gravity = Vector3.ZERO
	pm.damping_min = 1.0
	pm.damping_max = 2.0
	pm.scale_min = 0.4
	pm.scale_max = 1.2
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
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-6, -6, -6), Vector3(12, 12, 12))
	add_child(p)
	return p


func _process(delta: float) -> void:
	if _flare: _flare.rotate_object_local(Vector3.FORWARD, delta * 3.0)
	if _tail_mat == null: return
	var here := global_position
	if _last.is_finite() and delta > 0.0:
		var move := here - _last
		_speed = lerpf(_speed, move.length() / delta, minf(1.0, delta * 12.0))
		if move.length() > 0.0001: _tail_mat.set_shader_parameter("axis", -move.normalized())
	_last = here
	_tail.visible = _speed > 1.0
	_tail.scale = Vector3(1.0, clampf(_speed * 0.05, 0.3, 1.3), 1.0)


## Where a magic shot lands: a flash, a shockwave ring, a spray of sparks and a
## quick light, in the shot's colours. Fire bursts into flame (FireFX).
static func burst(parent: Node, pos: Vector3, a: Color, b: Color, p_element: int, p_size := 0.3) -> void:
	if not shows() or not is_instance_valid(parent) or not parent.is_inside_tree(): return
	if p_element == Element.FIRE:
		FireFX.explode(parent, pos, maxf(0.6, p_size * 3.0))
		return
	var fx := MagicOrb.new()
	fx.color_a = a
	fx.color_b = b
	fx.size = p_size
	parent.add_child(fx)
	fx.global_position = pos
	var flash := fx._billboard(p_size * 6.0, b, 5.0)
	var ring_mat := ShaderMaterial.new()
	ring_mat.shader = SHOCKWAVE
	ring_mat.set_shader_parameter("tint", a)
	ring_mat.set_shader_parameter("thickness", 0.07)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * p_size * 9.0
	var ring := MeshInstance3D.new()
	ring.mesh = quad
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.add_child(ring)
	var cam := fx.get_viewport().get_camera_3d()
	if cam: ring.look_at(cam.global_position)
	var sparks := fx._sparkles(26, 0.45, p_size)
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	var pm := sparks.process_material as ParticleProcessMaterial
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 8.0
	pm.gravity = Vector3(0, -6.0, 0)
	sparks.local_coords = false
	sparks.emitting = true
	var tween := fx.create_tween().set_parallel()
	tween.tween_property(flash, "scale", Vector3.ONE * 0.1, 0.25).from(Vector3.ONE)
	tween.tween_method(func(v: float) -> void: ring_mat.set_shader_parameter("wave", v), 0.2, 0.85, 0.3).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(v: float) -> void: ring_mat.set_shader_parameter("intensity", v), 1.4, 0.0, 0.3)
	if _lights < LIGHTS_MAX:
		_lights += 1
		var light := OmniLight3D.new()
		light.light_color = a.lerp(Color.WHITE, 0.3)
		light.light_energy = 2.5
		light.omni_range = 3.0 + p_size * 6.0
		fx.add_child(light)
		tween.tween_property(light, "light_energy", 0.0, 0.3)
		fx.tree_exiting.connect(func() -> void: _lights -= 1)
	fx.get_tree().create_timer(0.8).timeout.connect(fx.queue_free)
