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
		if r.get("mount", false):
			_dress(r.points)


func _dress(raw: Array) -> void:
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
			var at := pts[i] + normal * side * EDGE
			var post := WorldProps.lantern_post(4.2, true)
			post.position = Vector3(at.x, y, at.y)
			# The arm reaches over the road (+Z towards the centre line).
			var inward := -normal * side
			post.rotation.y = atan2(inward.x, inward.y)
			add_child(post)
		if since_wall < WALL_STEP: continue
		since_wall = 0.0
		for k in 2:
			var s := 1.0 if k == 0 else -1.0
			var edge := pts[i] + normal * s * EDGE
			var beyond := pts[i] + normal * s * (EDGE + 1.6)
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
	# Archways where the road leaves the woods and where it arrives on the summit.
	for end in [[pts[2], pts[6]], [pts[pts.size() - 3], pts[pts.size() - 7]]]:
		var at: Vector2 = end[0]
		var back: Vector2 = end[1]
		var dir: Vector2 = (at - back).normalized()
		var arch := WorldProps.archway(10.6, 7.5)
		arch.position = Vector3(at.x, WorldProps.ground_under(world, at.x, at.y, 5.0), at.y)
		arch.rotation.y = atan2(dir.x, dir.y)
		add_child(arch)
