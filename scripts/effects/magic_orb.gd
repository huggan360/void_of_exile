class_name MagicOrb
extends Node3D
## A shot of pure magic (wand shots, spell bolts, magic touches on arrows and
## tridents), after the energy-ball concept art and Binbun's Elemental Magic
## FX: at its head a ball of energy with a rim, an inner swirl and a
## star-bright core in its element's look (magic_orb.gdshader), a soft halo and
## a turning star; laid along its flight, spheres stretched into two wobbling,
## crisp-edged flame bodies (magic_flame), a ragged tail (magic_trail) and a
## sheath of whirling spiral streaks (magic_spiral); a trail of sparkles and,
## for special items, its own light. Fire shots are FireFX fireballs.
## cast_flare() is the flash at the muzzle, burst() the impact.

enum Element { ARCANE, FROST, STORM, VOID, HOLY, NATURE, VENOM, BLOOD, FIRE }

const ORB := preload("res://shaders/magic_orb.gdshader")
const TAIL := preload("res://shaders/magic_tail.gdshader")
const FLAME := preload("res://shaders/magic_flame.gdshader")
const TRAIL := preload("res://shaders/magic_trail.gdshader")
const SPIRAL := preload("res://shaders/magic_spiral.gdshader")
const SPARK := preload("res://shaders/hazard_spark.gdshader")
const SHOCKWAVE := preload("res://shaders/hazard_shockwave.gdshader")
const LIGHTS_MAX := 8

static var _lights := 0

var color_a := Color(0.4, 0.7, 1.0)
var color_b := Color(0.85, 0.95, 1.0)
var element := Element.ARCANE
var size := 0.3
## Held on gear (a wand's tip): no flight streaks or projectile pack, which
## would drag behind the wearer as a stiff comet (GearMotion moves it instead).
var held := false
var _tail_mat: ShaderMaterial
var _tail: MeshInstance3D
var _flight: Node3D  # turned so its +Y points back along the flight
var _pack: Node3D    # a Binbun projectile scene (faces +X along the flight)

## Elements drawn with Binbun's projectile scenes: [scene, impact family].
const PACK_SHOTS := {
	Element.STORM: ["ElementalMagicFX/effects/projectile/vfx_electric_projectile_0%d.tscn", ["ElectricFX/effects/impact/vfx_impact_lightning_0%d.tscn", 4]],
	Element.NATURE: ["ElementalMagicFX/effects/projectile/vfx_nature_projectile_0%d.tscn", ["StylizedHitFX/effects/impact/vfx_impact_0%d.tscn", 8]],
	Element.VENOM: ["ElementalMagicFX/effects/projectile/vfx_nature_projectile_0%d.tscn", ["StylizedHitFX/effects/impact/vfx_impact_0%d.tscn", 8]],
	Element.FROST: ["ElementalMagicFX/effects/projectile/vfx_water_projectile_0%d.tscn", ["StylizedHitFX/effects/impact/vfx_impact_0%d.tscn", 8]],
	Element.VOID: ["DarkMagicFX/effects/projectile/vfx_void_projectile_0%d.tscn", ["StylizedHitFX/effects/big_impact/vfx_big_impact_0%d.tscn", 8]],
	Element.BLOOD: ["DarkMagicFX/effects/projectile/vfx_evil_projectile_0%d.tscn", ["StylizedHitFX/effects/big_impact/vfx_big_impact_0%d.tscn", 8]],
}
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


static func make(a: Color, b: Color, p_element: int, p_size := 0.3, lit := false, p_held := false) -> MagicOrb:
	var orb := MagicOrb.new()
	orb.held = p_held
	orb.color_a = a
	orb.color_b = b.lerp(Color.WHITE, 0.2)
	orb.element = p_element
	orb.size = p_size
	if not shows(): return orb
	if not p_held and PACK_SHOTS.has(p_element) and orb._build_pack(): return orb
	orb._build(lit)
	return orb


## A Binbun projectile in this element, tinted towards the shot's colours.
func _build_pack() -> bool:
	var scene: String = str(PACK_SHOTS[element][0]) % randi_range(1, 2)
	_pack = BinbunFX.make(scene)
	if _pack == null: return false
	var base_a: Color = _pack.get("primary_color") if _pack.get("primary_color") != null else color_a
	var base_b: Color = _pack.get("secondary_color") if _pack.get("secondary_color") != null else color_b
	BinbunFX.tint(_pack, base_a.lerp(color_b.lerp(Color.WHITE, 0.3), 0.5), base_b.lerp(color_a, 0.55))
	_pack.scale = Vector3.ONE * size * 1.6
	add_child(_pack)
	_pack.set("emitting", true)
	return true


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
	# Laid along the flight: flame bodies, the tail and the spiral streaks (shots only).
	if not held:
		_flight = Node3D.new()
		_flight.visible = false
		add_child(_flight)
		var bright := color_b.lerp(Color.WHITE, 0.35)
		var deep := Color(color_a.r * 0.3, color_a.g * 0.3, color_a.b * 0.35)
		_stretched(FLAME, size * 0.75, size * 5.5, size * 1.6, {primary_color = bright, secondary_color = color_a, tertiary_color = deep, seed = seed_value})
		_stretched(FLAME, size * 0.5, size * 7.0, size * 2.6, {primary_color = bright, secondary_color = color_a, tertiary_color = deep, seed = seed_value + 3.0, twist = -1.0})
		_stretched(TRAIL, size * 0.55, size * 11.0, size * 4.2, {primary_color = bright, secondary_color = color_a, seed = seed_value})
		_stretched(SPIRAL, size * 1.2, size * 8.0, size * 2.8, {primary_color = color_b})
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


