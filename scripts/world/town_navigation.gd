class_name TownNavigation
extends RefCounted
## Shared per-town path grid: houses, props, terrain and trees block paths.
var world: GameWorld
var town: VillageFeature
var grid := AStarGrid2D.new()
var origin := Vector2.ZERO
var side := 0
var _threats := {}
var _threat_checked := -1000
var _actors: Array[Node3D] = []
var _neighbors := {}
var _neighbors_checked := -1000
var _temporary := {}
var _heights := PackedFloat32Array()
const CLEARANCE := 0.3
const MAX_STEP := 1.05

func _init(plan: VillageFeature, realm: GameWorld) -> void:
	town = plan
	world = realm
	var extent := int(plan.radius) + 12
	origin = Vector2(plan.center) - Vector2.ONE * extent
	side = extent * 2 + 1
	grid.region = Rect2i(0, 0, side, side)
	grid.cell_size = Vector2.ONE
	grid.offset = origin + Vector2.ONE * 0.5
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	_heights.resize(side * side)
	for z in side:
		for x in side:
			var p := Vector3(origin.x + x + 0.5, 0, origin.y + z + 0.5)
			p.y = world.ground_height(p.x, p.z)
			_heights[z * side + x] = p.y
			var blocked := not world.is_walkable(p) or world.is_hazard(p)
			if world is IslandWorld:
				var d := (world as IslandWorld).generator._detail(floori(p.x), floori(p.z))
				for i in range(4, d.size(), 3):
					if d[i] < p.y + 1.8 and d[i + 1] > p.y + 0.1:
						blocked = true
			grid.set_point_solid(Vector2i(x, z), blocked)
			var street := plan.is_street(floori(p.x), floori(p.z))
			if realm is HallWorld:
				var index: int = realm.home_terrain.index(floori(p.x), floori(p.z))
				street = index >= 0 and realm.home_terrain.top[index] in [Blocks.PAVING, Blocks.HALL_FLOOR, Blocks.HALL_TRIM, Blocks.GRAVEL]
			grid.set_point_weight_scale(Vector2i(x, z), 1.0 if street else 1.55)
	for building: Dictionary in plan.houses + plan.props:
		var scale_value: float = building.get("scale", 1.0)
		var size: Vector3 = building.solid_size * scale_value
		var offset: Vector3 = building.get("solid_offset", Vector3.ZERO) * scale_value
		var yaw: float = building.yaw if building.has("yaw") else -float(building.get("turn", 0)) * PI * 0.5
		var center := Vector2(building.pos.x, building.pos.z) + Vector2(offset.x, offset.z).rotated(-yaw)
		var half := Vector2(size.x, size.z) * 0.5
		# Axis-aligned bounds of the turned envelope.
		half = Vector2(absf(cos(yaw)) * half.x + absf(sin(yaw)) * half.y, absf(sin(yaw)) * half.x + absf(cos(yaw)) * half.y)
		_block_rect(center, half + Vector2.ONE * 0.55)
	for tree: Dictionary in plan.trees:
		_block_rect(Vector2(tree.pos.x, tree.pos.z), Vector2.ONE * 1.1)
	# Use the same seeded obstacle plans before their streamed colliders exist.
	if world is IslandWorld:
		var island := world as IslandWorld
		var area := Rect2i(Vector2i(origin), Vector2i(side, side))
		for tree: Dictionary in island.generator.tree_sites(area, island._keep_clear, island.KEEP_CLEAR_RADIUS):
			var radius := 0.5 * float(tree.scale) + CLEARANCE
			_block_rect(Vector2(tree.pos.x, tree.pos.z), Vector2.ONE * radius)
		for obstacle in island.generator.obstacle_sites(area, island._keep_clear, island.KEEP_CLEAR_RADIUS):
			var prefab := ObstacleLibrary.get_prefab(obstacle.prefab)
			for bounds in prefab.collision_boxes:
				var center3: Vector3 = bounds.get_center()
				var local := Vector2(center3.x, center3.z).rotated(-obstacle.yaw)
				var half := Vector2(bounds.size.x, bounds.size.z) * 0.5 + Vector2.ONE * 0.45
				if absf(sin(obstacle.yaw)) > 0.5:
					half = Vector2(half.y, half.x)
				_block_rect(Vector2(obstacle.pos.x, obstacle.pos.z) + local, half)

func _block_rect(center: Vector2, half: Vector2) -> void:
	var low := Vector2i((center - half - origin).floor())
	var high := Vector2i((center + half - origin).ceil())
	for z in range(maxi(0, low.y), mini(side, high.y + 1)):
		for x in range(maxi(0, low.x), mini(side, high.x + 1)):
			grid.set_point_solid(Vector2i(x, z), true)

