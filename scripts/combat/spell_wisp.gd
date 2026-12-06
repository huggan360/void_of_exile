class_name SpellWisp
extends MeshInstance3D

var caster: Node3D
var spell: Item
var authority := false
var age := 0.0
var cooldown := 0.5
const REACH := 12.0
const PERIOD := 0.7
const SHARE := 0.25  # of the spell's ring damage per lash
const MAX_PER_CASTER := 2
static var _all: Array[SpellWisp] = []

static func spawn(parent: Node3D, source: Node3D, item: Item, combat: bool) -> void:
	if not is_instance_valid(source): return
	# Two at most each: a third replaces the oldest.
	var mine := _all.filter(func(w: SpellWisp) -> bool: return is_instance_valid(w) and w.caster == source)
	if mine.size() >= MAX_PER_CASTER: (mine[0] as SpellWisp).queue_free()
	var wisp := SpellWisp.new()
	wisp.caster = source
	wisp.spell = item
	wisp.authority = combat
	parent.add_child(wisp)
	wisp.global_position = source.global_position
	if not Net.is_server(): MagicEffects.summon(parent, source.global_position, item.shield_arcs)

## A spirit of ghost-fire: a churning core whose flame tail streams after it as
## it circles (FireFX), two bright eyes looking where it flies, mist motes, and
## a soft light. Its palette follows the spell (Unquiet ghost-green, Hymn of
## Silence void, Last Crossing pale frost).
func _enter_tree() -> void:
	_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)


func _ready() -> void:
	if Net.is_server(): return
	var palette := {"D_spell_ofrequiem": "void", "D_spell_oftheafterlife": "frost"}.get(spell.id, "ghost") as String
	var body := FireFX.fireball(0.32, palette)
	add_child(body)
	var eye_tint := Color(1.0, 1.0, 1.0)
	for side in [-1.0, 1.0]:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 0.13
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/hazard_spark.gdshader")
		m.set_shader_parameter("tint", eye_tint)
		m.set_shader_parameter("hot", 4.0)
		var eye := MeshInstance3D.new()
		eye.mesh = quad
		eye.material_override = m
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eye.position = Vector3(side * 0.1, 0.06, -0.24)
		add_child(eye)
	var light := OmniLight3D.new()
	light.light_color = FireFX.colors(palette)[1]
	light.light_energy = 1.2
	light.omni_range = 3.5
	add_child(light)


func _physics_process(delta: float) -> void:
	age += delta
	if age >= 10.0 or not is_instance_valid(caster):
		queue_free()
		return
	var before := global_position
	global_position = caster.global_position + caster.global_basis * Vector3(cos(age * 1.8)*1.5, 1.5 + sin(age*3.0)*0.25, sin(age*1.8)*1.5)
	var heading := global_position - before
	if heading.length() > 0.001 and absf(heading.normalized().y) < 0.98: look_at(global_position + heading, Vector3.UP)
	var grown := clampf(minf(age*4.0, (10.0-age)*3.0), 0.02, 1.0)
	scale = Vector3.ONE * (grown if age < 0.3 else lerpf(scale.x, grown, minf(1.0, delta * 8.0)))
	cooldown -= delta
	if cooldown > 0.0: return
	cooldown = PERIOD
	var sphere := SphereShape3D.new()
	sphere.radius = REACH
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform.origin = global_position
	query.collision_mask = Player.ENEMY_LAYER
	var closest := REACH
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
	var ray := PhysicsRayQueryParameters3D.create(global_position, global_position + dir * REACH, Player.ENEMY_LAYER | Player.TERRAIN_LAYER | Player.OBSTACLE_LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.get("collider") != target: return
	if authority: target.receive_weapon_hit(hit.position, dir, roundi(spell.ring.damage * SHARE), spell, true, caster)
	if not Net.is_server():
		# A clear ghost-fire lash and a burst where it lands: you see every hit.
		MagicEffects.beam(get_parent(), global_position, hit.position, spell.shield_arcs, 0.3, 0.32)
		BinbunFX.hit(get_parent(), hit.position, spell.shield_arcs, -1, 0.8)
		scale = Vector3.ONE * 1.35  # recoils as it strikes
