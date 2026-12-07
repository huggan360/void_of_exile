class_name RiverWalk
extends Node3D
## Stone parapets and lanterns along the great rivers' baked promenades.
## Furniture streams in small sections; crossings stay open for roads.

const CELL := 64
var world: IslandWorld
var _sites := {}
var _built := {}
var _timer := 0.0


static func create(p_world: IslandWorld) -> RiverWalk:
	var walk := RiverWalk.new()
	walk.name = "RiverWalk"
	walk.world = p_world
	walk._plan()
	return walk


func _plan() -> void:
	var map := world.generator.map
	for river: Dictionary in map.data.get("rivers", []):
		if not river.get("major", false): continue
		for i in range(4, river.points.size() - 4, 4):
			var p := Vector2(float(river.points[i][0]), float(river.points[i][1]))
			if p.length() < 500.0: continue
			var prev := Vector2(float(river.points[i - 4][0]), float(river.points[i - 4][1]))
			var ahead := Vector2(float(river.points[i + 4][0]), float(river.points[i + 4][1]))
			var dir := (ahead - prev).normalized()
			var normal := Vector2(-dir.y, dir.x)
			var width := float(river.width[i])
			for side: float in [-1.0, 1.0]:
				var at := p + normal * side * (width + 1.0)
				if map.cell_ground(floori(at.x), floori(at.y)) != SurfaceMap.Mat.SIDEWALK: continue
				if map.cell_flags(floori(at.x), floori(at.y)) & (SurfaceMap.ROAD | SurfaceMap.TOWN | SurfaceMap.BRIDGE): continue
				var y := world.ground_height(at.x, at.y)
				# Retaining walls stop at waterfalls and stairs rather than floating.
				var end := at + dir * 6.0
				var y1 := world.ground_height(end.x, end.y)
				if absf(y1 - y) < 0.65 and map.cell_ground(floori(end.x), floori(end.y)) == SurfaceMap.Mat.SIDEWALK and not (map.cell_flags(floori(end.x), floori(end.y)) & SurfaceMap.ROAD):
					_store(at, {type = "wall", a = Vector3(at.x, y - 0.1, at.y), b = Vector3(end.x, y1 - 0.1, end.y)})
				if i % 12 == 0:
					var lamp := p + normal * side * (width + 2.4)
					_store(lamp, {type = "lamp", at = lamp, facing = -normal * side})
				if i % 48 == 0:
					var bench := p + normal * side * (width + 3.8)
					if map.cell_water(floori(bench.x), floori(bench.y)) == 0 and absf(world.ground_height(bench.x, bench.y) - y) < 0.8:
						_store(bench, {type = "bench", at = bench, facing = -normal * side})


func _store(at: Vector2, record: Dictionary) -> void:
	var key := Vector2i(floori(at.x / CELL), floori(at.y / CELL))
	if not _sites.has(key): _sites[key] = []
	_sites[key].append(record)


func update(pos: Vector3, delta: float) -> void:
	_timer -= delta
	if _timer > 0.0: return
	_timer = 0.1
	var at := Vector2(pos.x, pos.z)
	var nearest := Vector2i.ZERO
	var best := INF
	for key: Vector2i in _sites:
		var distance := (Vector2(key) * CELL + Vector2.ONE * CELL * 0.5).distance_to(at)
		if _built.has(key):
			if distance > 260.0:
				(_built[key] as Node).queue_free()
				_built.erase(key)
		elif distance < 190.0 and distance < best:
			best = distance
			nearest = key
	if is_finite(best): _build_section(nearest)


func _build_section(key: Vector2i) -> void:
	var root := Node3D.new()
	add_child(root)
	_built[key] = root
	for record: Dictionary in _sites[key]:
		if record.type == "wall":
			WorldProps.wall(root, record.a, record.b, 0.65, 0.5)
			continue
		var at: Vector2 = record.at
		var node: Node3D
		if record.type == "lamp": node = WorldProps.lantern_post(3.8)
		else: node = WorldProps.bench(2.2, "bench:river:%d:%d" % [roundi(at.x), roundi(at.y)])
		node.position = Vector3(at.x, WorldProps.ground_under(world, at.x, at.y, 0.6), at.y)
		var facing: Vector2 = record.facing
		node.rotation.y = atan2(facing.x, facing.y) + (PI if record.type == "bench" else 0.0)
		root.add_child(node)