func _node(pos: Vector3) -> Vector2i:
	var point := Vector2(pos.x, pos.z)
	var id := Vector2i((point - origin).floor())
	for radius in range(0, 9):
		var best := Vector2i(-1, -1)
		var distance := INF
		for z in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(z)) != radius: continue
				var test := id + Vector2i(x, z)
				if not grid.is_in_boundsv(test) or grid.is_point_solid(test): continue
				var d := point.distance_squared_to(grid.get_point_position(test))
				if d < distance:
					distance = d
					best = test
		if best.x >= 0: return best
	return Vector2i(-1, -1)


## Streamed natural trees can cover an old authored station. Resolve to a
## nearby open street cell connected to the plaza before placing the person.
func station_point(preferred: Vector3) -> Vector3:
	var anchor := _node(Vector3(town.center.x + 0.5, 0, town.center.y + 0.5))
	var wanted := Vector2(preferred.x, preferred.z)
	var center := Vector2i((wanted - origin).floor())
	for radius in range(0, 13):
		var candidates: Array[Vector2i] = []
		for z in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				if maxi(absi(x), absi(z)) != radius: continue
				var cell := center + Vector2i(x, z)
				if not grid.is_in_boundsv(cell) or grid.is_point_solid(cell): continue
				candidates.append(cell)
		candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return grid.get_point_position(a).distance_squared_to(wanted) < grid.get_point_position(b).distance_squared_to(wanted))
		for cell in candidates:
			if anchor.x >= 0 and grid.get_id_path(anchor, cell).is_empty(): continue
			var p := grid.get_point_position(cell)
			var at := Vector3(p.x, world.ground_height(p.x, p.y), p.y)
			if _actors.any(func(actor) -> bool: return is_instance_valid(actor) and actor.global_position.distance_squared_to(at) < 1.0): continue
			# Retain exact authored placement when its own cell is already safe.
			return preferred if cell == center else at
	return preferred


## Sample a swept capsule footprint, including diagonal corner clearance and
## height changes. Used for path simplification and local pedestrian steering.
func line_clear(from: Vector3, to: Vector3) -> bool:
	var start := Vector2(from.x, from.z)
	var end := Vector2(to.x, to.z)
	var count := maxi(1, ceili(start.distance_to(end) / 0.25))
	var previous_height := NAN
	for i in count + 1:
		var point := start.lerp(end, float(i) / count)
		for offset: Vector2 in [Vector2.ZERO, Vector2(CLEARANCE, 0), Vector2(-CLEARANCE, 0), Vector2(0, CLEARANCE), Vector2(0, -CLEARANCE)]:
			var cell := Vector2i((point + offset - origin).floor())
			if not grid.is_in_boundsv(cell) or grid.is_point_solid(cell): return false
		var cell := Vector2i((point - origin).floor())
		var height := _heights[cell.y * side + cell.x]
		if not is_nan(previous_height) and absf(height - previous_height) > MAX_STEP: return false
		previous_height = height
	return true


func path(from: Vector3, to: Vector3) -> Array[Vector3]:
	_expire_blocks()
	var first := _node(from)
	var last := _node(to)
	var result: Array[Vector3] = []
	if first.x < 0 or last.x < 0: return result
	var points := grid.get_point_path(first, last)
	if points.is_empty(): return result
	var raw: Array[Vector3] = []
	for point in points:
		raw.append(Vector3(point.x, world.ground_height(point.x, point.y), point.y))
	# Do not turn back to the centre of the cell already occupied.
	if raw.size() > 1 and Vector2(raw[0].x - from.x, raw[0].z - from.z).length() < 0.8:
		raw.pop_front()
	if last == Vector2i((Vector2(to.x, to.z) - origin).floor()) and line_clear(raw[-1], to): raw[-1] = to
	var anchor := from
	var index := 0
	while index < raw.size():
		var end := index
		while end + 1 < raw.size() and line_clear(anchor, raw[end + 1]): end += 1
		result.append(raw[end])
		anchor = raw[end]
		index = end + 1
	return result


## Short, reachable errands, mostly along streets, with occasional longer
## trips. Avoid choosing a new destination across the whole island each time.
func wander_path(from: Vector3, rng: RandomNumberGenerator) -> Array[Vector3]:
	var reach := 32.0 if rng.randf() < 0.15 else 16.0
	var prefer_street := rng.randf() < 0.8
	for i in 12:
		var angle := rng.randf_range(-PI, PI)
		var point := from + Vector3(cos(angle), 0, sin(angle)) * rng.randf_range(5.0, reach)
		var cell := Vector2i((Vector2(point.x, point.z) - origin).floor())
		if not grid.is_in_boundsv(cell) or grid.is_point_solid(cell): continue
		if prefer_street and i < 8 and grid.get_point_weight_scale(cell) > 1.1: continue
		point = Vector3(origin.x + cell.x + 0.5, _heights[cell.y * side + cell.x], origin.y + cell.y + 0.5)
		var route := path(from, point)
		if not route.is_empty(): return route
	return []


