class_name SpellChain
extends RefCounted
## One server-authoritative cast: nearest visible enemy, then nearest unhit
## enemy within hop range. No repeats, no traversal through solid walls.
const FIRST_REACH := 10.0
const HOP_REACH := 6.0

static func targets(caster: Node3D, spell: Item) -> Array[Enemy]:
	var chosen: Array[Enemy] = []
	var origin := caster.global_position + Vector3.UP * 1.2
	for hop in int(SpellActions.CHAINS.get(spell.id, 1)):
		var radius := FIRST_REACH if hop == 0 else HOP_REACH
		var sphere := SphereShape3D.new()
		sphere.radius = radius
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = sphere
		query.transform.origin = origin
		query.collision_mask = Player.ENEMY_LAYER
		var nearest: Enemy
		var best := radius * radius
		for entry in caster.get_world_3d().direct_space_state.intersect_shape(query, 128):
			var enemy := entry.collider as Enemy
			if enemy == null or enemy in chosen or enemy.hp <= 0 or enemy.state in [Enemy.State.DEAD, Enemy.State.DYING, Enemy.State.SPAWNING, Enemy.State.BURIED]: continue
			var aim := enemy.global_position + Vector3.UP * enemy.height() * 0.5
			var distance := origin.distance_squared_to(aim)
			if distance >= best: continue
			var ray := PhysicsRayQueryParameters3D.create(origin, aim, Player.TERRAIN_LAYER | Player.OBSTACLE_LAYER)
			if not caster.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): continue
			if not SpellSanctuary.intercept(caster, origin, aim, caster.global_position + Vector3.UP * 1.2).is_empty(): continue
			best = distance
			nearest = enemy
		if nearest == null: break
		chosen.append(nearest)
		origin = nearest.global_position + Vector3.UP * nearest.height() * 0.5
	return chosen

static func cast(caster: Node3D, spell: Item, multiplier: float) -> Array:
	var points: Array = [caster.global_position + Vector3.UP * 1.2]
	# Resolve the whole route before damage can remove any enemy body.
	var enemies := targets(caster, spell)
	for enemy in enemies: points.append(enemy.global_position + Vector3.UP * enemy.height() * 0.5)
	for i in enemies.size():
		enemies[i].receive_weapon_hit(points[i + 1], ((points[i + 1] as Vector3) - points[i]).normalized(), maxi(1, roundi(spell.ring.damage * multiplier)), spell, true, caster)
	if not Net.is_server(): draw(caster.get_parent(), points, spell.shield_arcs)
	return points

static func draw(parent: Node3D, points: Array, color: Color) -> void:
	if not BinbunFX.shows(): return
	for i in range(1, points.size()):
		if not is_instance_valid(parent) or not parent.is_inside_tree(): return
		BattleFX.bolt(parent, points[i - 1], points[i], color)
		BinbunFX.hit(parent, points[i], color, 1, 0.45)
		if i + 1 < points.size(): await parent.get_tree().create_timer(0.06).timeout
