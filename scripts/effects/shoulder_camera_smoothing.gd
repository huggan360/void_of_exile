class_name ShoulderCameraSmoothing
extends RefCounted
## A small visual follow delay. Input and the player's movement stay immediate.
## Smooth the orbit rotation and its anchor, keeping the intended camera reach.
const FOLLOW_RATE := 24.0
const TURN_RATE := 26.0
const MAX_FOLLOW_LAG := 0.5
const TELEPORT_DISTANCE := 8.0
## Frame the character on the left, with the right shoulder beside a clear
## centre sightline. Shared by ground worlds and walking on planets.
const OFFSET := Vector3(1.6, 0.95, 6.5)
const FOV := 62.0
## The close shoulder view (in houses, rooms and bars): just behind and over
## the right shoulder, wider. It replaced first person everywhere on foot.
const CLOSE_OFFSET := Vector3(1.05, 0.55, 2.9)
const CLOSE_FOV := 72.0
const COLLISION_RADIUS := 0.2
## After an obstruction pulled the camera in, it eases back out at this rate.
const REACH_RETURN_RATE := 4.0
static var _probe: SphereShape3D
var _ready := false
var _focus := Vector3.ZERO
var _last_focus := Vector3.ZERO
var _basis := Basis.IDENTITY
var _reach := INF

func reset() -> void:
	_ready = false
	_reach = INF

func follow(wanted: Transform3D, focus: Vector3, delta: float) -> Transform3D:
	if not _ready or focus.distance_to(_last_focus) > TELEPORT_DISTANCE:
		_ready = true
		_focus = focus
		_basis = wanted.basis.orthonormalized()
	else:
		var dt := maxf(delta, 0.0)
		_focus = _focus.lerp(focus, 1.0 - exp(-FOLLOW_RATE * dt))
		_focus = focus + (_focus - focus).limit_length(MAX_FOLLOW_LAG)
		_basis = _basis.slerp(wanted.basis.orthonormalized(), 1.0 - exp(-TURN_RATE * dt)).orthonormalized()
	_last_focus = focus
	var offset := wanted.basis.inverse() * (wanted.origin - focus)
	return Transform3D(_basis, _focus + _basis * offset)


## constrain(), but once the way is clear again the camera eases back out
## instead of snapping (a trunk or a post passing between it and the
## character threw it in and out within a few frames). Pulling in stays
## immediate, so it never sees through a wall.
func constrain_eased(space: PhysicsDirectSpaceState3D, pivot: Vector3, pose: Transform3D, exclude: Array[RID], delta: float) -> Transform3D:
	var arm := pose.origin - pivot
	var full := arm.length()
	if full < 0.0001: return pose
	var allowed := constrain(space, pivot, pose, exclude).origin.distance_to(pivot)
	if allowed < _reach: _reach = allowed
	else: _reach = lerpf(_reach, allowed, 1.0 - exp(-REACH_RETURN_RATE * maxf(delta, 0.0)))
	pose.origin = pivot + arm * (_reach / full)
	return pose


## Sweep the camera's volume, so its near plane cannot poke through corners
## even when the centre ray is clear. Only retract as far as the obstruction.
static func constrain(space: PhysicsDirectSpaceState3D, pivot: Vector3, pose: Transform3D, exclude: Array[RID]) -> Transform3D:
	var motion := pose.origin - pivot
	if motion.length_squared() < 0.0001: return pose
	if _probe == null:
		_probe = SphereShape3D.new()
		_probe.radius = COLLISION_RADIUS
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _probe
	query.transform = Transform3D(Basis.IDENTITY, pivot)
	query.motion = motion
	query.collision_mask = Player.TERRAIN_LAYER | Player.OBSTACLE_LAYER
	query.exclude = exclude
	query.margin = 0.02
	var fractions := space.cast_motion(query)
	if not fractions.is_empty() and fractions[0] < 1.0:
		pose.origin = pivot + motion * maxf(0.0, fractions[0] - 0.03 / motion.length())
	return pose
