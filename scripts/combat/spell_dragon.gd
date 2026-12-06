class_name SpellDragon
extends Node3D
## Wyrmcall (Legendary spell): a translucent spirit of the Blue Dragon that
## glides round its caster for LIFE seconds and breathes on the nearest enemy.
## It is the dragon's own model (CreatureModel "blue_dragon"), wings spread,
## drawn in the glassy spirit material (spirit_body: the world bent through
## it, wisps flowing inside, a bright rim); it banks into its turns, rises and
## dips, and trails motes of light. Its breath is a burst of plasma
## (MagicBeam) landing in a burst (MagicOrb). Only the authority deals damage
## (server online, offline the player), like the wisps.

const LIFE := 10.0
const ORBIT := 4.2
const SCALE := 0.4
const BREATH_EVERY := 1.3
const REACH := 11.0

var caster: Node3D
var spell: Item
var authority := false
var age := 0.0
var _model: CreatureModel
var _glide: Node3D
var _cooldown := 1.0
var _last := Vector3.INF
var _bank := 0.0
var _tint := Color(0.35, 0.7, 1.0)
var _glow := Color(0.85, 0.97, 1.0)


static func spawn(parent: Node3D, source: Node3D, item: Item, combat: bool) -> void:
	if not is_instance_valid(source) or not is_instance_valid(parent): return
	# One dragon each: calling again sends the old one away.
	for other in parent.get_children():
		if other is SpellDragon and other.caster == source: other.queue_free()
	var dragon := SpellDragon.new()
	dragon.caster = source
	dragon.spell = item
	dragon.authority = combat
	parent.add_child(dragon)
	dragon.global_position = source.global_position
	if not Net.is_server(): MagicEffects.summon(parent, source.global_position, dragon._tint)


func _ready() -> void:
	top_level = true
	if Net.is_server(): return
	_glide = Node3D.new()
	add_child(_glide)
	_model = CreatureModel.new("blue_dragon")
	_model.scale = Vector3.ONE * SCALE
	_glide.add_child(_model)
	_model.boss_pose("roar", LIFE)
	var skin := ShaderMaterial.new()
	skin.shader = preload("res://shaders/spirit_body.gdshader")
	skin.set_shader_parameter("tint", _tint)
	skin.set_shader_parameter("glow", _glow)
	skin.set_shader_parameter("seed", randf() * 20.0)
	for part in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := part as MeshInstance3D
		if mi.mesh and "glow" in str(mi.mesh.resource_path): continue  # its eyes keep burning
		mi.material_override = skin
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := OmniLight3D.new()
	light.light_color = _tint.lerp(Color.WHITE, 0.3)
	light.light_energy = 2.4
	light.omni_range = 7.0
	light.position.y = 1.0
	_glide.add_child(light)
	var trail := SpiritWake.new()
	trail.target = _glide
	add_child(trail)
	_glide.scale = Vector3.ONE * 0.01


func _physics_process(delta: float) -> void:
	age += delta
	if age >= LIFE or not is_instance_valid(caster):
		_fade_out()
		return
	var c := caster.global_position
	var a := age * 0.9
	var pos := c + Vector3(cos(a) * ORBIT, 2.6 + sin(age * 1.7) * 0.7, sin(a) * ORBIT)
	global_position = pos
	if not Net.is_server(): _fly(pos, delta)
	_cooldown -= delta
	if _cooldown <= 0.0:
		_cooldown = BREATH_EVERY
		_breathe(pos)


## Faces along its flight, banking into the turn and pitching with climbs.
func _fly(pos: Vector3, delta: float) -> void:
	if _last.is_finite() and pos.distance_to(_last) > 0.0001:
		var fwd := (pos - _last).normalized()
		var flat := Vector3(fwd.x, 0, fwd.z).normalized()
		var turn := 0.0
		if is_instance_valid(caster):
			var to_centre := (caster.global_position - pos)
			turn = signf(flat.cross(Vector3(to_centre.x, 0, to_centre.z)).y)
		_bank = lerpf(_bank, -turn * 0.45, minf(1.0, delta * 3.0))
		_glide.global_basis = Basis.looking_at(fwd, Vector3.UP) * Basis(Vector3.FORWARD, _bank)
	_last = pos
	_glide.scale = Vector3.ONE * clampf(age / 0.6, 0.01, 1.0)
	_model.animate(1.0, delta)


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
	var from := global_position + (_glide.global_basis * Vector3(0, 0.6, -1.6) if is_instance_valid(_glide) else Vector3.ZERO)
	MagicEffects.beam(get_parent(), from, aim, _tint, 0.45, 0.32)
	MagicOrb.burst(get_parent(), aim, _tint, _glow, MagicOrb.Element.FROST, 0.35)


func _fade_out() -> void:
	set_physics_process(false)
	if Net.is_server() or not is_instance_valid(_glide):
		queue_free()
		return
	var tween := create_tween()
	tween.tween_property(_glide, "scale", Vector3.ONE * 0.01, 0.6)
	tween.tween_callback(queue_free)
