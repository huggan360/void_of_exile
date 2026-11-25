class_name CastleMarch
extends RefCounted
## One warband's road to the castle (docs/ENDGAME.md): a stand-in for
## EnemyPatrol on its pack. Idle members follow it: the leader (the March
## Standard) walks the route, the rest keep rank behind; when a fight drags
## them off the road they rejoin it at the nearest point ahead. Nothing moves
## before `starts_at` (the band musters at its camp).

var route: Array[Vector3] = []
var starts_at := 0.0  # Time ticks (s)
var _ahead := 0  # index of the route segment the band is on
var _stuck := {}  # actor id -> [last position, seconds without progress, sidestep sign]
const RANK := 2.2
const REACHED := 2.0


func _init(p_route: Array, p_starts_at: float) -> void:
	for point: Vector3 in p_route: route.append(point)
	starts_at = p_starts_at


func started() -> bool:
	return Time.get_ticks_msec() / 1000.0 >= starts_at


## Seconds before it marches (0 once it has started).
func wait_left() -> float:
	return maxf(0.0, starts_at - Time.get_ticks_msec() / 1000.0)


func direction(actor: Enemy, delta: float) -> Vector3:
	if not started(): return Vector3.ZERO
	var leader := actor.pack.leader
	if not is_instance_valid(leader) or not leader.is_alive():
		leader = null
		for member in actor.pack.members:
			if is_instance_valid(member) and member.is_alive():
				leader = member
				break
		actor.pack.leader = leader
	var target: Vector3
	if actor == leader:
		target = _carrot(actor.global_position)
		if target == Vector3.INF: return Vector3.ZERO
	else:
		# Ranks of three behind the leader, facing the way it walks.
		var index := maxi(0, actor.pack.members.find(actor) - 1)
		var heading := _heading(leader.global_position)
		var side := Vector3(-heading.z, 0, heading.x)
		target = leader.global_position - heading * RANK * (1 + index / 3) + side * RANK * (index % 3 - 1)
		if Vector2(actor.global_position.x - target.x, actor.global_position.z - target.z).length() < 1.0:
			return Vector3.ZERO
	var toward := target - actor.global_position
	toward.y = 0.0
	if toward.length() < 0.3: return Vector3.ZERO
	return _unstick(actor, toward.normalized(), delta)


## A point a few metres ahead on the route from wherever the band is now.
func _carrot(at: Vector3) -> Vector3:
	var p := Vector2(at.x, at.z)
	# The nearest point on the rest of the route.
	var best := INF
	var best_index := _ahead
	var from := Vector2(at.x, at.z)
	for i in range(_ahead, route.size()):
		var a := from if i == _ahead else Vector2(route[i - 1].x, route[i - 1].z)
		var b := Vector2(route[i].x, route[i].z)
		var d := _segment_distance(p, a, b)
		if d < best - 0.01:
			best = d
			best_index = i
	_ahead = best_index
	var goal := Vector2(route[_ahead].x, route[_ahead].z)
	if p.distance_to(goal) < REACHED:
		if _ahead >= route.size() - 1: return Vector3.INF
		_ahead += 1
		goal = Vector2(route[_ahead].x, route[_ahead].z)
	return Vector3(goal.x, 0, goal.y)


func _heading(at: Vector3) -> Vector3:
	var goal := route[mini(_ahead, route.size() - 1)]
	var d := Vector3(goal.x - at.x, 0, goal.z - at.z)
	return d.normalized() if d.length() > 0.5 else Vector3.FORWARD


func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(0.001, ab.length_squared()), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Walks round a trunk or log: if it makes no headway for a second it turns
## aside for a while, the other way next time.
func _unstick(actor: Enemy, dir: Vector3, delta: float) -> Vector3:
	var key := actor.get_instance_id()
	# [checkpoint position, seconds since it, seconds stuck, sidestep sign]
	var s: Array = _stuck.get(key, [actor.global_position, 0.0, 0.0, 1.0 if key % 2 else -1.0])
	s[1] = float(s[1]) + delta
	if float(s[1]) >= 0.5:
		var moved := Vector2(actor.global_position.x - s[0].x, actor.global_position.z - s[0].z).length()
		s[2] = float(s[2]) + 0.5 if moved < 0.3 else maxf(0.0, float(s[2]) - 0.5)
		s[0] = actor.global_position
		s[1] = 0.0
		if float(s[2]) > 3.0:
			s[2] = 0.0
			s[3] = -float(s[3])
	_stuck[key] = s
	if float(s[2]) >= 1.0: return dir.rotated(Vector3.UP, float(s[3]) * 1.1)
	return dir
