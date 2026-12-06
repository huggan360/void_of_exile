class_name SpellDragon
extends Node3D
## Wyrmcall (Legendary spell): a translucent spirit dragon that circles its
## caster for LIFE seconds and breathes on the nearest enemy. Its body is a
## chain of glassy spirit segments following the head's path like a serpent
## (spirit_body shader), with horns, a jaw and glowing eyes on the head, a
## mane of ghost-fire along its spine (FireFX), wisps trailing off it, and a
## light. Its breath is a burst of plasma (MagicBeam) that lands in a burst
## (MagicOrb). Only the authority deals damage (server online, offline the
## player), like the wisps.

const LIFE := 10.0
const SEGMENTS := 20
const SPACING := 0.45
const ORBIT := 3.6
const BREATH_EVERY := 1.3
const REACH := 11.0

var caster: Node3D
var spell: Item
var authority := false
var age := 0.0
var _path: Array[Vector3] = []
var _segments: Array[MeshInstance3D] = []
var _head: Node3D
var _cooldown := 1.0
var _tint := Color(0.35, 0.7, 1.0)
var _glow := Color(0.85, 0.97, 1.0)


static func spawn(parent: Node3D, source: Node3D, item: Item, combat: bool) -> void:
	if not is_instance_valid(source) or not is_instance_valid(parent): return
	var dragon := SpellDragon.new()
	dragon.caster = source
	dragon.spell = item
	dragon.authority = combat
	parent.add_child(dragon)
	dragon.global_position = source.global_position
	if not Net.is_server(): MagicEffects.summon(parent, source.global_position, dragon._tint)


func _ready() -> void:
	top_level = true
	for i in 200: _path.append(global_position + Vector3.UP * 2.0)
	if Net.is_server(): return
	var seed_value := randf() * 20.0
	for i in SEGMENTS:
		var t := float(i) / float(SEGMENTS - 1)
		var r := lerpf(0.5, 0.09, pow(t, 0.8))
		var sphere := SphereMesh.new()
		sphere.radius = r
		sphere.height = r * 2.6
		sphere.radial_segments = 16
		sphere.rings = 8
		var m := _body_material(seed_value + i)
		var seg := MeshInstance3D.new()
		seg.mesh = sphere
		seg.material_override = m
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(seg)
		_segments.append(seg)
		if i % 4 == 2 and i < SEGMENTS - 4:
			var mane := FireFX.flame(r * 1.1, {palette = "frost", smoke = false, haze = false, coals = false, light = false, embers = i == 2})
			seg.add_child(mane)
			mane.position.y = r * 0.6
	_head = Node3D.new()
	add_child(_head)
	_build_head(seed_value)
	var light := OmniLight3D.new()
	light.light_color = _tint.lerp(Color.WHITE, 0.3)
	light.light_energy = 2.2
	light.omni_range = 6.0
	_head.add_child(light)
	var trail := GearFX._motes(_glow, 50, 1.4, Vector3(0, 0.3, 0), 0.3, 0.08)
	trail.position = Vector3.ZERO
	_head.add_child(trail)


