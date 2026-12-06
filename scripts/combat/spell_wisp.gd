class_name SpellWisp
extends MeshInstance3D

var caster: Node3D
var spell: Item
var authority := false
var age := 0.0
var cooldown := 0.8

static func spawn(parent: Node3D, source: Node3D, item: Item, combat: bool) -> void:
	if not is_instance_valid(source): return
	var wisp := SpellWisp.new()
	wisp.caster = source
	wisp.spell = item
	wisp.authority = combat
	parent.add_child(wisp)
	wisp.global_position = source.global_position
	if not Net.is_server(): MagicEffects.summon(parent, source.global_position, item.shield_arcs)

func _ready() -> void:
	if Net.is_server(): return
	var orb := SphereMesh.new()
	orb.radius = 0.28
	orb.height = 0.9
	mesh = orb
	var skin := ShaderMaterial.new()
	skin.shader = preload("res://shaders/spirit_wisp.gdshader")
	skin.set_shader_parameter("tint", spell.shield_arcs)
	material_override = skin
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _physics_process(delta: float) -> void:
	age += delta
	if age >= 10.0 or not is_instance_valid(caster):
		queue_free()
		return
	global_position = caster.global_position + caster.global_basis * Vector3(cos(age * 1.8)*1.5, 1.5 + sin(age*3.0)*0.25, sin(age*1.8)*1.5)
	scale = Vector3.ONE * clampf(minf(age*4.0, (10.0-age)*3.0), 0.02, 1.0)
	cooldown -= delta
	if cooldown > 0.0: return
	cooldown = 1.0
	var sphere := SphereShape3D.new()
	sphere.radius = SpellActions.REACH
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform.origin = global_position
	query.collision_mask = Player.ENEMY_LAYER
	var closest := SpellActions.REACH
	var target: Enemy
	for entry in get_world_3d().direct_space_state.intersect_shape(query, 24):
		var enemy := entry.collider as Enemy
		if not enemy or enemy.hp <= 0: continue
		var distance := global_position.distance_to(enemy.global_position)
		if distance < closest:
			target = enemy
			closest = distance
	if not target: return
	var dir := global_position.direction_to(target.global_position + Vector3.UP * target.height()*0.5)
	var hit := SpellActions.trace(self, global_position, dir)
	if hit.get("collider") != target: return
	if authority: target.receive_weapon_hit(hit.position, dir, roundi(spell.ring.damage * 0.22), spell, true, caster)
	if not Net.is_server(): MagicEffects.beam(get_parent(), global_position, hit.position, spell.shield_arcs, 0.24, 0.1)