## A sphere stretched along the flight (radius across, `length` along), its
## middle `back` metres behind the head.
func _stretched(shader: Shader, radius: float, length: float, back: float, params: Dictionary) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = length
	sphere.radial_segments = 24
	sphere.rings = 16
	var m := ShaderMaterial.new()
	m.shader = shader
	for key: String in params: m.set_shader_parameter(key, params[key])
	var mi := MeshInstance3D.new()
	mi.mesh = sphere
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0, back, 0)
	_flight.add_child(mi)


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
	if is_instance_valid(_pack):
		# Binbun's projectiles fly along +X: turn it to the flight.
		var here := global_position
		if _last.is_finite() and here.distance_to(_last) > 0.0001:
			var fwd := (here - _last).normalized()
			var up := Vector3.UP if absf(fwd.y) < 0.95 else Vector3.RIGHT
			var side := fwd.cross(up).normalized()
			_pack.global_basis = Basis(fwd, side.cross(fwd).normalized(), side).orthonormalized().scaled(Vector3.ONE * size * 1.6)
		_last = here
		return
	if _flight == null: return
	var here := global_position
	if _last.is_finite() and delta > 0.0:
		var move := here - _last
		_speed = lerpf(_speed, move.length() / delta, minf(1.0, delta * 12.0))
		if move.length() > 0.0001:
			var back := -move.normalized()
			var side := back.cross(Vector3.UP if absf(back.y) < 0.95 else Vector3.RIGHT).normalized()
			_flight.global_basis = Basis(side, back, side.cross(back).normalized())
	_last = here
	_flight.visible = _speed > 1.0


## The flash where a magic shot leaves the wand: a star, a ring turned along
## the shot and a spray of sparks forward.
static func cast_flare(parent: Node, pos: Vector3, direction: Vector3, a: Color, b: Color, p_size := 0.3) -> void:
	if not shows() or not is_instance_valid(parent) or not parent.is_inside_tree(): return
	var fx := MagicOrb.new()
	fx.color_a = a
	fx.color_b = b
	fx.size = p_size
	parent.add_child(fx)
	fx.global_position = pos
	var star := fx._billboard(p_size * 5.0, b, 5.0)
	var ring_mat := ShaderMaterial.new()
	ring_mat.shader = SHOCKWAVE
	ring_mat.set_shader_parameter("tint", a)
	ring_mat.set_shader_parameter("thickness", 0.1)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * p_size * 6.0
	var ring := MeshInstance3D.new()
	ring.mesh = quad
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.add_child(ring)
	if direction.length() > 0.01: ring.look_at(pos + direction, Vector3.UP if absf(direction.normalized().y) < 0.95 else Vector3.RIGHT)
	var sparks := fx._sparkles(14, 0.3, p_size)
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.local_coords = false
	var pm := sparks.process_material as ParticleProcessMaterial
	pm.direction = direction.normalized() if direction.length() > 0.01 else Vector3.UP
	pm.spread = 25.0
	pm.initial_velocity_min = 4.0
	pm.initial_velocity_max = 9.0
	sparks.emitting = true
	var tween := fx.create_tween().set_parallel()
	tween.tween_property(star, "scale", Vector3.ONE * 0.1, 0.18).from(Vector3.ONE)
	tween.tween_method(func(v: float) -> void: ring_mat.set_shader_parameter("wave", v), 0.2, 0.8, 0.2)
	tween.tween_method(func(v: float) -> void: ring_mat.set_shader_parameter("intensity", v), 1.3, 0.0, 0.2)
	fx.get_tree().create_timer(0.5).timeout.connect(fx.queue_free)


## Where a magic shot lands: a flash, a shockwave ring, a spray of sparks and a
## quick light, in the shot's colours. Fire bursts into flame (FireFX).
static func burst(parent: Node, pos: Vector3, a: Color, b: Color, p_element: int, p_size := 0.3) -> void:
	if not shows() or not is_instance_valid(parent) or not parent.is_inside_tree(): return
	if p_element == Element.FIRE:
		FireFX.explode(parent, pos, maxf(0.6, p_size * 3.0))
		return
	# A Binbun impact on top: lightning for storm, heavy for dark, a hit for the rest.
	var family: Array = PACK_SHOTS[p_element][1] if PACK_SHOTS.has(p_element) else BinbunFX.HITS
	BinbunFX.burst(parent, pos, a.lerp(Color.WHITE, 0.4), a, family, -1, clampf(p_size * 2.2, 0.4, 1.2))
	var fx := MagicOrb.new()
	fx.color_a = a
	fx.color_b = b
	fx.size = p_size
	parent.add_child(fx)
	fx.global_position = pos
	SpaceWarp.shockwave(parent, pos, p_size * 4.5, 0.35, false, 0.3)  # the hit bends the air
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
