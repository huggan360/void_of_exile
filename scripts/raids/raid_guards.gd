class_name RaidGuards
extends RefCounted
## Instance-wide server navigation and alarm memory. Routes use the authored 2 m
## cells, with no diagonals through corners. Clients only receive Enemy snapshots.
enum Stage { PATROL, SUSPICIOUS, INVESTIGATE, ALERTED, SEARCH }
var world: RaidWorld
var grid := AStarGrid2D.new()
# Plan rectangles cover the entry and the exit portal, including the narrow
# southern spoke before the observatory's first sentry.
const ARRIVAL := {
	"manor": Rect2i(20, 30, 10, 5),
	"maze": Rect2i(23, 40, 6, 5),
	"fortress": Rect2i(23, 36, 8, 6),
	"catacombs": Rect2i(24, 38, 8, 5),
	"observatory": Rect2i(23, 46, 6, 5),
}
var arrival: Rect2i
var patrol_grid := AStarGrid2D.new()
var routes := {}
var last_known := Vector3.ZERO
var alarm_serial := 0
var alarm_until := 0.0
var _origin := Vector2.ZERO
var _plan: Array
var _guards: Array[Guard] = []

func _init(raid: RaidWorld) -> void:
	world = raid
	_plan = RaidPlans.PLANS[world.site.style]
	_origin = Vector2(-int(_plan[0].length()) / 2 * 2, -_plan.size() / 2 * 2)
	arrival = ARRIVAL[world.site.style]
	for nav: AStarGrid2D in [grid, patrol_grid]:
		nav.region = Rect2i(0, 0, _plan[0].length(), _plan.size())
		nav.cell_size = Vector2(2, 2)
		nav.offset = _origin + Vector2.ONE
		nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
		nav.update()
		for z in _plan.size():
			for x in _plan[z].length():
				var point := Vector2i(x, z)
				nav.set_point_solid(point, not RaidInterior.is_open(_plan, point) or (nav == patrol_grid and arrival.has_point(point)))

func sheltered(at: Vector3) -> bool:
	return arrival.has_point(cell(at))


func cell(at: Vector3) -> Vector2i:
	return Vector2i(((Vector2(at.x, at.z) - _origin) / 2.0).floor())

func path(from: Vector3, to: Vector3, patrol := false) -> PackedVector2Array:
	var nav := patrol_grid if patrol else grid
	var a := cell(from)
	var b := cell(to)
	if not grid.is_in_boundsv(a) or not grid.is_in_boundsv(b) or nav.is_point_solid(a) or nav.is_point_solid(b): return PackedVector2Array()
	return nav.get_point_path(a, b)

## Each group loops from its post to two nearby posts or room centers and home.
func route(at: Vector3) -> PackedVector3Array:
	var result := PackedVector3Array([at])
	var candidates: Array[Vector3] = []
	for p: Vector3 in world.layout.spots.posts:
		if p.distance_to(at) > 3.0: candidates.append(p)
	for i in world.layout.rooms.size():
		var p := world.layout.point(i)
		if p.distance_to(at) > 3.0: candidates.append(p)
	candidates.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(at) < b.distance_squared_to(at))
	for p in candidates:
		var points := path(result[result.size() - 1], p, true)
		if points.size() > 2 and points.size() < 60:
			result.append(p)
			if result.size() == 3: break
	return result

func attach(pack: EnemyPack) -> void:
	var at: Vector3 = pack.site.pos
	var key := str(pack.site.id)
	if not routes.has(key): routes[key] = route(at)
	var patrol := Patrol.new()
	patrol.manager = self
	pack.patrol = patrol
	if not is_instance_valid(pack.leader) and not pack.members.is_empty(): pack.leader = pack.members[0]
	for i in pack.members.size():
		var actor := pack.members[i]
		if actor.is_boss(): continue
		var guard := Guard.new()
		guard.manager = self
		guard.actor = actor
		guard.route_points = routes[key]
		guard.home = at
		guard.goal = at
		guard.last_seen = at
		# Every fourth group holds a doorway; the rest walk their loop.
		guard.standing = int(pack.site.get("guard_index", 0)) % 4 == 0
		guard.route_index = 1 if guard.route_points.size() > 1 else 0
		if guard.standing and not sheltered(actor.global_position): guard.home = actor.global_position
		guard.spacing = 1.4 + i * 0.9
		var approach := path(at, guard.route_points[1]) if guard.route_points.size() > 1 else PackedVector2Array()
		if approach.size() > 1:
			var toward := approach[1] - approach[0]
			guard.watch_yaw = atan2(-toward.x, -toward.y)
		guard.clock = float(i) * 0.8
		actor.raid_guard = guard
		_guards.append(guard)
		if Time.get_ticks_msec() * 0.001 < alarm_until: guard.alert(last_known, alarm_serial)

