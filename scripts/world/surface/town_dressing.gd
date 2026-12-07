class_name TownDressing
extends Node3D
## Dresses the towns' streets like the concept art (surface.json settlements,
## "lanes" from the baker): squat stone posts along the sidewalks' outer edge
## with low mossy cobblestone walls between them, broken where houses, doors,
## stalls and lanterns stand, and benches you can sit on facing the street.
## Streams by distance (BUILD within reach, FREE beyond); clients only.

const BUILD := 240.0
const FREE := 320.0
const POST_EVERY := 7.0
const BENCH_EVERY := 26.0
const CHECK := 0.5

var world: IslandWorld
var _towns: Array = []
var _built := {}  # settlement index -> Node3D
var _timer := 0.0


static func create(p_world: IslandWorld) -> TownDressing:
	var d := TownDressing.new()
	d.name = "TownDressing"
	d.world = p_world
	d._towns = p_world.generator.map.data.get("settlements", [])
	return d


func update(pos: Vector3, delta: float) -> void:
	_timer -= delta
	if _timer > 0.0: return
	_timer = CHECK
	for i in _towns.size():
		var s: Dictionary = _towns[i]
		if not s.has("lanes"): continue
		var c: Array = s.center
		var d := Vector2(pos.x - float(c[0]), pos.z - float(c[1])).length() - float(s.radius)
		if d < BUILD and not _built.has(i):
			_built[i] = _dress(s)
			add_child(_built[i])
		elif d > FREE and _built.has(i):
			(_built[i] as Node).queue_free()
			_built.erase(i)


func _dress(s: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = str(s.name)
	# What the street furniture keeps clear of: houses (with room for their
	# doors), stalls, wells, lanterns and the plaza.
	var keep: Array = []
	for h: Dictionary in s.get("houses", []):
		var solid: Array = h.get("solid", [6, 6, 6])
		keep.append([Vector2(float(h.pos[0]), float(h.pos[2])), maxf(float(solid[0]), float(solid[2])) * 0.5 + 3.2])
	for p: Dictionary in s.get("props", []):
		var solid: Array = p.get("solid", [1, 1, 1])
		keep.append([Vector2(float(p.pos[0]), float(p.pos[2])), maxf(float(solid[0]), float(solid[2])) * 0.5 + 1.2])
	var center := Vector2(float(s.center[0]), float(s.center[1]))
	var plaza := float(s.get("plaza_radius", 0.0)) + 3.0
	var benches := 0
	var gaps := 0
	for lane: Dictionary in s.lanes:
		var pts: Array[Vector2] = []
		for p: Array in lane.points: pts.append(Vector2(float(p[0]), float(p[1])))
		if pts.size() < 3: continue
		var edge := float(lane.half) + float(lane.walk) + 0.45
		var walked := [0.0, 0.0]
		var last := [Vector3.INF, Vector3.INF]
		var bench_walk := BENCH_EVERY * 0.5
		var side_bench := 1.0
		for i in range(1, pts.size() - 1):
			var step := pts[i].distance_to(pts[i - 1])
			var dir := (pts[i + 1] - pts[i - 1]).normalized()
			var normal := Vector2(-dir.y, dir.x)
			bench_walk += step
			for k in 2:
				var sgn := 1.0 if k == 0 else -1.0
				walked[k] += step
				if walked[k] < POST_EVERY: continue
				walked[k] = 0.0
				var at := pts[i] + normal * sgn * edge
				if at.distance_to(center) < plaza or _blocked(keep, at, 0.0):
					last[k] = Vector3.INF
					continue
				var y := WorldProps.ground_under(world, at.x, at.y, 0.4)
				var post := WorldProps.stone_post(1.05)
				post.position = Vector3(at.x, y, at.y)
				post.rotation.y = atan2(dir.x, dir.y)
				root.add_child(post)
				var here := Vector3(at.x, y, at.y)
				var prev: Vector3 = last[k]
				if prev.is_finite() and prev.distance_to(here) < POST_EVERY * 1.6 and not _blocked(keep, Vector2((prev.x + here.x) * 0.5, (prev.z + here.z) * 0.5), 0.0):
					var a := prev.move_toward(here, 0.4)
					var b := here.move_toward(prev, 0.4)
					gaps += 1
					if gaps % 3 == 0:
						# Now and then a flower planter instead of a wall.
						var mid := (a + b) * 0.5
						var pl := WorldProps.planter(minf(a.distance_to(b) - 0.6, 2.4), gaps * 31 + roundi(mid.x))
						pl.position = Vector3(mid.x, WorldProps.ground_under(world, mid.x, mid.z, 0.9), mid.z)
						pl.rotation.y = atan2(b.x - a.x, b.z - a.z) + PI * 0.5
						root.add_child(pl)
					else:
						WorldProps.wall(root, a, b, 0.62, 0.48)
				last[k] = here
			if bench_walk >= BENCH_EVERY:
				bench_walk = 0.0
				side_bench = -side_bench
				var at := pts[i] + normal * side_bench * (edge + 0.9)
				if at.distance_to(center) >= plaza and not _blocked(keep, at, 1.2):
					var bench := WorldProps.bench(2.2, "bench:street:%d:%d" % [roundi(at.x), roundi(at.y)])
					bench.position = Vector3(at.x, WorldProps.ground_under(world, at.x, at.y, 1.0), at.y)
					# The seat faces the street (-Z of the bench towards the lane).
					var to_lane := -normal * side_bench
					bench.rotation.y = atan2(-to_lane.x, -to_lane.y)
					root.add_child(bench)
					keep.append([at, 2.0])
					benches += 1
	return root


func _blocked(keep: Array, at: Vector2, margin: float) -> bool:
	for k: Array in keep:
		if at.distance_to(k[0]) < float(k[1]) + margin: return true
	return false


## Signposts where each village's road meets the network, naming the village
## (the launch pad's says so); built once, small enough to keep.
static func road_signs(p_world: IslandWorld) -> Node3D:
	var root := Node3D.new()
	root.name = "RoadSigns"
	var towns: Array = p_world.generator.map.data.get("settlements", [])
	for r: Dictionary in p_world.generator.map.data.get("roads", []):
		if not r.get("spur", false) or r.points.size() < 4: continue
		var start := Vector2(float(r.points[0][0]), float(r.points[0][1]))
		var end := Vector2(float(r.points[-1][0]), float(r.points[-1][1]))
		var before := Vector2(float(r.points[-3][0]), float(r.points[-3][1]))
		var name := "Skyward Launch Pad"
		var best := 60.0
		for t: Dictionary in towns:
			var d := start.distance_to(Vector2(float(t.center[0]), float(t.center[1])))
			if d < best:
				best = d
				name = str(t.name)
		var dir := (end - before).normalized()
		var side := Vector2(-dir.y, dir.x)
		var at := end - dir * 5.0 + side * 3.2
		var sign := WorldProps.signpost(name)
		sign.position = Vector3(at.x, WorldProps.ground_under(p_world, at.x, at.y, 0.4), at.y)
		# The boards face the main road you arrive along.
		sign.rotation.y = atan2(dir.x, dir.y)
		root.add_child(sign)
	return root

