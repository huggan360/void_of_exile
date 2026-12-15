class_name TownNPC
extends CharacterBody3D
## Outdoor shopkeepers and roaming residents. All flee creatures, then settle
## or return to their street-side station once the danger has passed.
var spec: Dictionary
var model: CreatureModel
var navigation: TownNavigation
var scared := false
var _waypoint := 0
var _wait := 0.0
var _rng := RandomNumberGenerator.new()
var _yaw := 0.0
var _path: Array[Vector3] = []
var _scan := 0.0
var _far_check := 0.0
var _far := false
var _previous_position := Vector3.ZERO
var _previous_yaw := 0.0
var _render_ready := false
var _draw_y := NAN
var _visual := Node3D.new()
var _animation_ratio := 0.0
var _goal := Vector3.INF
var _request_left := 0.0
var _stuck := 0.0
var _steer_left := 0.0
var _steering := Vector3.ZERO
var _pace := 1.1
var _idle_yaw := 0.0
const ACCELERATION := 3.5
var _safe_time := 0.0
var _repath := 0.0
var _alarm := Label3D.new()
## The player talking to it (it stops and faces them), or null.
var _listening: Node3D

func setup(record: Dictionary, town_navigation: TownNavigation = null) -> TownNPC:
	spec = record.duplicate(true)
	navigation = town_navigation
	_rng.seed = int(spec.seed)
	_waypoint = _rng.randi_range(0, maxi(0, spec.route.size() - 1))
	_pace = _rng.randf_range(0.95, 1.25)
	_scan = _rng.randf_range(0.0, 0.25)
	_far_check = _rng.randf_range(0.0, 0.5)
	_steer_left = _rng.randf_range(0.0, 0.15)
	_wait = _rng.randf_range(0.5, 3.0)
	# A barkeep behind the counter stays exactly there: the town grid counts the
	# whole bar house as solid and would push them out into the street.
	position = navigation.station_point(spec.pos) if navigation != null and not _fixed() else spec.pos
	spec.pos = position
	return self

func _fixed() -> bool:
	return spec.get("story", false) or spec.get("indoors", false)

func _ready() -> void:
	collision_layer = 0
	collision_mask = Player.TERRAIN_LAYER | Player.OBSTACLE_LAYER
	floor_snap_length = 1.1
	model = CreatureModel.new(str(spec.get("model", "npc_" + str(spec.role))))
	add_child(_visual)
	_visual.add_child(model)
	if navigation: navigation.register_actor(self)
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.27
	capsule.height = 1.3
	collider.shape = capsule
	collider.position.y = 0.65
	add_child(collider)
	_alarm.text = "!"
	_alarm.font_size = 55
	_alarm.pixel_size = 0.007
	_alarm.modulate = Color("#ffd09a")
	_alarm.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_alarm.position.y = QuestMarker.model_top(self) + 0.45
	_alarm.visible = false
	_visual.add_child(_alarm)
	if spec.stationary:
		var title := Label3D.new()
		title.text = str(spec.get("title", str(spec.role).capitalize()))
		title.font_size = 30
		title.pixel_size = 0.004
		title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		title.position.y = QuestMarker.model_top(self) + 0.35
		_visual.add_child(title)
	_yaw = _open_yaw(float(spec.get("yaw", 0.0)))
	spec.yaw = _yaw
	model.rotation.y = _yaw
	_idle_yaw = _yaw

## Keep authored street/door facing unless it points straight into an obstacle.
func _open_yaw(preferred: float) -> float:
	if navigation == null or _fixed():
		return preferred
	for turn: float in [0.0, PI / 4, -PI / 4, PI / 2, -PI / 2, PI * 0.75, -PI * 0.75, PI]:
		var yaw := preferred + turn
		var forward := Vector2(-sin(yaw), -cos(yaw))
		var clear := true
		for distance: float in [0.75, 1.5]:
			var point := Vector2(position.x, position.z) + forward * distance
			var cell := Vector2i((point - navigation.origin).floor())
			if not navigation.grid.is_in_boundsv(cell) or navigation.grid.is_point_solid(cell):
				clear = false
		if clear:
			return yaw
	return preferred


## Runs off, frightened (a question they didn't want to hear), for a few seconds.
func flee_from(from: Vector3) -> void:
	if navigation == null:
		return
	scared = true
	_safe_time = 0.0
	_wait = 0
	_set_path(navigation.escape_path(global_position, from, _rng))


## Stops to talk with someone (null: back to its day).
func listen_to(who: Node3D) -> void:
	_listening = who


func _exit_tree() -> void:
	if navigation: navigation.unregister_actor(self)


