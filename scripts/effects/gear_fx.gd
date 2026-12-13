class_name GearFX
## Magic on the gear itself, for gear that should feel special (Divine,
## Legendary, and grade 7 and up): wands and staffs carry a ball of their
## element's magic at the tip with wisps rising off it, fire bows burn along
## the bow and fire tridents at the point (FireFX), other special bows and
## tridents glow in their element (MagicOrb); special robes and cloaks wrap the
## character in their element (embers and heat for fire, mist for frost,
## motes for holy, dark wisps for void...). Clients only; called by
## EquipmentAppearance.apply whenever gear changes.

const SPARK := preload("res://shaders/hazard_spark.gdshader")
const PUFF := preload("res://shaders/fire_puff.gdshader")


static func special(item: Item) -> bool:
	return item != null and (item.is_special() or item.tier >= 7)


static func apply(model: Node3D, rig: Node3D, socket: Node3D, weapon: Item, armor: Item) -> void:
	if Net.is_server() or DisplayServer.get_name() == "headless": return
	for old in model.find_children("GearFX*", "", true, false): old.queue_free()
	if socket and special(weapon): _weapon(socket, weapon)
	if rig and special(armor): _armor(rig, armor)


static func _weapon(socket: Node3D, weapon: Item) -> void:
	var span := _span(socket)
	if span.is_empty(): return
	var root := Node3D.new()
	root.name = "GearFX_Weapon"
	socket.add_child(root)
	var fire := MagicOrb.element_of(weapon) == MagicOrb.Element.FIRE
	var p: Dictionary = weapon.projectile
	var a: Color = p.get("color", weapon.aura_color if weapon.aura_color.a > 0.0 else Color(0.5, 0.75, 1.0))
	var b: Color = p.get("color2", a.lerp(Color.WHITE, 0.55))
	var kind := str(weapon.kind)
	var tip: Vector3 = span.tip
	if BattleFX.digital_item(weapon):
		var core := BattleFX.digital_core(root, a, 0.13)
		if core: core.position = tip
		return
	if kind == "Bow":
		# Along the whole bow: flames for fire bows, a glow and sparkles for the rest.
		for k in 3:
			var at: Vector3 = (span.base as Vector3).lerp(tip, 0.15 + k * 0.35)
			var touch: Node3D = FireFX.flame(0.22, {smoke = false, haze = false, coals = false, light = k == 1, embers = true}) if fire \
					else MagicOrb.make(a, b, MagicOrb.element_of(weapon), 0.06, false, true)
			root.add_child(touch)
			touch.position = at
		GearMotion.attach(root)
		return
	var orb: Node3D = FireFX.flame(0.3, {smoke = false, haze = false, coals = false}) if fire \
			else MagicOrb.make(a, b, MagicOrb.element_of(weapon), 0.11 if kind == "Trident" else 0.14, weapon.is_special(), true)
	root.add_child(orb)
	orb.position = tip
	if not fire: root.add_child(_wisps(tip, b, 0.12))
	GearMotion.attach(root)


## The weapon art's long axis in socket space: {base, tip} (the end furthest
## from the hand is the tip).
static func _span(socket: Node3D) -> Dictionary:
	var box := AABB()
	var first := true
	for child in socket.get_children():
		if not child is MeshInstance3D or not (child as MeshInstance3D).visible or (child as MeshInstance3D).mesh == null: continue
		var part := child as MeshInstance3D
		var local := part.transform * part.mesh.get_aabb()
		box = local if first else box.merge(local)
		first = false
	if first: return {}
	var axis := 1
	if box.size.x > box.size.y and box.size.x > box.size.z: axis = 0
	elif box.size.z > box.size.y: axis = 2
	var lo := box.get_center()
	var hi := box.get_center()
	lo[axis] = box.position[axis]
	hi[axis] = box.end[axis]
	return {base = lo, tip = hi} if hi.length() >= lo.length() else {base = hi, tip = lo}


static func _armor(rig: Node3D, armor: Item) -> void:
	var root := Node3D.new()
	root.name = "GearFX_Armor"
	rig.add_child(root)
	var el := MagicOrb.element_of(armor)
	var tint: Color = armor.aura_color if armor.aura_color.a > 0.0 else Color(0.6, 0.8, 1.0)
	if BattleFX.digital_item(armor):
		var core := BattleFX.digital_core(root, tint, 0.25)
		if core: core.position = Vector3(0, 1.0, 0)
		return
	if el == MagicOrb.Element.FIRE:
		# The wearer smoulders: fire puffs licking up the body and embers.
		root.add_child(_puffs())
		root.add_child(_motes(Color(1.0, 0.5, 0.15), 26, 1.4, Vector3(0, 1.6, 0), 0.6))
		GearMotion.attach(root)
		return
	var count := 30 if armor.is_special() else 18
	var rise: float = {MagicOrb.Element.FROST: -0.2, MagicOrb.Element.VOID: 0.3, MagicOrb.Element.HOLY: 1.2}.get(el, 0.7)
	root.add_child(_motes(tint.lerp(Color.WHITE, 0.25), count, 1.8, Vector3(0, rise, 0), 0.55))
	if el in [MagicOrb.Element.VOID, MagicOrb.Element.FROST]:
		root.add_child(_motes(tint * 0.6, 12, 2.4, Vector3(0, rise * 0.5, 0), 0.75, 0.32))
	GearMotion.attach(root)


static func _particles(amount: int, life: float, quad_size: float, material: ShaderMaterial) -> GPUParticles3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * quad_size
	quad.material = material
	var p := GPUParticles3D.new()
	p.draw_pass_1 = quad
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 6, 6))
	return p


static func _fade_ramp() -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.add_point(0.2, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture1D.new()
	tex.gradient = g
	return tex


## Glowing motes drifting round the body.
static func _motes(tint: Color, amount: int, life: float, gravity: Vector3, radius: float, quad := 0.07) -> GPUParticles3D:
	var m := ShaderMaterial.new()
	m.shader = SPARK
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("hot", 2.6)
	var p := _particles(amount, life, quad, m)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = radius
	pm.emission_ring_inner_radius = radius * 0.6
	pm.emission_ring_height = 1.6
	pm.direction = Vector3.UP
	pm.spread = 30.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.5
	pm.gravity = gravity
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.2
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.12
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	pm.color_ramp = _fade_ramp()
	p.process_material = pm
	p.position.y = 0.9
	return p


## Wisps rising off a weapon's tip.
static func _wisps(at: Vector3, tint: Color, radius: float) -> GPUParticles3D:
	var p := _motes(tint, 16, 0.9, Vector3(0, 0.8, 0), radius, 0.05)
	(p.process_material as ParticleProcessMaterial).emission_ring_height = 0.05
	p.position = at
	return p


## Fire licking up a smouldering wearer.
static func _puffs() -> GPUParticles3D:
	var m := ShaderMaterial.new()
	m.shader = PUFF
	var c := FireFX.colors("fire")
	m.set_shader_parameter("edge_color", c[0])
	m.set_shader_parameter("fire_color", c[1])
	m.set_shader_parameter("core_color", c[2])
	m.set_shader_parameter("intensity", 0.8)
	var p := _particles(14, 0.8, 0.45, m)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 0.35
	pm.emission_ring_inner_radius = 0.2
	pm.emission_ring_height = 1.2
	pm.direction = Vector3.UP
	pm.spread = 15.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.2
	pm.gravity = Vector3(0, 0.8, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = g
	pm.color_ramp = ramp
	p.process_material = pm
	p.position.y = 0.8
	return p
