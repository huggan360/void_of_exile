extends Node3D

var failures := 0
var checks := 0

class Threat extends Node3D:
	func is_alive() -> bool: return true


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func body(at: Vector3, size: Vector3, layer: int) -> void:
	var solid := StaticBody3D.new()
	solid.position = at
	solid.collision_layer = layer
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	solid.add_child(collision)
	add_child(solid)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := GameWorld.new()
	add_child(world)
	var plan := VillageFeature.new()
	plan.radius = 18
	plan.props.append({pos = Vector3.ZERO, solid_size = Vector3(2, 3, 5)})
	var nav := TownNavigation.new(plan, world)
	var start := Vector3(-6.5, 0, 0.5)
	var finish := Vector3(6.5, 0, 0.5)
	var path := nav.path(start, finish)
	check(path.size() >= 3, "Path bends around the obstacle")
	var last := start
	for point in path:
		check(nav.line_clear(last, point), "Simplified path has full clearance")
		last = point
	var straight := nav.path(Vector3(-8.5, 0, 8.5), Vector3(8.5, 0, 8.5))
	check(straight.size() == 1, "Open paths have no grid zigzag")
	nav.block_temporarily(Vector3(-4.5, 0, 8.5))
	check(not nav.line_clear(Vector3(-8.5, 0, 8.5), Vector3(8.5, 0, 8.5)), "Runtime obstruction blocks the repeated path")
	var threat := Threat.new()
	world.add_child(threat)
	threat.position = Vector3(4, 0, 4)
	threat.add_to_group("realm_creatures")
	check(nav.nearest_threat(Vector3(4, 0, 8), 13.0) == threat, "Spatial threat lookup finds nearby creatures")
	check(nav.nearest_threat(Vector3(-20, 0, -20), 13.0) == null, "Spatial threat lookup excludes distant creatures")
	threat.free()
	check(nav.nearest_threat(Vector3(4, 0, 8), 13.0) == null, "Retired creatures cannot remain a threat")
	var actors: Array[TownNPC] = []
	body(Vector3(0, -0.5, 0), Vector3(60, 1, 60), Player.TERRAIN_LAYER)
	body(Vector3(0, 1.5, 0), Vector3(2, 3, 5), Player.OBSTACLE_LAYER)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 10, 40)
	add_child(camera)
	# Both walkers are farther than the old 25 m three-tick threshold.
	for spec in [{pos = start, goal = finish}, {pos = Vector3(-8.5, 0, -8.5), goal = Vector3(12.5, 0, -8.5)}]:
		var npc := TownNPC.new().setup({role = "villager", pos = spec.pos, stationary = true, seed = 39, route = [spec.pos]}, nav)
		add_child(npc)
		actors.append(npc)
		for i in 3: await get_tree().physics_frame
		npc.walk_to(spec.goal)
		npc._pace = 2.5
	var max_motion := 0.0
	var stopped_ticks := 0
	var previous := actors[1].position
	for i in 600:
		await get_tree().physics_frame
		var moved := Vector2(actors[1].position.x - previous.x, actors[1].position.z - previous.z).length()
		if i > 30 and i < 180:
			max_motion = maxf(max_motion, moved)
			if moved < 0.001: stopped_ticks += 1
		previous = actors[1].position
		check(not (absf(actors[0].position.x) < 1.25 and absf(actors[0].position.z) < 2.5), "Walker stays outside the prop")
	check(stopped_ticks == 0, "Visible walking never skips physics ticks")
	check(max_motion < 0.065, "Visible walking never makes three-tick jumps")
	check(Vector2(actors[0].position.x - finish.x, actors[0].position.z - finish.z).length() < 0.5, "Walker reaches the other side of a real obstacle")
	var listener := Node3D.new()
	add_child(listener)
	listener.position = actors[0].position + Vector3.RIGHT * 3
	actors[0].listen_to(listener)
	var talking_position := actors[0].position
	for i in 30: await get_tree().physics_frame
	check(actors[0].position == talking_position and actors[0].velocity == Vector3.ZERO, "Conversation holds position")
	check(absf(angle_difference(actors[0]._yaw, -PI * 0.5)) < 0.2, "Conversation faces the player")
	print("NPC MOTION: %d checks, %d failures; max walking tick %.4f m, skipped ticks %d" % [checks, failures, max_motion, stopped_ticks])
	get_tree().quit(1 if failures else 0)