## Interpolate visuals at the display rate. Every visible body moves each
## physics tick; no three-tick bursts or walk cycles while wedged in a prop.
func _process(delta: float) -> void:
	if not is_instance_valid(model) or _far: return
	if _render_ready:
		var alpha := Engine.get_physics_interpolation_fraction()
		var drawn := _previous_position.lerp(global_position, alpha)
		if drawn.distance_squared_to(global_position) > 16.0: drawn = global_position
		if is_nan(_draw_y) or absf(_draw_y - drawn.y) > 2.0: _draw_y = drawn.y
		else: _draw_y = lerpf(_draw_y, drawn.y, 1.0 - exp(-14.0 * delta))
		_visual.position = Vector3(drawn.x - global_position.x, _draw_y - global_position.y, drawn.z - global_position.z)
		model.rotation.y = lerp_angle(_previous_yaw, _yaw, alpha)
	model.animate(_animation_ratio, delta)


func _turn(toward: float, delta: float) -> void:
	_yaw = lerp_angle(_yaw, toward, 1.0 - exp(-7.0 * delta))
	model.rotation.y = _yaw


func _set_path(route: Array[Vector3]) -> void:
	_path = route
	_goal = route[-1] if not route.is_empty() else Vector3.INF
	_stuck = 0.0


func walk_to(destination: Vector3) -> void:
	if navigation == null: return
	_set_path(navigation.path(global_position, destination))
	_wait = 0.0
	_request_left = 0.8


## Off the screen (and not fleeing) a resident walks every OFFSCREEN_EVERY-th
## tick with the time of all of them: the same walk at a third of the physics.
## On screen every tick, so the drawn walk never moves in bursts.
const OFFSCREEN_EVERY := 3
var _offscreen := false
var _offscreen_check := 0.0
var _held_delta := 0.0
var _tick_count := 0
var _slide_scale := 1.0


func _skip_offscreen_tick(delta: float) -> bool:
	_offscreen_check -= delta
	if _offscreen_check <= 0.0:
		_offscreen_check = 0.25 + randf() * 0.05
		var camera := get_viewport().get_camera_3d()
		_offscreen = camera != null and not scared and not camera.is_position_in_frustum(global_position + Vector3.UP)
	if not _offscreen or scared: return false
	_tick_count = (_tick_count + 1) % OFFSCREEN_EVERY
	if _tick_count == 0: return false
	_held_delta += delta
	return true