## Unexpected runtime props get a short-lived blocked cell, so a failed path
## goes round them instead of being chosen again every few frames.
func block_temporarily(point: Vector3) -> void:
	var cell := Vector2i((Vector2(point.x, point.z) - origin).floor())
	if not grid.is_in_boundsv(cell): return
	if grid.is_point_solid(cell) and not _temporary.has(cell): return
	_temporary[cell] = Time.get_ticks_msec() + 4000
	grid.set_point_solid(cell, true)


func _expire_blocks() -> void:
	var now := Time.get_ticks_msec()
	for cell: Vector2i in _temporary.keys():
		if now >= int(_temporary[cell]):
			grid.set_point_solid(cell, false)
			_temporary.erase(cell)


func register_actor(actor: Node3D) -> void:
	if not _actors.has(actor): _actors.append(actor)


func unregister_actor(actor: Node3D) -> void:
	_actors.erase(actor)


## Shared, periodically refreshed buckets keep crowd avoidance cheap. Walkers
## pass on their right instead of selecting a random side every tick.
func steer(actor: Node3D, direction: Vector3) -> Vector3:
	var now := Time.get_ticks_msec()
	if now - _neighbors_checked > 150:
		_neighbors_checked = now
		_neighbors.clear()
		_actors = _actors.filter(func(n) -> bool: return is_instance_valid(n))
		var people: Array = _actors.duplicate()
		if world.is_inside_tree(): people.append_array(world.get_tree().get_nodes_in_group("local_player"))
		for person: Node3D in people:
			var cell := Vector2i(floori(person.global_position.x / 2.0), floori(person.global_position.z / 2.0))
			if not _neighbors.has(cell): _neighbors[cell] = []
			_neighbors[cell].append(person)
	var cell := Vector2i(floori(actor.global_position.x / 2.0), floori(actor.global_position.z / 2.0))
	var correction := Vector3.ZERO
	for z in range(-1, 2):
		for x in range(-1, 2):
			for person in _neighbors.get(cell + Vector2i(x, z), []):
				if not is_instance_valid(person) or person == actor: continue
				var away: Vector3 = actor.global_position - person.global_position
				away.y = 0.0
				var distance := away.length()
				if distance >= 1.35 or distance < 0.001 or absf(actor.global_position.y - person.global_position.y) > 1.5: continue
				if direction.dot(away / distance) > 0.4: continue
				var strength := 1.0 - distance / 1.35
				correction += away / distance * strength + Vector3(-direction.z, 0, direction.x) * strength * 0.7
	var steered := (direction + correction * 1.4).normalized()
	return steered if line_clear(actor.global_position, actor.global_position + steered * 0.65) else direction

func random_goal(rng: RandomNumberGenerator, outside := false) -> Vector3:
	for i in 160:
		var id := Vector2i(rng.randi_range(1, side - 2), rng.randi_range(1, side - 2))
		if grid.is_point_solid(id):
			continue
		var p := origin + Vector2(id) + Vector2.ONE * 0.5
		var from_center := p - Vector2(town.center)
		if outside and maxf(absf(from_center.x), absf(from_center.y)) < town.radius + 2:
			continue
		return Vector3(p.x, world.ground_height(p.x, p.y), p.y)
	return Vector3(town.center.x + 0.5, town.base_height + 1, town.center.y + 0.5)

func nearest_threat(pos: Vector3, reach: float) -> Node3D:
	var now := Time.get_ticks_msec()
	if now - _threat_checked > 150:
		_threat_checked = now
		_threats.clear()
		for node in world.get_tree().get_nodes_in_group("realm_creatures"):
			if node is Node3D and world.is_ancestor_of(node):
				var cell := Vector2i(floori(node.global_position.x / 16.0), floori(node.global_position.z / 16.0))
				if not _threats.has(cell): _threats[cell] = []
				_threats[cell].append(node)
	var nearest: Node3D
	var distance_squared := reach * reach
	var center := Vector2i(floori(pos.x / 16.0), floori(pos.z / 16.0))
	var ring := ceili(reach / 16.0)
	for z in range(-ring, ring + 1):
		for x in range(-ring, ring + 1):
			for node in _threats.get(center + Vector2i(x, z), []):
				if not is_instance_valid(node) or not node.has_method("is_alive") or not node.is_alive(): continue
				if node is Enemy and node.state in [Enemy.State.BURIED, Enemy.State.DEAD]: continue
				var d := Vector2(node.global_position.x - pos.x, node.global_position.z - pos.z).length_squared()
				if d < distance_squared:
					distance_squared = d
					nearest = node
	return nearest

func escape_path(from: Vector3, threat: Vector3, rng: RandomNumberGenerator) -> Array[Vector3]:
	var best: Array[Vector3] = []
	var score := -INF
	for i in 24:
		var goal := random_goal(rng)
		var distance := Vector2(goal.x - threat.x, goal.z - threat.z).length()
		var travel := Vector2(goal.x - from.x, goal.z - from.z).length()
		var value := distance - travel * 0.25
		if value <= score or distance < 15:
			continue
		var candidate := path(from, goal)
		if not candidate.is_empty():
			best = candidate
			score = value
	return best