## A hit or full suspicion wakes the whole instance, including packs yet to spawn.
func alarm(at: Vector3) -> void:
	last_known = at
	alarm_serial += 1
	alarm_until = Time.get_ticks_msec() * 0.001 + 18.0
	world.wake()
	for i in range(_guards.size() - 1, -1, -1):
		var guard := _guards[i]
		if not is_instance_valid(guard.actor):
			_guards.remove_at(i)
		else:
			guard.alert(at, alarm_serial)

## Share sightings without resetting every guard's search timer every physics tick.
func report(at: Vector3) -> void:
	last_known = at
	alarm_until = Time.get_ticks_msec() * 0.001 + 12.0

class Patrol extends RefCounted:
	var manager: RaidGuards
	func direction(actor: Enemy, _delta: float) -> Vector3:
		return actor.raid_guard.move if actor.raid_guard != null else Vector3.ZERO

class Guard extends RefCounted:
	var manager: RaidGuards
	var actor: Enemy
	var stage := Stage.PATROL
	var route_points := PackedVector3Array()
	var route_index := 0
	var home := Vector3.ZERO
	var goal := Vector3.ZERO
	var last_seen := Vector3.ZERO
	var move := Vector3.ZERO
	var standing := false
	var spacing := 1.4
	var watch_yaw := 0.0
	var clock := 0.0
	var timer := 0.0
	var lost := 0.0
	var suspicion := 0.0
	var last_sent := 0.0
	var sense_timer := 0.0
	var seen_player: Node3D
	var heard_only := false
	var travel := PackedVector2Array()
	var cursor := 0
	var repath := 0.0
	var serial := 0
	var active_sighting := false

	func alert(at: Vector3, generation: int) -> void:
		stage = Stage.ALERTED
		last_seen = at
		goal = at
		serial = generation
		lost = 0.0
		suspicion = 1.0
		repath = 0.0

	func _sense() -> void:
		seen_player = null
		heard_only = false
		var nearest := INF
		for p: Node3D in actor.director.players:
			if not is_instance_valid(p) or p.frozen or manager.sheltered(p.global_position): continue
			var offset := p.global_position - actor.global_position
			offset.y = 0
			var distance := offset.length()
			if distance >= RaidWorld.SIGHT or distance >= nearest: continue
			var crouched := manager.world._crouching(p)
			var heard := distance < RaidWorld.HEAR * (0.6 if crouched else 1.0)
			var visible := distance > 0.01 and actor.facing_dir().dot(offset / distance) > RaidWorld.SIGHT_COS
			if (heard or visible) and manager.world._clear(actor.global_position, p.global_position):
				seen_player = p
				heard_only = not visible
				nearest = distance

	## Perception runs at 5 Hz. Paths refresh only while travelling, at most once
	## a second. Path cursors avoid removing or allocating arrays each frame.
	func tick(delta: float) -> void:
		clock += delta
		timer = maxf(0, timer - delta)
		repath -= delta
		sense_timer -= delta
		move = Vector3.ZERO
		actor.face_override = Vector3.ZERO
		if sense_timer <= 0:
			sense_timer = 0.2
			_sense()
		var contact: bool = is_instance_valid(seen_player) and not seen_player.frozen and not manager.sheltered(seen_player.global_position)
		if contact:
			last_seen = seen_player.global_position
			var distance := actor.global_position.distance_to(last_seen)
			var near := clampf(1.0 - distance / RaidWorld.SIGHT, 0.15, 1.0)
			suspicion = minf(1, suspicion + delta / RaidWorld.SUSPICION_TIME * near * (0.4 if manager.world._crouching(seen_player) else 1.0) * (0.8 if heard_only else 1.0))
			if stage == Stage.PATROL:
				stage = Stage.SUSPICIOUS
				timer = 0.65
			if suspicion >= 1.0 and stage != Stage.ALERTED:
				manager.alarm(last_seen)
		else:
			suspicion = maxf(0, suspicion - delta * RaidWorld.SUSPICION_FADE)
		actor.state = Enemy.State.IDLE
		match stage:
			Stage.PATROL:
				if standing:
					goal = home
					if _distance(home) > 0.7: move = _travel(delta)
					else: actor.face_override = Vector3.FORWARD.rotated(Vector3.UP, watch_yaw + sin(clock * 0.35) * 1.3)
				elif is_instance_valid(actor.pack.leader) and actor.pack.leader != actor and actor.pack.leader.is_alive():
					goal = actor.pack.leader.global_position
					if _distance(goal) > spacing: move = _travel(delta)
				else:
					actor.pack.leader = actor
					goal = route_points[route_index]
					if _distance(goal) < 0.65:
						route_index = (route_index + 1) % route_points.size()
						watch_yaw = actor._facing
						timer = 2.0
						goal = route_points[route_index]
						repath = 0
					if timer <= 0:
						move = _travel(delta)
					else:
						actor.face_override = Vector3.FORWARD.rotated(Vector3.UP, watch_yaw + sin(timer * PI) * 1.05)
			Stage.SUSPICIOUS:
				actor.face_override = last_seen - actor.global_position
				if timer <= 0:
					stage = Stage.INVESTIGATE
					goal = last_seen
					timer = 15.0
					repath = 0
			Stage.INVESTIGATE:
				goal = last_seen
				move = _travel(delta)
				if _distance(goal) < 1.0 or timer <= 0: _search()
			Stage.ALERTED:
				if contact:
					lost = 0
					manager.report(last_seen)
					actor._target = seen_player
					actor._target_timer = 0.3
					actor.face_override = last_seen - actor.global_position
					actor.state = Enemy.State.ACTIVE
					goal = last_seen
				else:
					lost += delta
					goal = manager.last_known
					move = _travel(delta)
					if (lost > 3.0 and _distance(goal) < 1.5) or (lost > 18.0 and Time.get_ticks_msec() * 0.001 >= manager.alarm_until): _search()
			Stage.SEARCH:
				actor.face_override = Vector3.FORWARD.rotated(Vector3.UP, clock * 1.2)
				if timer <= 0:
					stage = Stage.PATROL
					suspicion = 0.0
					repath = 0
		# Visibility/attacks stop as soon as the last contact is lost.
		if active_sighting and actor.state != Enemy.State.ACTIVE:
			actor._volleys.clear()
			for i in actor._windups.size(): actor._windups[i] = -1.0
		active_sighting = actor.state == Enemy.State.ACTIVE
		_send_suspicion()

	func _search() -> void:
		stage = Stage.SEARCH
		timer = 7.0
		move = Vector3.ZERO

	func _distance(at: Vector3) -> float:
		return Vector2(at.x - actor.global_position.x, at.z - actor.global_position.z).length()

	func _travel(_delta: float) -> Vector3:
		if repath <= 0:
			travel = manager.path(actor.global_position, goal, stage == Stage.PATROL and not manager.sheltered(actor.global_position))
			cursor = 1 if travel.size() > 1 else 0
			repath = 1.0
		if travel.is_empty(): return Vector3.ZERO
		while cursor < travel.size():
			var offset := Vector3(travel[cursor].x - actor.global_position.x, 0, travel[cursor].y - actor.global_position.z)
			if offset.length() > 0.35: return offset.normalized()
			cursor += 1
		var remaining := goal - actor.global_position
		remaining.y = 0.0
		return remaining.normalized() if remaining.length() > 0.35 else Vector3.ZERO

	func _send_suspicion() -> void:
		if absf(suspicion - last_sent) > 0.08 or (suspicion == 0 and last_sent > 0):
			last_sent = suspicion
			if Net.is_server(): Net.server._to_realm(manager.world.realm_id, Vector3.INF, ["raid", "sus", actor.net_id, snappedf(suspicion, 0.01)])

## Break manager/guard references when the instance closes.
func release() -> void:
	for guard in _guards:
		if is_instance_valid(guard.actor):
			guard.actor.raid_guard = null
			if guard.actor.pack != null: guard.actor.pack.patrol = null
		guard.manager = null
		guard.actor = null
	_guards.clear()
	world = null