func _physics_process(delta: float) -> void:
	if _skip_offscreen_tick(delta):
		_previous_position = global_position
		_previous_yaw = _yaw
		return
	delta += _held_delta
	_slide_scale = delta / maxf(0.0001, get_physics_process_delta_time())
	_held_delta = 0.0
	_previous_position = global_position
	_previous_yaw = _yaw
	_render_ready = true
	_animation_ratio = 0.0
	if spec.get("story", false) and not spec.get("mirror", false):
		position.y = spec.ground.call(position.x, position.z)
	if is_instance_valid(_listening):
		var to := _listening.global_position - global_position
		if Vector2(to.x, to.z).length_squared() > 0.01: _turn(atan2(-to.x, -to.z), delta)
		velocity = Vector3.ZERO
		return
	# Scripted actors keep their existing authority and dialogue facing.
	if spec.get("story", false):
		_turn(float(spec.get("yaw", 0.0)), delta)
		velocity = Vector3.ZERO
		return
	_far_check -= delta
	if _far_check <= 0.0:
		_far_check = 0.5
		var camera := get_viewport().get_camera_3d()
		_far = camera != null and camera.global_position.distance_squared_to(global_position) > 85.0 * 85.0
	if _far and not scared:
		velocity = Vector3.ZERO
		return
	_scan -= delta
	_repath -= delta
	_request_left -= delta
	_wait -= delta
	if navigation and _scan <= 0.0 and not spec.get("indoors", false):  # indoors: they stay at work
		_scan = _rng.randf_range(0.2, 0.3)
		var t_threat := Time.get_ticks_usec() if FrameTrace.enabled else 0
		var threat := navigation.nearest_threat(global_position, 18.0 if scared else 13.0)
		if FrameTrace.enabled: FrameTrace.record("npc/threat", t_threat)
		if threat:
			_safe_time = 0.0
			if not scared or _repath <= 0.0:
				_set_path(navigation.escape_path(global_position, threat.global_position, _rng))
				_repath = 1.0
				scared = true
				_wait = 0.0
		else:
			_safe_time += _scan
			if scared and _safe_time >= 4.0:
				scared = false
				_set_path([])
				_wait = 1.0
	_alarm.visible = scared
	if navigation and _path.is_empty() and _wait <= 0.0 and _request_left <= 0.0 and not scared:
		_request_left = _rng.randf_range(0.8, 1.4)
		if spec.stationary:
			if Vector2(global_position.x - spec.pos.x, global_position.z - spec.pos.z).length() > 0.35: walk_to(spec.pos)
		else:
			var t_wander := Time.get_ticks_usec() if FrameTrace.enabled else 0
			_set_path(navigation.wander_path(global_position, _rng))
			if FrameTrace.enabled: FrameTrace.record("npc/wander_path", t_wander)
			if _path.is_empty(): _wait = _rng.randf_range(2.0, 4.0)
	var walk := Vector3.ZERO
	var remaining := INF
	if _wait <= 0.0:
		# Consume reached corners in this tick instead of stopping for a frame.
		while not _path.is_empty():
			var toward := _path[0] - global_position
			toward.y = 0.0
			if toward.length() > 0.18:
				walk = toward.normalized()
				remaining = toward.length() if _path.size() == 1 else INF
				break
			_path.pop_front()
			if _path.is_empty():
				_goal = Vector3.INF
				_wait = _rng.randf_range(2.0, 6.0) if not scared else 0.0
				_idle_yaw = _yaw + _rng.randf_range(-0.65, 0.65)
		if navigation == null and not spec.stationary and not spec.route.is_empty():
			var toward: Vector3 = spec.route[_waypoint] - global_position
			toward.y = 0.0
			if toward.length() < 0.3:
				_waypoint = (_waypoint + 1) % spec.route.size()
				_wait = _rng.randf_range(2.0, 5.0)
			else:
				walk = toward.normalized()
				remaining = toward.length()
	var pace := 2.9 if scared else _pace
	if not walk.is_zero_approx() and navigation:
		_steer_left -= delta
		if _steer_left <= 0.0:
			_steer_left = 0.15
			_steering = navigation.steer(self, walk) - walk
		var t_line := Time.get_ticks_usec() if FrameTrace.enabled else 0
		var steered := (walk + _steering).normalized()
		if navigation.line_clear(global_position, global_position + steered * 0.3): walk = steered
		if FrameTrace.enabled: FrameTrace.record("npc/steer_line", t_line)
	if remaining < 1.2: pace = minf(pace, sqrt(maxf(0.0, remaining) * ACCELERATION * 2.0))
	velocity.x = move_toward(velocity.x, walk.x * pace, ACCELERATION * delta)
	velocity.z = move_toward(velocity.z, walk.z * pace, ACCELERATION * delta)
	if walk.is_zero_approx() and Vector2(velocity.x, velocity.z).length() < 0.03 and is_on_floor():
		velocity = Vector3.ZERO
		_turn(float(spec.get("yaw", _idle_yaw)) if spec.stationary else _idle_yaw, delta * 0.4)
		return
	if not is_on_floor():
		# Wait for streamed collision, never step into a hole or drop off a cliff.
		var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.3, global_position - Vector3.UP * 3.0, Player.TERRAIN_LAYER)
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			velocity = Vector3.ZERO
			return
	velocity.y = 0.0 if is_on_floor() else velocity.y - 22.0 * delta
	var before := global_position
	var t_slide := Time.get_ticks_usec() if FrameTrace.enabled else 0
	if _slide_scale != 1.0: velocity *= _slide_scale  # an off-screen tick covers several ticks' time
	move_and_slide()
	if _slide_scale != 1.0: velocity /= _slide_scale
	if FrameTrace.enabled: FrameTrace.record("npc/slide", t_slide)
	if is_on_wall() and not walk.is_zero_approx():
		var terrain_wall := false
		for i in get_slide_collision_count():
			var hit := get_slide_collision(i)
			if absf(hit.get_normal().y) < 0.4 and PhysicsServer3D.body_get_collision_layer(hit.get_collider_rid()) & Player.TERRAIN_LAYER:
				terrain_wall = true
		var t_step := Time.get_ticks_usec() if FrameTrace.enabled else 0
		if terrain_wall: _step_terrain(walk)
		if FrameTrace.enabled: FrameTrace.record("npc/step_terrain", t_step)
	var travelled := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	var actual_speed := travelled / maxf(delta, 0.001)
	_animation_ratio = clampf(actual_speed / 1.8, 0.0, 1.0)
	if travelled > 0.0001: _turn(atan2(before.x - global_position.x, before.z - global_position.z), delta)
	if not walk.is_zero_approx():
		_stuck = _stuck + delta if actual_speed < pace * 0.2 else maxf(0.0, _stuck - delta * 2.0)
		if _stuck > 0.6 and navigation and _request_left <= 0.0:
			for i in get_slide_collision_count():
				var hit := get_slide_collision(i)
				if PhysicsServer3D.body_get_collision_layer(hit.get_collider_rid()) & Player.OBSTACLE_LAYER:
					navigation.block_temporarily(hit.get_position() - hit.get_normal() * 0.3)
			var goal := _goal
			if goal.is_finite(): walk_to(goal)
			_wait = _rng.randf_range(0.2, 0.5)
			_stuck = 0.0


## Only step onto terrain with clear headroom and a real landing. Props and
## counters are walked around, never climbed by jumping the whole body up.
func _step_terrain(direction: Vector3) -> void:
	for height: float in [0.3, 0.55, 1.05]:
		var up := Vector3.UP * height
		if test_move(global_transform, up): continue
		var raised := global_transform.translated(up)
		if test_move(raised, direction * 0.35): continue
		var landing := KinematicCollision3D.new()
		if not test_move(raised.translated(direction * 0.35), Vector3.DOWN * (height + 0.1), landing): continue
		if landing.get_normal().y < 0.65 or not (PhysicsServer3D.body_get_collision_layer(landing.get_collider_rid()) & Player.TERRAIN_LAYER): continue
		var rise := height + landing.get_travel().y
		if rise < 0.05: continue
		global_position.y += rise + 0.01
		return
