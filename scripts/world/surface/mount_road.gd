class_name MountRoad
extends Node3D
## Dresses the Mother Mount's spiral road (surface.json roads, "mount": true):
## iron lantern posts along both sides, a low stone parapet wherever the road
## runs along a drop, and stone archways with banners where it leaves the woods
## and where it reaches the summit. Clients only.

const LANTERN_EVERY := 26.0
const EDGE := 5.3          # centre to the outer edge of the sidewalk (mother_mount.py ROAD_HALF + WALK + a little)
const DROP := 1.3          # how far the ground must fall away for a parapet
const WALL_STEP := 4.0

## The IslandWorld (or the world editor's stand-in): generator.map, ground_height(x, z).
var world


static func build(p_world: Object) -> MountRoad:
	var road := MountRoad.new()
	road.name = "MountRoad"
	road.world = p_world
	return road


func _ready() -> void:
	for r: Dictionary in world.generator.map.data.get("roads", []):
		if r.get("mount", false) and not r.get("connector", false):
			_dress(r.points, not r.get("ring", false), 2.9 if r.get("ring", false) else EDGE)
	for st: Dictionary in world.generator.map.data.get("stairways", []):
		_stairway(st)


## A grand stone stairway up the first wall: low walls stepping up both sides,
## lampposts at its foot and head, a banner archway at its foot.
func _stairway(st: Dictionary) -> void:
	var pts: Array[Vector2] = []
	for p: Array in st.points: pts.append(Vector2(float(p[0]), float(p[1])))
	if pts.size() < 3: return
	var edge := float(st.half) + 0.55
	var foot_dir := (pts[1] - pts[0]).normalized()
	var head_dir := (pts[-1] - pts[-2]).normalized()
	for k in 2:
		var sgn := 1.0 if k == 0 else -1.0
		var prev := Vector3.INF
		for i in range(0, pts.size(), 2):
			var tangent := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var normal := Vector2(-tangent.y, tangent.x)
			var at := pts[i] + normal * sgn * edge
			var here := Vector3(at.x, world.ground_height(pts[i].x, pts[i].y) - 0.05, at.y)
			if prev.is_finite(): WorldProps.wall(self, prev, here, 0.85, 0.6)
			prev = here
	for end in [[pts[0], foot_dir], [pts[-1], -head_dir]]:
		var foot: Vector2 = end[0]
		var face: Vector2 = end[1]
		var normal := Vector2(-face.y, face.x)
		for k in 2:
			var sgn := 1.0 if k == 0 else -1.0
			var at := foot + normal * sgn * (edge + 1.2) - face * 1.5
			var post := WorldProps.lantern_post(4.2, true)
			post.position = Vector3(at.x, WorldProps.ground_under(world, at.x, at.y, 0.5), at.y)
			var inward := -normal * sgn
			post.rotation.y = atan2(inward.x, inward.y)
			add_child(post)
	var arch := WorldProps.archway(float(st.half) * 2.0 + 0.6, 7.0)
	var at0 := pts[0] - foot_dir * 2.0
	arch.position = Vector3(at0.x, WorldProps.ground_under(world, at0.x, at0.y, 4.0), at0.y)
	arch.rotation.y = atan2(foot_dir.x, foot_dir.y)
	add_child(arch)


func _dress(raw: Array, arches := true, edge_distance := EDGE) -> void:
	var pts: Array[Vector2] = []
	for p: Array in raw: pts.append(Vector2(float(p[0]), float(p[1])))
	if pts.size() < 4: return
	var walked := 0.0
	var side := 1.0
	var wall_from := [Vector3.INF, Vector3.INF]  # per side: where the current parapet run began
	var since_wall := 0.0
	for i in range(1, pts.size() - 1):
		var step := pts[i].distance_to(pts[i - 1])
		walked += step
		since_wall += step
		var dir := (pts[i + 1] - pts[i - 1]).normalized()
		var normal := Vector2(-dir.y, dir.x)
		var y: float = world.ground_height(pts[i].x, pts[i].y)
		if walked >= LANTERN_EVERY:
			walked = 0.0
			side = -side
			var at := pts[i] + normal * side * edge_distance
			var post := WorldProps.lantern_post(4.2, true)
			post.position = Vector3(at.x, WorldProps.ground_under(world, at.x, at.y, 0.4), at.y)
			# The arm reaches over the road (+Z towards the centre line).
			var inward := -normal * side
			post.rotation.y = atan2(inward.x, inward.y)
			add_child(post)
		if since_wall < WALL_STEP: continue
		since_wall = 0.0
		for k in 2:
			var s := 1.0 if k == 0 else -1.0
			var edge := pts[i] + normal * s * edge_distance
			var beyond := pts[i] + normal * s * (edge_distance + 1.6)
			var falls: bool = world.ground_height(beyond.x, beyond.y) < y - DROP
			var here := Vector3(edge.x, y - 0.1, edge.y)
			if falls:
				if not (wall_from[k] as Vector3).is_finite():
					wall_from[k] = here
				elif (wall_from[k] as Vector3).distance_to(here) >= 7.9:
					WorldProps.wall(self, wall_from[k], here)
					wall_from[k] = here
			else:
				if (wall_from[k] as Vector3).is_finite() and (wall_from[k] as Vector3).distance_to(here) > 1.0:
					WorldProps.wall(self, wall_from[k], here)
				wall_from[k] = Vector3.INF
	# An archway where the spiral arrives on the summit.
	if not arches: return
	for end in [[pts[pts.size() - 3], pts[pts.size() - 7]]]:
		var at: Vector2 = end[0]
		var back: Vector2 = end[1]
		var dir: Vector2 = (at - back).normalized()
		var arch := WorldProps.archway(10.6, 7.5)
		arch.position = Vector3(at.x, WorldProps.ground_under(world, at.x, at.y, 5.0), at.y)
		arch.rotation.y = atan2(dir.x, dir.y)
		add_child(arch)