func _body_material(seed_value: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/spirit_body.gdshader")
	m.set_shader_parameter("tint", _tint)
	m.set_shader_parameter("glow", _glow)
	m.set_shader_parameter("seed", seed_value)
	return m


func _part(mesh: Mesh, at: Vector3, rot: Vector3, seed_value: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _body_material(seed_value)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	mi.rotation = rot
	_head.add_child(mi)
	return mi


## Skull, snout, jaw, two swept horns, a crest and glowing eyes (the head faces -Z).
func _build_head(seed_value: float) -> void:
	var skull := SphereMesh.new()
	skull.radius = 0.5
	skull.height = 0.9
	_part(skull, Vector3.ZERO, Vector3.ZERO, seed_value)
	var snout := CapsuleMesh.new()
	snout.radius = 0.28
	snout.height = 1.2
	_part(snout, Vector3(0, -0.05, -0.65), Vector3(PI * 0.5, 0, 0), seed_value + 1.0)
	var jaw := CapsuleMesh.new()
	jaw.radius = 0.18
	jaw.height = 1.0
	_part(jaw, Vector3(0, -0.3, -0.55), Vector3(PI * 0.5 - 0.25, 0, 0), seed_value + 2.0)
	for side in [-1.0, 1.0]:
		var horn := CylinderMesh.new()
		horn.top_radius = 0.0
		horn.bottom_radius = 0.1
		horn.height = 0.9
		_part(horn, Vector3(side * 0.25, 0.35, 0.3), Vector3(-0.9, 0, side * 0.45), seed_value + 3.0)
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 0.22
		var eye_mat := ShaderMaterial.new()
		eye_mat.shader = preload("res://shaders/hazard_spark.gdshader")
		eye_mat.set_shader_parameter("tint", Color(1.0, 1.0, 1.0))
		eye_mat.set_shader_parameter("hot", 5.0)
		var eye := MeshInstance3D.new()
		eye.mesh = quad
		eye.material_override = eye_mat
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eye.position = Vector3(side * 0.22, 0.15, -0.38)
		_head.add_child(eye)
	var crest := FireFX.flame(0.45, {palette = "frost", smoke = false, haze = false, coals = false, light = false})
	crest.position = Vector3(0, 0.35, 0.1)
	_head.add_child(crest)


func _physics_process(delta: float) -> void:
	age += delta
	if age >= LIFE or not is_instance_valid(caster):
		_fade_out()
		return
	# The head swims a looping orbit round the caster; the body follows its path.
	var c := caster.global_position
	var a := age * 1.25
	var head := c + Vector3(cos(a) * ORBIT, 2.4 + sin(age * 2.1) * 0.6 + sin(a * 0.5) * 0.5, sin(a) * ORBIT)
	_path.push_front(head)
	_path.resize(200)
	if not Net.is_server(): _pose()
	_cooldown -= delta
	if _cooldown <= 0.0:
		_cooldown = BREATH_EVERY
		_breathe(head)


## Each segment sits a fixed distance down the head's path, facing along it.
func _pose() -> void:
	var distance := 0.0
	var k := 0
	var spacing := SPACING
	for i in _segments.size():
		var want := spacing * (i + 1)
		while k < _path.size() - 1 and distance + _path[k].distance_to(_path[k + 1]) < want:
			distance += _path[k].distance_to(_path[k + 1])
			k += 1
		var pos := _path[mini(k, _path.size() - 1)]
		var ahead := _path[maxi(k - 1, 0)]
		var seg := _segments[i]
		seg.global_position = pos
		if pos.distance_to(ahead) > 0.001:
			var fwd := (ahead - pos).normalized()
			seg.global_basis = Basis.looking_at(fwd, Vector3.UP if absf(fwd.y) < 0.98 else Vector3.RIGHT) * Basis(Vector3.RIGHT, PI * 0.5)
		var fade := clampf(age / 0.5, 0.0, 1.0)
		seg.scale = Vector3.ONE * fade * (1.0 + sin(age * 6.0 - i * 0.5) * 0.06)
	var head_pos := _path[0]
	var dir := (_path[0] - _path[2]).normalized() if _path[0].distance_to(_path[2]) > 0.001 else Vector3.FORWARD
	_head.global_position = head_pos + dir * 0.35
	_head.global_basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT)


func _breathe(head: Vector3) -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = REACH
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform.origin = head
	query.collision_mask = Player.ENEMY_LAYER
	var target: Enemy
	var closest := REACH
	for entry in get_world_3d().direct_space_state.intersect_shape(query, 24):
		var enemy := entry.collider as Enemy
		if not enemy or enemy.hp <= 0: continue
		var d := head.distance_to(enemy.global_position)
		if d < closest:
			closest = d
			target = enemy
	if not target: return
	var aim := target.global_position + Vector3.UP * target.height() * 0.5
	var dir := head.direction_to(aim)
	if authority: target.receive_weapon_hit(aim, dir, roundi(spell.ring.damage * 0.35), spell, true, caster)
	if not Net.is_server(): breath_fx(aim)


## The breath's look: a burst of plasma from the jaws, landing in a burst.
func breath_fx(aim: Vector3) -> void:
	var from := _head.global_position + _head.global_basis * Vector3(0, -0.15, -0.9) if is_instance_valid(_head) else _path[0]
	MagicEffects.beam(get_parent(), from, aim, _tint, 0.45, 0.32)
	MagicOrb.burst(get_parent(), aim, _tint, _glow, MagicOrb.Element.FROST, 0.35)


func _fade_out() -> void:
	set_physics_process(false)
	if Net.is_server():
		queue_free()
		return
	var tween := create_tween().set_parallel()
	for seg in _segments: tween.tween_property(seg, "scale", Vector3.ONE * 0.01, 0.6)
	tween.tween_property(_head, "scale", Vector3.ONE * 0.01, 0.6)
	tween.chain().tween_callback(queue_free)
