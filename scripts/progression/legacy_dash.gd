class_name LegacyDash
extends RefCounted
## Sweep the full capsule, then enforce world rules along the entire path.
## No invulnerability, terrain shortcuts, sealed gates or protected barriers.
static func distance_for(stats: PlayerStats) -> float:
	var definition: Dictionary = LegacyDefs.data().abilities.dash
	return float(definition.ascended_distance if stats.legacy_perks.has("void_void_ascendant") else definition.distance)


static func pay_cost(stats: PlayerStats) -> bool:
	var cost := float(LegacyDefs.data().abilities.dash.mana_cost)
	if stats.mp < cost: return false
	stats.mp -= cost
	stats.changed.emit()
	return true


static func destination(world: GameWorld, origin: Vector3, direction: Vector3, distance: float) -> Vector3:
	if world == null or not origin.is_finite() or not direction.is_finite() or distance <= 0.0: return Vector3.INF
	if SpaceLayout.pocket_at(origin) >= 0: return Vector3.INF
	var spatial := world as SpatialWorld
	var frame := spatial.surface_frame(origin) if spatial else Transform3D(Basis.IDENTITY, Vector3(origin.x, world.ground_height(origin.x, origin.z), origin.z))
	var up := frame.basis.y
	if spatial and spatial.zone_at(origin) in ["void", "ship"]: return Vector3.INF
	direction = direction.slide(up)
	if direction.length_squared() < .01: return Vector3.INF
	direction = direction.normalized()
	var motion := direction * minf(distance, float(LegacyDefs.data().abilities.dash.ascended_distance))
	var shape := CapsuleShape3D.new()
	shape.radius = .4
	shape.height = 1.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(frame.basis, origin + up * .9)
	query.motion = motion
	query.collision_mask = Player.TERRAIN_LAYER | Player.OBSTACLE_LAYER
	query.margin = .03
	var fraction := world.get_world_3d().direct_space_state.cast_motion(query)
	if fraction.is_empty(): return Vector3.INF
	motion *= maxf(0.0, float(fraction[0]) - .025)
	var result := origin
	var steps := maxi(1, ceili(motion.length() / .15))
	for i in range(1, steps + 1):
		var next := origin + motion * float(i) / float(steps)
		if not world.is_walkable(next) or world.is_hazard(next): break
		if world is IslandWorld and (world as IslandWorld).gates.blocks_segment(origin, next): break
		if spatial:
			if spatial.zone_at(next) != spatial.zone_at(origin) or not spatial.barrier_between(origin, next).is_empty(): break
			var floor_frame := spatial.surface_frame(next)
			if absf((next - floor_frame.origin).dot(floor_frame.basis.y)) > 1.1: break
			result = next
			continue
		# Do not dash out over a fall. The Rootwell's timber deck is checked separately.
		var ground := world.ground_height(next.x, next.z)
		if world is IslandWorld:
			var deck := (world as IslandWorld).cave_deck(next)
			if is_finite(deck): ground = deck
		if absf(ground - origin.y) > 1.1: break
		result = next
	return result


static func on_validated_path(from: Vector3, to: Vector3, pos: Vector3) -> bool:
	var segment := to - from
	if segment.length_squared() < .01: return false
	var t := clampf((pos-from).dot(segment) / segment.length_squared(), 0.0, 1.0)
	return pos.distance_to(from + segment*t) <= .65
