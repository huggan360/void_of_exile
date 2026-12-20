class_name Player
extends CharacterBody3D
## Top-down player: WASD moves relative to the camera and the character turns
## smoothly to face where it walks. No jumping: single blocks are stepped up and
## down automatically. Left click shoots toward the mouse cursor; while
## shooting the character faces the aim but keeps walking normally. Holding
## Holding right click charges a stronger shot (G3+ and Divine bows; each
## Divine bow has its own charged attack). Slow, heavy bows draw the string
## before every shot. Space raises the warp shield (needs a spell, costs
## magic); double-tapping Space with a
## tier 4+ or Divine spell sends out a warped ring. Q/E orbit the camera, I/O
## zoom. The camera follows height smoothly and can be shaken (CameraShake).
## Speed, fire rate, shots and magic all come from stats and equipped gear.
## A warm, flickering torch light follows the character in dark places
## (its strength is set from the biome, see torch_strength).

## mods: see Arrows.spawn (empty for normal shots).
signal shot(origin: Vector3, direction: Vector3, damage: int, weapon: Item, phase: float, mods: Dictionary)
signal ring_cast(spell: Item)

## Movement at 0 speed stat; PlayerStats applies the per-point Speed bonus.
const BASE_SPEED := 5.79  # 4.63 x 1.25
## Sneaking (the crouch key toggles it, only in raid places): keepers notice you slower.
var crouching := false
## Walking on roads and town streets is this much faster.
const ROAD_SPEED := 1.5
## Conversations: the camera swings in from the side, at this distance.
const TALK_DISTANCE := 4.4
const TALK_HEIGHT := 1.5
const TALK_BLEND_SPEED := 3.0
## Seconds between shots at 0 dexterity; PlayerStats applies the Dexterity bonus.
const BASE_FIRE_COOLDOWN := 0.41
const KNOCKBACK_MAX := 14.0  # m/s
const KNOCKBACK_DRAG := 7.0  # how quickly a push dies down
const KNOCKBACK_HOP := 0.3   # share of a push that lifts you off your feet
const KNOCKBACK_SHAKE := 0.03  # camera trauma per m/s of push
const GRAVITY := 30.0
const TURN_SPEED := 10.0
const STEP_HEIGHT := 1.05  # climbs single 1 m blocks, walls of 2+ still block
const STEP_SMOOTHING := 12.0  # how fast the model catches up after a step
## The model follows the body over steps on a soft spring (its stiffness):
## it eases into and out of each bump instead of popping.
const STEP_SPRING := 15.0
## On the Surface's 0.25 m voxels the body climbs in hops; standing on that
## terrain the model (and the camera with it) follows the ground smoothed over
## this many metres instead, so a slope reads as a slope.
const SMOOTH_GROUND := 1.0
const STEP_GROUNDED_GRACE := 0.1  # keep footing through a rounded voxel edge
const TERRAIN_GRACE := 0.25  # seconds the smoothing holds through a hop off a ledge

const CAMERA_PITCH := deg_to_rad(72.0)
const CAMERA_FOV := 35.0
const ZOOM_MIN := 6.0
const ZOOM_MAX := 60.0
const ZOOM_DEFAULT := 38.0
const ZOOM_SPEED := 16.0  # meters per second while I/O is held
const ZOOM_SMOOTHING := 10.0
const ORBIT_SPEED := 2.0  # radians per second
const CAMERA_HEIGHT_SMOOTHING := 8.0  # spring stiffness of the overhead camera's height
## Physics layers: terrain is on 1, obstacles on 2. The camera only avoids terrain.
const TERRAIN_LAYER := 1
const OBSTACLE_LAYER := 2
const ENEMY_LAYER := 4
## Other players online (see RemotePlayer); only solid when the server has
## player collision on.
const PLAYER_LAYER := 8
const CAMERA_PULL_OUT_SPEED := 2.0  # how quickly a zoom change settles
const AIM_HOLD := 0.5  # keep facing the aim this long after the last shot
const AIM_TURN_SPEED := 18.0
const SHOT_HEIGHT := 1.0  # arrows fly this high above the ground
const CHARGE_TIME := 1.0  # seconds to fully charge
const CHARGE_MIN := 0.25  # releasing before this cancels the shot
const SHIELD_MOVE_SPEED := 0.15  # bracing leaves 15% of normal movement
const CHARGE_MOVE_SPEED := 0.65  # walk slower while drawing a charged shot
const CROUCH_MOVE_SPEED := 0.5  # sneaking in a raid place (RaidWorld): slower, quieter
## Where the bow sits relative to the character (for the charge effect).
const BOW_HAND := Vector3(-0.45, 1.05, -0.45)
const DOUBLE_TAP := 0.3  # seconds between Space presses that count as a double tap
const RING_COOLDOWN := 0.25
const SHAKE_DECAY := 1.8  # trauma lost per second
const SHAKE_MAX_OFFSET := 0.35  # meters, at full trauma
const SHAKE_MAX_ROLL := deg_to_rad(1.2)

const TORCH_COLOR := Color(1.0, 0.72, 0.38)
const TORCH_ENERGY := 3.2  # at torch_strength 1
const TORCH_RANGE := 16.0
const TORCH_HEIGHT := 1.4  # around chest height, lights the ground in a wide circle
const TORCH_FADE_SPEED := 2.0

var _legacy_dash_goal := Vector3.INF
var _legacy_dash_left := 0.0
var camera_yaw := 0.0
var camera_distance := ZOOM_DEFAULT
## 0 = torch off (bright places), 1 = full; fades smoothly toward this.
var torch_strength := 0.0
var status_visuals := PlayerStatusVisuals.new()
var facing := PI  # model yaw; PI = facing the camera
var terrain_viewer: VoxelViewer
var terrain: VoxelTerrain
var frozen := true
## Returns whether a position may be walked onto (e.g. not deep water).
var walkable := Callable()
## func(x, z) -> ground surface height; arrows aim this high plus SHOT_HEIGHT.
var ground_height := Callable()
var smooth_ground := false  # the world's ground_height is its walkable terrain (the Surface)
var _on_terrain := 0.0
var _step_grounded_time := 0.0
## func(position) -> true when standing there burns (lava pits).
var hazard := Callable()
## func(position) -> true on a road or street (faster walking).
var road := Callable()
## The Rootwell's timber walkways under the body: their top, or NAN.
var deck_floor := Callable()
var _road_pace := 1.0
## Drawn between physics ticks: where the body was at the start of the last
## tick, the camera that tick placed, and whether this frame may smooth them.
var _phys_prev := Vector3.ZERO
var _cam_base := Transform3D()
var _smooth_ok := false
var _facing_prev := 0.0
## The last tick placed the free-look camera's state (GroundView): it is then
## placed every drawn frame (GroundView.place_camera), not by the tick.
var _free_look_camera := false
## The walk animation's pace from the last tick, advanced every drawn frame;
## -1 when that tick didn't walk the model (seats, Space, arriving).
var _anim_ratio := -1.0
## Who we're talking to (an NPC), or null: the camera frames us both.
var talk_partner: Node3D
var _talk_blend := 0.0
var _talk_last := Vector3.ZERO
var _talk_camera_offset := Vector3.ZERO
var _talk_camera_timer := 0.0
var _talk_camera_partner: Node3D
## Debug/test hooks: when non-zero, used instead of WASD / the mouse aim.
var debug_input := Vector2.ZERO
var debug_aim := Vector3.ZERO  # world point

var stats: PlayerStats
## The class's figure (HeroModel: animate, play_shot, hold).
var model: Node3D
var class_id := "archer"
var camera: Camera3D
var spatial_controller: SpatialController
var ground_view: GroundView
var _beam_visual: MagicBeam
var _beam_until := 0
var shield := MagicShield.new()
var aura := GearAura.new()
var charge_effect := ChargeEffect.new()
## Who this is on the server (see GameServer).
var player_id := 0
## True while a UI panel (inventory) is open: clicks don't shoot.
var ui_blocked := false
## True while a menu or a loading transition is up: no moving, shooting or magic.
var input_locked := false:
	set(value):
		input_locked = value
		if value and is_instance_valid(spatial_controller): spatial_controller.hide_overlay()
var cinematic_locked := false
var _interaction_sources := {}
var _interaction_refresh := 0.0

func begin_interaction(source_id: int) -> void:
	_interaction_sources[source_id] = true
	_interaction_refresh = 1.0
	GameServer.set_interaction_protection(player_id, true)
	_cancel_weapon_actions()

func end_interaction(source_id: int) -> void:
	if not _interaction_sources.has(source_id): return
	_interaction_sources.erase(source_id)
	if _interaction_sources.is_empty(): GameServer.set_interaction_protection(player_id, false)

func interacting() -> bool:
	return not _interaction_sources.is_empty()

## Writing in the chat: keys type, the mouse doesn't aim.
var typing := false
## The big map is open: the mouse points at the map, the character stands still.
var map_open := false
func controls_locked() -> bool: return input_locked or cinematic_locked or typing or map_open
## What hit us last (an enemy's name), for the death screen.
var last_hit_by := ""

var _zoom_target := camera_distance
var _camera_reach := camera_distance  # actual distance after avoiding terrain
var _visual_offset := 0.0
var _visual_speed := 0.0
var _camera_y := 0.0
var _camera_y_speed := 0.0
var _cooldown := 0.0
var _aim_hold := 0.0
var _aim_point := Vector3.ZERO
## The ring on the ground where your shots go (only you see it).
var aim_marker := AimMarker.new()
var _torch := OmniLight3D.new()
var _torch_time := 0.0
var _torch_level := 0.0
var _last_magic_press := -10.0
var _ring_cooldown := 0.0
var _winding := 0.0  # seconds left drawing before a windup shot fires
var _charging := false
var _charge := 0.0
var _charge_weapon: Item
var _burst_left := 0
var _burst_timer := 0.0
var _burst := {}  # the burst being fired: weapon, mods, damage mult
var _trauma := 0.0
var _shake_time := 0.0
var _knock := Vector3.ZERO
var _hop := 0.0


func set_spatial_world(place: GameWorld) -> void:
	if is_instance_valid(ground_view):
		remove_child(ground_view)
		ground_view.free()
		ground_view = null
	if is_instance_valid(spatial_controller):
		remove_child(spatial_controller)
		spatial_controller.free()
		spatial_controller = null
	if place is SpatialWorld:
		spatial_controller = (place as SpatialWorld).make_controller(self)
		if spatial_controller!=null: add_child(spatial_controller)

	if place is HallWorld or place is IslandWorld or place is ChambersWorld or place is PetYardWorld or place is FellowshipValleyWorld or place is DungeonWorld or place is CastleWorld:
		ground_view = GroundView.new()
		ground_view.player = self
		ground_view.world = place
		add_child(ground_view)


func _ready() -> void:
	add_to_group("local_player")
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	floor_snap_length = STEP_HEIGHT + 0.05  # stick to the ground when stepping down
	collision_mask = TERRAIN_LAYER | OBSTACLE_LAYER

	model = PlayerClasses.make_model(class_id)
	add_child(model)

	# Terrain is drawn far out, but its collision (costly to build, and for
	# the physics) only reaches where arrows, aim and the camera need it.
	terrain_viewer = VoxelViewer.new()
	terrain_viewer.view_distance = 128
	terrain_viewer.requires_collisions = false
	add_child(terrain_viewer)
	var collision_viewer := VoxelViewer.new()
	collision_viewer.view_distance = 48
	collision_viewer.requires_visuals = false
	collision_viewer.requires_collisions = true
	terrain_viewer.add_child(collision_viewer)  # moves with it (aboard a ship too)

	camera = Camera3D.new()
	camera.fov = CAMERA_FOV
	camera.far = 60000.0  # the sea and the far ranges round the Surface (SurfaceHorizon)
	camera.top_level = true  # follows the player in code, doesn't inherit rotation
	add_child(camera)
	camera.make_current()
	var leisure := LeisurePresentation.new()
	leisure.actor = self
	add_child(leisure)

	_torch.light_color = TORCH_COLOR
	_torch.light_energy = TORCH_ENERGY
	_torch.omni_range = TORCH_RANGE
	_torch.omni_attenuation = 0.7  # softer falloff: a wide, even pool of light
	# No shadows: the light sits inside the character, and a shadowed light
	# there would mostly light up the inside of the hood instead of the ground.
	_torch.shadow_enabled = false
	_torch.light_volumetric_fog_energy = 0.3  # keep the halo subtle
	_torch.position.y = TORCH_HEIGHT
	add_child(_torch)
	add_child(shield)
	add_child(aura)
	status_visuals.effects = stats.buffs if stats else null
	status_visuals.player_name = Account.username() if Account.username() != "" else "Adventurer"
	add_child(status_visuals)
	charge_effect.position = BOW_HAND
	model.add_child(charge_effect)  # turns with the character
	CameraShake.register(self)


func _exit_tree() -> void:
	if interacting(): GameServer.set_interaction_protection(player_id, false)
	CameraShake.unregister(self)


## Updates looks that depend on equipped gear (shield colors, aura) and the
## class's figure.
func refresh_gear() -> void:
	if stats and stats.class_id != class_id:
		set_class(stats.class_id)
	model.set_equipment(stats.gear.weapon, stats.gear.armor)
	shield.set_spell(stats.gear.spell)
	aura.refresh(stats)


## Swaps the figure for another class's (keeps facing and the charge glow).
func set_class(p_class_id: String) -> void:
	class_id = p_class_id
	if model == null:
		return
	var old := model
	model = PlayerClasses.make_model(class_id)
	add_child(model)
	model.rotation.y = old.rotation.y
	charge_effect.reparent(model, false)
	old.queue_free()


## Drunk: walking drags off to one side and back, more with every drink.
func drunk_sway(dir: Vector3, up: Vector3) -> Vector3:
	var level := mini(stats.buffs.count("drunk"), 6)
	if level == 0 or dir.length_squared() < 0.0001: return dir
	var t := Time.get_ticks_msec() / 1000.0
	var angle := (sin(t * 1.3) * 0.6 + sin(t * 0.47 + 1.0) * 0.4) * 0.13 * level
	return dir.rotated(up, angle)

## Camera shake from CameraShake: 0..1, adds up and wears off by itself.
func add_trauma(amount: float) -> void:
	_trauma = minf(1.0, _trauma + amount)


func _process(delta: float) -> void:
	if _anim_ratio >= 0.0 and is_instance_valid(model): model.animate(_anim_ratio, delta)
	_smooth_render(delta)
	if Time.get_ticks_msec() < _beam_until:
		_update_beam_visual()
	elif is_instance_valid(_beam_visual):
		_beam_visual.hide()
	if interacting():
		_interaction_refresh -= delta
		if _interaction_refresh <= 0.0:
			_interaction_refresh = 1.0
			GameServer.set_interaction_protection(player_id, true)
	if stats:
		status_visuals.effects = stats.buffs
		status_visuals.player_name = Net.client.account_name if Net.is_client() and Net.client else Account.username() if Account.username() != "" else "Adventurer"
		status_visuals.fellowship = FellowshipClient.name()
	# Torch shimmer: a few out-of-step waves so the flicker never looks regular.
	_torch_time += delta
	var t := _torch_time
	var flicker := 0.07 * sin(t * 7.3) + 0.05 * sin(t * 13.1 + 1.3) + 0.03 * sin(t * 23.7 + 0.4)
	_torch_level = move_toward(_torch_level, torch_strength, delta * TORCH_FADE_SPEED)
	_torch.visible = _torch_level > 0.01
	_torch.light_energy = TORCH_ENERGY * _torch_level * (1.0 + flicker)
	_torch.position = Vector3(sin(t * 5.1) * 0.03, TORCH_HEIGHT + sin(t * 6.7) * 0.03, cos(t * 4.3) * 0.03)


## Holds the player still until the ground under them has been generated.
func place(pos: Vector3, p_terrain: VoxelTerrain, p_walkable := Callable()) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	terrain = p_terrain
	walkable = p_walkable
	frozen = true
	_visual_offset = 0.0
	_visual_speed = 0.0
	_on_terrain = 0.0
	_camera_y = pos.y + 1.0
	_camera_y_speed = 0.0


## Collision is built apart from the visible terrain (a smaller viewer), so
## arriving also waits until the ground under the feet is really solid.
func _ground_solid() -> bool:
	if terrain == null or terrain.scale.is_equal_approx(Vector3.ONE): return true
	var from := global_position + Vector3.UP * 3.0
	var ray := PhysicsRayQueryParameters3D.create(from, global_position + Vector3.DOWN * 6.0, TERRAIN_LAYER)
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## On the Surface: never lost under the ground (fell through before its
## collision streamed in): back on top.
func _fall_guard() -> void:
	if terrain == null or terrain.scale.is_equal_approx(Vector3.ONE) or not ground_height.is_valid(): return
	# Aboard the moored ship the rooms lie far below the land: not fallen.
	if is_instance_valid(spatial_controller) or SpaceLayout.pocket_at(global_position) >= 0: return
	var ground: float = ground_height.call(global_position.x, global_position.z)
	if global_position.y < ground - 2.5:
		global_position.y = ground + 0.3
		velocity.y = 0.0


var _speed_multiplier := 1.0
var _speed_age := 0.0


func _physics_process(delta: float) -> void:
	_smooth_ok = false
	_free_look_camera = false
	_anim_ratio = -1.0
	_phys_prev = global_position
	_facing_prev = facing
	_update_zoom(delta)
	_fall_guard()
	if not frozen and Leisure.apply_seat(self, delta): return
	if _legacy_dash_left > 0.0:
		var step := minf(delta, _legacy_dash_left)
		var motion := (_legacy_dash_goal - global_position) * step / maxf(.001, _legacy_dash_left)
		var collision := move_and_collide(motion)
		_legacy_dash_left = 0.0 if collision else maxf(0.0, _legacy_dash_left - delta)
		if is_instance_valid(spatial_controller): spatial_controller.call("update_camera", delta)
		else: _update_camera(delta)
		return
	if is_instance_valid(spatial_controller):
		spatial_controller.physics_step(delta)
		return
	if frozen:
		var area := AABB(global_position - Vector3(8, 8, 8), Vector3(16, 16, 16))
		# The Surface's terrain is scaled (0.25 m voxels): ask in its own units.
		if terrain: area = terrain.global_transform.affine_inverse() * area
		if terrain and (terrain.get_meta("static_collision_ready",false) or terrain.is_area_meshed(area)) and _ground_solid():
			frozen = false
			clear_spawn(null)
		_update_camera(delta)
		return

	# Resolve magic before movement and weapon updates, including the first frame.
	var t_magic := Time.get_ticks_usec() if FrameTrace.enabled else 0
	_update_magic(delta)
	if FrameTrace.enabled: FrameTrace.record("player/magic", t_magic)
	var t_pace := Time.get_ticks_usec() if FrameTrace.enabled else 0
	if shield.active or Time.get_ticks_msec() < _beam_until or stats.buffs.has_effect("quiet") or controls_locked() or interacting(): _cancel_weapon_actions()
	if not controls_locked():
		camera_yaw += Input.get_axis("orbit_right", "orbit_left") * ORBIT_SPEED * delta

	var input := Vector2.ZERO if controls_locked() else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if debug_input != Vector2.ZERO:
		input = debug_input
	if stats.buffs.has_effect("static"):
		input = Vector2.ZERO
		_knock = Vector3.ZERO
		_hop = 0.0
	var dir := drunk_sway(Basis(Vector3.UP, camera_yaw) * Vector3(input.x, 0, input.y), Vector3.UP)
	var shield_pace := 1.0 if SpellFX.ward(stats.gear.spell).free else SHIELD_MOVE_SPEED  # spirit wards don't slow you
	# The stat walks the gear and evaluates the perk modifiers (each builds its
	# context): ten times a second is plenty for a speed.
	_speed_age -= delta
	if _speed_age <= 0.0:
		_speed_age = 0.1
		_speed_multiplier = stats.move_speed_multiplier()
	_update_crouch()
	var speed := BASE_SPEED * _speed_multiplier * (shield_pace if shield.active else CHARGE_MOVE_SPEED if _charging else 1.0) * (CROUCH_MOVE_SPEED if crouching else 1.0)
	# Roads are faster, but the pace eases in and out over half a second, so
	# stepping on and off the paving (or a voxel edge that drops the floor flag
	# for a frame) never jerks the speed up and down.
	var t_road := Time.get_ticks_usec() if FrameTrace.enabled else 0
	var on_road: bool = road.is_valid() and (is_on_floor() or _step_grounded_time > 0.0) and road.call(global_position)
	if FrameTrace.enabled: FrameTrace.record("player/road", t_road)
	_road_pace = move_toward(_road_pace, ROAD_SPEED if on_road else 1.0, delta)
	speed *= _road_pace
	velocity.x = dir.x * speed + _knock.x
	velocity.z = dir.z * speed + _knock.z
	_knock = _knock.lerp(Vector3.ZERO, 1.0 - exp(-KNOCKBACK_DRAG * delta))
	# Never trap anyone: from a spot that is itself off limits (pushed into
	# deep water), every way out is allowed.
	var t_walk := Time.get_ticks_usec() if FrameTrace.enabled else 0
	if walkable.is_valid() and walkable.call(global_position):
		# Check each axis on its own so the player slides along shorelines.
		var look := 0.5
		if not walkable.call(global_position + Vector3(signf(velocity.x) * look, 0, 0)):
			velocity.x = 0.0
		if not walkable.call(global_position + Vector3(0, 0, signf(velocity.z) * look)):
			velocity.z = 0.0
	if FrameTrace.enabled: FrameTrace.record("player/walkable", t_walk)
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	if _hop > 0.0:
		velocity.y = _hop
		_hop = 0.0

	if FrameTrace.enabled: FrameTrace.record("player/pace", t_pace)
	var prev_y := global_position.y
	var t_slide := Time.get_ticks_usec() if FrameTrace.enabled else 0
	_move_ground(delta)
	_hold_on_deck()
	if FrameTrace.enabled: FrameTrace.record("player/slide", t_slide)
	var t_glide := Time.get_ticks_usec() if FrameTrace.enabled else 0
	glide_steps(global_position.y - prev_y, delta, _terrain_footing(delta))
	if FrameTrace.enabled: FrameTrace.record("player/glide", t_glide)

	var t_camera := Time.get_ticks_usec() if FrameTrace.enabled else 0
	_update_camera(delta)
	if FrameTrace.enabled: FrameTrace.record("player/camera", t_camera)
	var t_combat := Time.get_ticks_usec() if FrameTrace.enabled else 0
	_update_combat(delta,dir,speed)
	if FrameTrace.enabled: FrameTrace.record("player/combat", t_combat)
	_cam_base = camera.global_transform
	_smooth_ok = true


func _place_riders(offset: Vector3) -> void:
	for rider: Node3D in [status_visuals, shield, aura]:
		if is_instance_valid(rider) and rider.get_parent() == self: rider.position = offset


## Streaming can leave a walkway's collision a moment behind a fast walker:
## the body is held on the deck instead of dropping through it.
func _hold_on_deck() -> void:
	if not deck_floor.is_valid(): return
	var deck: float = deck_floor.call(global_position)
	if is_nan(deck) or global_position.y >= deck - 0.05 or global_position.y < deck - 1.5: return
	global_position.y = deck
	if velocity.y < 0.0: velocity.y = 0.0
	_step_grounded_time = STEP_GROUNDED_GRACE


## The body moves in physics ticks (60 a second) but frames come at any
## rate: the model and the camera are drawn where the body is between its
## last two ticks, so walking reads as an even glide, not a fast-slow judder.
## The model's facing blends between its last two ticks too, and the
## free-look camera is placed here every frame from the latest mouse turn.
func _smooth_render(delta: float) -> void:
	if not is_instance_valid(model): return
	var lag := Vector3.ZERO
	if not _smooth_ok or not is_instance_valid(camera):
		model.position.x = 0.0
		model.position.z = 0.0
		_place_riders(Vector3.ZERO)
	else:
		var fraction := Engine.get_physics_interpolation_fraction()
		lag = _phys_prev.lerp(global_position, fraction) - global_position
		if lag.length() > 2.0: lag = Vector3.ZERO  # a teleport
		model.position = Vector3(lag.x, _visual_offset + lag.y, lag.z)
		model.rotation.y = lerp_angle(_facing_prev, facing, fraction)
		# The name plate, status flags, shield and gear aura glide with the model
		# (left on the body they stepped at the physics rate and seemed to lag).
		_place_riders(Vector3(lag.x, _visual_offset + lag.y, lag.z))
	if not is_instance_valid(camera) or not camera.current: return
	if _free_look_camera and is_instance_valid(ground_view):
		ground_view.place_camera(global_position + lag, delta)
	elif _smooth_ok:
		camera.global_transform = _cam_base.translated(lag)


## Keep the requested motion: move_and_slide can zero it at a voxel corner
## and can lose its floor flag for one frame while touching a rounded edge.
func _move_ground(delta: float) -> void:
	var wanted := velocity
	var motion := wanted.slide(up_direction) * delta
	_step_grounded_time = STEP_GROUNDED_GRACE if is_on_floor() else maxf(0.0, _step_grounded_time-delta)
	var grounded := _step_grounded_time > 0.0
	var before := global_position
	var direction := motion.normalized()
	var stepped := false
	var attempted := false
	if grounded and not motion.is_zero_approx() and wanted.dot(up_direction) <= 0.0:
		var obstruction := KinematicCollision3D.new()
		if test_move(global_transform, motion, obstruction) and obstruction.get_travel().dot(direction) < motion.length()*0.95:
			attempted = true
			stepped = _try_step_up(direction)
			if stepped: velocity = wanted.slide(up_direction)
	move_and_slide()
	if stepped:
		velocity = wanted.slide(up_direction)
		return
	if wanted.dot(up_direction) > 0.0:
		_step_grounded_time = 0.0
		return
	if motion.is_zero_approx() or attempted: return
	var made := (global_position-before).slide(up_direction)
	if made.dot(direction) >= motion.length() * 0.95: return
	if not grounded and not is_on_floor(): return
	if not _try_step_up(direction): return
	# Retry only the missing displacement using the intended velocity, not the
	# wall-projected velocity. Sliding sideways does not count as forward progress.
	var remaining := clampf(motion.length()-made.dot(direction), 0.0, motion.length())
	velocity = direction * remaining / delta
	move_and_slide()
	velocity = wanted.slide(up_direction)


## Steps, floor snaps and bumps move the body in jumps (`rise` this frame);
## the model, and the camera with it, glides to the new height on a
## critically damped spring: no pop at the start, no overshoot at the end.
## With a `ground` height (see _terrain_footing) every rise is a hop and the
## model springs toward that ground instead of toward the body.
func glide_steps(rise: float, delta: float, ground := NAN) -> void:
	# Every vertical displacement uses the same spring, including small falls.
	# Thresholds here create a visible velocity jump when a fall lands or passes
	# the threshold. Large teleports reset the visual state instead of lagging.
	if absf(rise) > STEP_HEIGHT*2.5:
		_visual_offset = 0.0
		_visual_speed = 0.0
		model.position.y = 0.0
		return
	_visual_offset -= rise
	var target := ground-global_position.y if not is_nan(ground) else 0.0
	var left := delta
	while left > 0.0:  # small steps keep the spring steady at low frame rates
		var dt := minf(left, 1.0 / 120.0)
		_visual_speed += (-STEP_SPRING * STEP_SPRING * (_visual_offset - target) - 2.0 * STEP_SPRING * _visual_speed) * dt
		_visual_offset += _visual_speed * dt
		left -= dt
	model.position.y = _visual_offset


## The smoothed Surface ground under the body while it stands on the terrain
## itself (not a rock, a house or a ship's deck), else NAN.
func _terrain_footing(delta: float) -> float:
	if not smooth_ground or not ground_height.is_valid(): return NAN
	if is_on_floor(): _on_terrain = TERRAIN_GRACE if _standing_on_terrain() else 0.0
	else: _on_terrain -= delta
	if _on_terrain <= 0.0: return NAN
	var ground := _smooth_ground(global_position.x, global_position.z)
	# Fade out the broad terrain sample at cliffs instead of switching the
	# target abruptly between sampled terrain and the actual feet.
	var gap := absf(ground-global_position.y)
	var blend := 1.0-smoothstep(STEP_HEIGHT*0.6, STEP_HEIGHT, gap)
	return lerpf(global_position.y, ground, blend)


func _standing_on_terrain() -> bool:
	# The capsule can be supported by a ledge while its centre is still over
	# the lower column. Prefer the actual supporting collision to a centre ray.
	for i in get_slide_collision_count():
		var contact := get_slide_collision(i)
		for j in contact.get_collision_count():
			if contact.get_normal(j).dot(up_direction) >= cos(floor_max_angle):
				return PhysicsServer3D.body_get_collision_layer(contact.get_collider_rid(j)) & TERRAIN_LAYER != 0
	var ray := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.4, global_position + Vector3.DOWN * 0.5, TERRAIN_LAYER | OBSTACLE_LAYER, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and PhysicsServer3D.body_get_collision_layer(hit.rid) & TERRAIN_LAYER != 0


## Column tops sampled every SMOOTH_GROUND m (at column centres) and blended.
func _smooth_ground(x: float, z: float) -> float:
	var gx := (x - 0.125) / SMOOTH_GROUND
	var gz := (z - 0.125) / SMOOTH_GROUND
	var x0 := floorf(gx)
	var z0 := floorf(gz)
	var ax := x0 * SMOOTH_GROUND + 0.125
	var az := z0 * SMOOTH_GROUND + 0.125
	var near := lerpf(float(ground_height.call(ax, az)), float(ground_height.call(ax + SMOOTH_GROUND, az)), gx - x0)
	var far := lerpf(float(ground_height.call(ax, az + SMOOTH_GROUND)), float(ground_height.call(ax + SMOOTH_GROUND, az + SMOOTH_GROUND)), gx - x0)
	return lerpf(near, far, gz - z0)


func _update_combat(delta: float,dir: Vector3,speed: float) -> void:
	if Leisure.hands_busy(player_id): _cancel_weapon_actions()
	_aim_point = debug_aim if debug_aim != Vector3.ZERO else spatial_controller.mouse_point() if is_instance_valid(spatial_controller) else _mouse_point()
	# Clicks on the UI (buttons, slots) don't shoot.
	var free_hands := not Leisure.hands_busy(player_id) and not interacting() and not stats.buffs.has_effect("quiet") and not shield.active and Time.get_ticks_msec() >= _beam_until and not ui_blocked and not controls_locked() and get_viewport().gui_get_hovered_control() == null
	_update_charge(delta, free_hands)
	var shooting := Input.is_action_pressed("shoot") and free_hands and not _charging and _burst_left == 0
	_aim_hold = AIM_HOLD if shooting or _charging or _winding > 0.0 else _aim_hold - delta
	if aim_marker.is_inside_tree():
		# On the cursor's own ray, so the ring's middle is always at the cursor's tip.
		aim_marker.track(_aim_point,
				(Input.is_action_pressed("shoot") or _charging) and free_hands and stats.gear.weapon != null, delta,
				up_direction.normalized() if is_instance_valid(spatial_controller) else Vector3.UP)
	if _aim_hold > 0.0 or (is_instance_valid(ground_view) and ground_view.free_look()) or (is_instance_valid(spatial_controller) and (spatial_controller.first_person>0.8 or (spatial_controller is SpaceTraversal and spatial_controller.free_look()))):
		facing = lerp_angle(facing, aim_yaw(), minf(1.0, delta * AIM_TURN_SPEED))
	elif dir != Vector3.ZERO:
		var local_dir := global_basis.inverse()*dir if is_instance_valid(spatial_controller) else dir
		facing = lerp_angle(facing, atan2(-local_dir.x, -local_dir.z), minf(1.0, delta * TURN_SPEED))
	if is_instance_valid(spatial_controller):
		model.rotation.y = facing
	else:
		# Upright on flat ground: a lean or tilt left from flying in Space, a ship or
		# a planet's curve never sticks (it used to until the game restarted).
		model.rotation = Vector3(0.0, facing, 0.0)
		if not global_basis.orthonormalized().is_equal_approx(Basis.IDENTITY):
			global_basis = Basis.IDENTITY.scaled(global_basis.get_scale())
	if is_instance_valid(spatial_controller):  # Space and its traversals animate in their own steps
		model.animate(velocity.slide(up_direction).length()/maxf(0.01,speed),delta)
	else:  # on the ground: advanced every drawn frame (_process), not in 60 Hz steps
		_anim_ratio = Vector2(velocity.x,velocity.z).length()/maxf(0.01,speed)

	_cooldown -= delta
	if _winding > 0.0:
		_winding -= delta
		var weapon: Item = stats.gear.weapon
		model.hold = 1.0 - clampf(_winding / maxf(0.01, weapon.windup if weapon else 1.0), 0.0, 1.0)
		if _winding <= 0.0:
			model.hold = 0.0
			_fire()
	elif shooting and _cooldown <= 0.0:
		shoot()
	_update_burst(delta)


## Fires in a straight line toward the aim point, at SHOT_HEIGHT above the
## ground there, so shots go up or down slopes directly. Multi-shot weapons
## fan their shots out (spread) or send weaving pairs (opposite phases).
func shoot() -> void:
	if interacting() or Leisure.hands_busy(player_id): return
	var weapon: Item = stats.gear.weapon
	if stats.buffs.has_effect("quiet") or shield.active or weapon == null or _winding > 0.0:
		return
	_cooldown = BASE_FIRE_COOLDOWN / stats.shots_per_second_multiplier()
	_aim_hold = AIM_HOLD
	if weapon.windup > 0.0:
		_winding = weapon.windup  # draw the string first; _fire() runs after
		return
	_fire()


func _fire() -> void:
	stats.mark_attack()
	if interacting(): return
	if shield.active or stats.buffs.has_effect("quiet"): return
	var weapon: Item = stats.gear.weapon
	if weapon == null:
		return
	var aim := _aim_origin_and_direction()
	model.play_shot()
	var display := SignaturePatterns.primary(aim[1], up_direction, weapon)
	if not display.is_empty():
		for entry: Dictionary in display:
			shot.emit(aim[0], entry.direction, roundi(stats.roll_damage() * float(entry.share)), weapon, entry.phase, entry.mods)
		return
	for i in weapon.shots:
		var offset := ((weapon.shots - 1) * 0.5 - i) * deg_to_rad(weapon.spread_deg)
		var phase := PI * i
		var mods := {}
		if weapon.is_legendary() or weapon.is_artifact(): mods.up = up_direction
		if weapon.projectile.get("burst", "") == "signature": mods.burst = "signature_primary"
		if weapon.shots % 2 == 1 and float(weapon.projectile.get("wave_amp", 0.0)) > 0.0:
			if i == weapon.shots / 2: mods.wave_amp = 0.0
			phase = PI if i > weapon.shots / 2 else 0.0
		shot.emit(aim[0], (aim[1] as Vector3).rotated(up_direction, offset), roundi(stats.roll_damage() * weapon.shot_share(i)), weapon, phase, mods)


## [origin, direction] for a shot toward the aim point at SHOT_HEIGHT above
## the ground there.
func _aim_origin_and_direction() -> Array:
	if is_instance_valid(spatial_controller): return spatial_controller.aim_ray()
	if is_instance_valid(ground_view) and ground_view.free_look(): return ground_view.aim_ray()
	var forward := Basis(Vector3.UP, aim_yaw()) * Vector3.FORWARD
	var origin := global_position + Vector3(0, SHOT_HEIGHT, 0) + forward * 0.6
	var target := _aim_point
	target.y = (ground_height.call(target.x, target.z) if ground_height.is_valid() else global_position.y) + SHOT_HEIGHT
	var direction := target - origin
	if Vector2(direction.x, direction.z).length() < 1.0:
		direction = forward  # cursor right on the character: shoot straight ahead
	return [origin, direction.normalized()]


# --- Charged shots ------------------------------------------------------------------

func _cancel_weapon_actions() -> void:
	_charging = false
	_charge = 0.0
	_charge_weapon = null
	_winding = 0.0
	_burst_left = 0
	model.hold = 0.0
	charge_effect.set_level(0.0, Color.WHITE)


func _update_charge(delta: float, free_hands: bool) -> void:
	if shield.active or stats.buffs.has_effect("quiet"):
		_cancel_weapon_actions()
		return
	var weapon: Item = stats.gear.weapon
	if _charging and (weapon != _charge_weapon or not free_hands):
		_cancel_weapon_actions()
		return
	var can_charge := weapon != null and not weapon.charge.is_empty() and _burst_left == 0 and _winding <= 0.0 and (_charging or _cooldown <= 0.0)
	if Input.is_action_pressed("charge") and can_charge and (free_hands or _charging):
		_charging = true
		_charge_weapon = weapon
		charge_effect.magic_ball = weapon.kind == "Wand"
		_charge = minf(1.0, _charge + delta / CHARGE_TIME)
		model.hold = _charge
		charge_effect.set_level(_charge, weapon.projectile.get("color", Color.WHITE))
		return
	if _charging:
		_charging = false
		model.hold = 0.0
		charge_effect.set_level(0.0, Color.WHITE)
		if _charge >= CHARGE_MIN and can_charge:
			_release_charge(weapon, _charge)
		_charge = 0.0


## Fires the weapon's charged attack. `power` 0..1 scales the damage bonus.
func _release_charge(weapon: Item, power: float) -> void:
	if shield.active or stats.buffs.has_effect("quiet"): return
	var c: Dictionary = weapon.charge
	var mult := lerpf(1.0, c.get("mult", 2.0), power)
	var aim := _aim_origin_and_direction()
	var origin: Vector3 = aim[0]
	var direction: Vector3 = aim[1]
	model.play_shot()
	_aim_hold = AIM_HOLD
	_cooldown = BASE_FIRE_COOLDOWN / stats.shots_per_second_multiplier()
	var signature := SignaturePatterns.charged(direction, up_direction, weapon, mult)
	if not signature.is_empty():
		for entry: Dictionary in signature:
			_emit_charged(origin, entry.direction, weapon, entry.share, entry.phase, entry.mods)
		if power >= 1.0: CameraShake.shake_at(global_position, 0.12, 6.0)
		return
	var big := {speed = 1.6, size = 1.7, range = 1.5, spiral = true}
	match c.style:
		"serpent_fan":
			var count: int = c.get("count", 3)
			for i in count:
				var offset := (i - (count - 1) * 0.5) * deg_to_rad(float(c.get("spread", 12.0)))
				_emit_charged(origin, direction.rotated(up_direction, offset), weapon, mult / count, TAU * i / count,
					{speed = 1.12, size = 1.65, range = 1.25, spiral = true, wave_amp = 0.85, pierce = true, style = "serpent"})
		"arcane":
			_emit_charged(origin, direction, weapon, mult, 0.0,
				{speed=1.15, size=1.6, range=1.25, spiral=true, wave_amp=0.0, cone_deg=8.0, pierce=true})
		"stream":
			var count: int = c.get("count", 10)
			_burst = {weapon=weapon, mult=mult / count, interval=c.get("interval", 0.045), stream=true, origin=origin, direction=direction}
			_burst_left = count
			_burst_timer = 0.0
		"volley":
			# "wave": neighbouring arrows weave in opposite phases, a crossing lattice.
			var count: int = c.get("count", 7)
			var wave: float = c.get("wave", 0.0)
			for i in count:
				var offset := ((count - 1) * 0.5 - i) * deg_to_rad(c.get("spread", 6.0))
				var look := {speed = 1.3, size = 1.2, range = 1.2, spiral = i == count / 2}
				if wave > 0.0: look.wave_amp = wave
				_emit_charged(origin, direction.rotated(up_direction, offset), weapon, mult * weapon.shot_share(i, count),
						PI * (i % 2) if wave > 0.0 else 0.0, look)
		"nova":
			# A ring of shots in every direction, each with an equal share.
			var count: int = c.get("count", 12)
			for i in count:
				var turn := TAU * i / count
				var look := {speed = 1.1, size = 1.35, range = float(c.get("range", 0.9)), spiral = i % 3 == 0,
						pierce = c.get("pierce", true)}
				if c.has("wave"): look.wave_amp = c.wave
				_emit_charged(origin, direction.rotated(up_direction, turn), weapon, mult / count, PI * (i % 2), look)
		"helix":
			for i in 2:
				_emit_charged(origin, direction, weapon, mult * 0.5, PI * i,
						{speed = 1.3, size = 1.8, range = 1.4, spiral = true, wave_amp = 1.1})
		"beam":
			# A torrent of the weapon's own shots down one line, sweeping a little.
			var count: int = c.get("count", 24)
			_burst = {weapon = weapon, mult = mult / count, interval = c.get("interval", 0.025), beam = true,
				origin = origin, direction = direction, sweep = deg_to_rad(float(c.get("sweep", 6.0))), count = count}
			_burst_left = count
			_burst_timer = 0.0
		"refract":
			# One big prism that bursts into a ring of shards where it stops (Main._on_shot_burst).
			_emit_charged(origin, direction, weapon, mult, 0.0,
					{speed = 1.1, size = 1.9, range = 1.1, spiral = true, pierce = false, burst = "refract"})
		"burst":
			_burst = {weapon = weapon, mult = mult / int(c.get("count", 6)), interval = c.get("interval", 0.07)}
			_burst_left = c.get("count", 5)
			_burst_timer = 0.0
		"singularity":
			_emit_charged(origin, direction, weapon, mult, 0.0,
					{speed = 1.15, size = 1.6, range = 1.3, spiral = true, pierce = true, burst = "singularity"})
		"inferno":
			_emit_charged(origin, direction, weapon, mult, 0.0,
					{speed = 1.4, size = 1.9, range = 1.3, spiral = true, pierce = false, burst = "inferno"})
		_:  # "power": the bow's normal pattern, but big, fast and strong
			for i in weapon.shots:
				var offset := ((weapon.shots - 1) * 0.5 - i) * deg_to_rad(weapon.spread_deg)
				_emit_charged(origin, direction.rotated(up_direction, offset), weapon, mult * weapon.shot_share(i), PI * i, big)
	if power >= 1.0:
		CameraShake.shake_at(global_position, 0.12, 6.0)


func _emit_charged(origin: Vector3, direction: Vector3, weapon: Item, mult: float, phase: float,
		mods: Dictionary) -> void:
	if interacting(): return
	mods["secondary"] = true
	stats.mark_attack()
	shot.emit(origin, direction, int(round(stats.roll_damage() * mult)), weapon, phase, mods)


## Burst-style charged attacks fire their arrows one after another.
func _update_burst(delta: float) -> void:
	if _burst_left > 0 and (stats.gear.weapon != _burst.weapon or controls_locked() or ui_blocked):
		_cancel_weapon_actions()
		return
	if stats.buffs.has_effect("quiet") or shield.active or _burst_left <= 0:
		return
	_burst_timer -= delta
	if _burst_timer > 0.0:
		return
	_burst_timer = _burst.interval
	_burst_left -= 1
	var aim := _aim_origin_and_direction()
	if _burst.get("beam", false):
		model.play_shot()
		var swing := sin(float(_burst.count - _burst_left) / _burst.count * TAU) * float(_burst.sweep)
		_emit_charged(_burst.origin, (_burst.direction as Vector3).rotated(up_direction, swing), _burst.weapon, _burst.mult, 0.0,
			{speed = 1.15, size = 1.15, range = 1.2})
		return
	if _burst.get("stream", false):
		model.play_shot()
		_emit_charged(_burst.origin, _burst.direction, _burst.weapon, _burst.mult, 0.0,
			{style="water", speed=1.35, size=0.8, range=1.3, wave_amp=0.0, spiral=true})
		return
	var jitter := randf_range(-1.0, 1.0) * deg_to_rad(2.5)
	model.play_shot()
	_emit_charged(aim[0], (aim[1] as Vector3).rotated(up_direction, jitter), _burst.weapon, _burst.mult, 0.0,
			{speed = 1.4, size = 1.25, range = 1.2})


## Takes a hit (this client detected it; the server applies it). Defence
## softens the remainder after the shield's MAG-based reduction. The warp
## shield still blocks magic completely and has no damage capacity to exhaust.
func take_damage(amount: float, armor_piercing := false, magic := false) -> bool:
	if shield.active:
		shield.flash()
		if SpellFX.ward(stats.gear.spell).zap: _ward_zap()
		GameAudio.play("magic_shield_hit", global_position + Vector3.UP * 0.9, {source_id = get_instance_id(), cooldown = 0.08})
		if Net.is_client(): Net.client.send_action("shield_contact", [])
	if GameServer.intro_protected(player_id) or stats.buffs.has_effect("invincible"): return false
	if shield.active and magic:
		# Some wards let a share of magic through (hex armour half, metal a quarter).
		var passes := float(SpellFX.ward(stats.gear.spell).magic)
		if passes <= 0.0: return false
		amount *= passes
	armor_piercing = armor_piercing or magic
	var before := stats.hp
	var result := GameServer.hit_player(player_id, amount, armor_piercing, shield.active,last_hit_by)
	var landed: float = result.landed
	if landed >= 0.5:
		GameAudio.play("hurt", global_position, {source_id = get_instance_id(), cooldown = 0.2})
	if landed >= 0.5:
		FloatingText.spawn(get_parent(), global_position + Vector3.UP * 2.3, "-%d" % roundi(landed),
				FloatingText.PLAYER_PIERCED if armor_piercing else FloatingText.PLAYER_DAMAGE, true)
	# Offline death immediately creates a fresh character: never apply this hit's
	# statuses to that new life. A blocked magic hit also returned false above.
	return landed<before and stats.hp>0.0


## Shoves the player (m/s, sideways), with a little hop and a jolt of the
## camera; the push dies down over a moment. Pushes add up to KNOCKBACK_MAX.
func knockback(push: Vector3) -> void:
	if GameServer.intro_protected(player_id): return
	push.y = 0.0
	if push.length() < 0.1:
		return
	_knock = (_knock + push).limit_length(KNOCKBACK_MAX)
	_hop = maxf(_hop, minf(push.length() * KNOCKBACK_HOP, 5.0))
	add_trauma(minf(0.4, push.length() * KNOCKBACK_SHAKE))


func _update_magic(delta: float) -> void:
	if Leisure.hands_busy(player_id):
		_stop_beam()
		_set_shield(false)
		return
	_ring_cooldown -= delta
	var now := Time.get_ticks_msec() / 1000.0
	if Input.is_action_just_pressed("magic") and not controls_locked() and not interacting():
		if now - _last_magic_press < DOUBLE_TAP:
			cast_ring()
			_last_magic_press = -10.0
		else:
			_last_magic_press = now
	# No spell, no magic. The server drains magic while it's up (and may
	# refuse to raise it).
	var want := Input.is_action_pressed("magic") and not controls_locked() and not interacting() and stats.gear.spell != null
	if want and SpellActions.beam(stats.gear.spell):
		if shield.active: _set_shield(false)
		if not stats.buffs.has_effect("quiet"): _channel_beam()
		else: _stop_beam()
		return
	_stop_beam()
	if want and not shield.active:
		_set_shield(true)
	elif shield.active and (not want or stats.mp <= 0.0):
		_set_shield(false)


func _channel_beam() -> void:
	var aim := _aim_origin_and_direction()
	var dir: Vector3 = aim[1]
	var origin := global_position + up_direction * SHOT_HEIGHT
	var hit := SpellActions.trace(self, origin, dir)
	if GameServer.pay_beam_tick(player_id):
		_beam_until = Time.get_ticks_msec() + 225
		if Net.is_client(): Net.client.send_beam(dir)
		else: SpellActions.strike(self, hit, dir, stats.gear.spell, stats)
	if Time.get_ticks_msec() >= _beam_until: return
	if not is_instance_valid(_beam_visual):
		_beam_visual = MagicBeam.new()
		_beam_visual.top_level = true
		add_child(_beam_visual)
	_beam_visual.configure(stats.gear.spell.shield_arcs)
	_aim_hold = AIM_HOLD


func _update_beam_visual() -> void:
	if not is_instance_valid(_beam_visual): return
	# Render after _smooth_render(), from the same hand as the charge glow.
	# Endpoint changes move the existing effect; they never hide/reopen it.
	var origin := model.global_position + up_direction * SHOT_HEIGHT
	var dir: Vector3 = _aim_origin_and_direction()[1]
	var hit := SpellActions.trace(self, origin, dir)
	_beam_visual.set_endpoints(model.to_global(BOW_HAND), hit.position)


func _stop_beam() -> void:
	_beam_until = 0
	if is_instance_valid(_beam_visual): _beam_visual.hide()


## A storm ward strikes back: the nearest enemy close by takes a bolt of lightning.
var _zap_ready := 0
func _ward_zap() -> void:
	var spell: Item = stats.gear.spell
	if spell == null or spell.ring.is_empty() or Time.get_ticks_msec() < _zap_ready or not is_inside_tree(): return
	_zap_ready = Time.get_ticks_msec() + 350
	var sphere := SphereShape3D.new()
	sphere.radius = 9.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform.origin = global_position
	query.collision_mask = ENEMY_LAYER
	var target: Enemy
	var nearest := INF
	for entry in get_world_3d().direct_space_state.intersect_shape(query, 16):
		var enemy := entry.collider as Enemy
		if enemy == null or enemy.hp <= 0: continue
		var d := global_position.distance_to(enemy.global_position)
		if d < nearest:
			nearest = d
			target = enemy
	if target == null: return
	var aim := target.global_position + Vector3.UP * target.height() * 0.5
	var from := global_position + Vector3.UP * 1.2
	var damage := maxi(15, roundi(float(spell.ring.damage) * 0.12 * stats.spell_multiplier(spell)))
	target.receive_weapon_hit(aim, from.direction_to(aim), damage, spell, true, self)
	var color := spell.shield_arcs
	BattleFX.bolt(get_parent(), from, aim, color)


func _set_shield(up: bool) -> bool:
	shield.active = GameServer.set_shield(player_id, up)
	GameAudio.shield(shield.active)
	return shield.active


## Sends out the equipped spell's warped ring, if it has one and there's
## enough magic.
func cast_ring() -> void:
	if interacting(): return
	var spell: Item = stats.gear.spell
	if spell == null or spell.ring.is_empty() or _ring_cooldown > 0.0 or not GameServer.request_ring(player_id):
		return
	_ring_cooldown = maxf(RING_COOLDOWN, spell.ring.get("cooldown", RING_COOLDOWN))
	ring_cast.emit(spell)
	GameAudio.play("magic_ring", global_position, {source_id = get_instance_id(), cooldown = 0.2})


## Yaw from the player toward the aim point.
func aim_yaw() -> float:
	var to := _aim_point - global_position
	if is_instance_valid(spatial_controller): to = global_basis.inverse()*to
	return atan2(-to.x, -to.z) if Vector2(to.x, to.z).length() > 0.05 else facing


## Where the mouse cursor points in the world: the first thing under it.
func _mouse_point() -> Vector3:
	if is_instance_valid(ground_view) and ground_view.free_look(): return ground_view.mouse_point()
	var mouse := get_viewport().get_mouse_position()
	var from := camera.project_ray_origin(mouse)
	var dir := camera.project_ray_normal(mouse)
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 300.0)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var body := hit.collider as CollisionObject3D
		if body and body.collision_layer & TERRAIN_LAYER:
			return hit.position  # ground: aim at it (shots climb to higher ground)
		# An enemy or object: shots fly SHOT_HEIGHT above the ground, so aim
		# where the cursor's ray crosses that height. The shot then passes
		# right under the cursor instead of at the foot of what's hovered.
		var point: Vector3 = hit.position
		for i in 2:
			var ground: float = ground_height.call(point.x, point.z) if ground_height.is_valid() else global_position.y
			var crossing = Plane(Vector3.UP, ground + SHOT_HEIGHT).intersects_ray(from, dir)
			if crossing == null:
				break
			point = crossing
		return point
	var on_plane = Plane(Vector3.UP, global_position.y + SHOT_HEIGHT).intersects_ray(from, dir)
	return on_plane if on_plane != null else global_position


## Just arrived in a world: if the body is inside something, step to the
## nearest free spot (or rise above it and fall). The server allows this one
## hop per arrival.
func clear_spawn(place: GameWorld) -> void:
	if not Leisure.seat_spec(player_id).is_empty(): return
	var spot := Unstuck.spawn_spot(self, place)
	if not spot.is_finite(): return
	global_position = spot
	velocity = Vector3.ZERO
	_step_grounded_time = 0.0
	if Net.is_client(): Net.client.send_action("unstuck", [spot, true])


## Lifts the player onto a ledge up to `height` tall (along `normal`, the
## local up) if there's room above it, only as high as the ledge needs (the
## Surface's 0.25 m voxels are small: a full lift there bounced the character
## up and down while running over them).
## At most four shape sweeps, with no per-height retry loop against tall walls.
func _try_step_up(dir: Vector3, normal := Vector3.UP, height := STEP_HEIGHT) -> bool:
	var headroom := KinematicCollision3D.new()
	var lift := height
	if test_move(global_transform, normal*height, headroom):
		lift = maxf(0.0, headroom.get_travel().dot(normal)-safe_margin)
	if lift < 0.02: return false
	var top := normal*lift
	var ahead := dir.slide(normal).normalized()*0.3
	if test_move(global_transform.translated(top), ahead):
		return false  # a wall taller than the allowed step
	var landing := KinematicCollision3D.new()
	if not test_move(global_transform.translated(top+ahead), -top, landing):
		return false
	if landing.get_normal().dot(normal) < cos(floor_max_angle):
		# A capsule resting on a voxel edge reports a rounded contact normal,
		# even when the voxel's top is flat. Confirm that top with a short ray.
		var at := landing.get_position()+ahead.normalized()*0.02
		var query := PhysicsRayQueryParameters3D.create(at+normal*0.08, at-normal*0.16, collision_mask, [get_rid()])
		var support := get_world_3d().direct_space_state.intersect_ray(query)
		if support.is_empty() or (support.normal as Vector3).dot(normal) < cos(floor_max_angle): return false
	var rise := lift+landing.get_travel().dot(normal)
	if rise <= 0.01 or rise > height: return false
	# Use the actual landing height rather than rounding every fine voxel up
	# to 15 cm increments and then falling back down from the excess lift.
	var up := normal*(rise+safe_margin+0.005)
	var clearance := KinematicCollision3D.new()
	if test_move(global_transform.translated(up), ahead, clearance):
		if clearance.get_travel().dot(ahead.normalized()) < ahead.length()-0.02: return false
	global_position += up
	_step_grounded_time = STEP_GROUNDED_GRACE
	if smooth_ground:
		_on_terrain = TERRAIN_GRACE if PhysicsServer3D.body_get_collision_layer(landing.get_collider_rid()) & TERRAIN_LAYER != 0 else 0.0
	return true


func _update_zoom(delta: float) -> void:
	if spatial_controller is SpaceTraversal and (spatial_controller as SpaceTraversal).seat!="": return
	_zoom_target = clampf(
			_zoom_target + (0.0 if controls_locked() else Input.get_axis("zoom_in", "zoom_out")) * ZOOM_SPEED * delta,
			ZOOM_MIN, ZOOM_MAX)
	camera_distance = lerpf(camera_distance, _zoom_target, minf(1.0, delta * ZOOM_SMOOTHING))


func set_zoom(distance: float) -> void:
	_zoom_target = distance
	camera_distance = distance
	_camera_reach = distance


## Critically damped spring: (value, speed) eased toward `target`. Unlike a
## lerp it never jerks when the target jumps, so the small voxel steps of a
## hill blend into one even incline. Trails a steady climb by 2 / stiffness seconds.
static func spring_toward(value: float, speed: float, target: float, stiffness: float, delta: float) -> Vector2:
	var x := stiffness * delta
	var decay := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := value - target
	var pull := (speed + stiffness * change) * delta
	return Vector2(target + (change + pull) * decay, (speed - stiffness * pull) * decay)


func _update_camera(delta: float) -> void:
	if is_instance_valid(ground_view):
		ground_view.update_camera(delta)
		_free_look_camera = ground_view.free_look()
		if _free_look_camera: return
	# Follow the model's smoothed height, then ease the camera after it, so
	# walking up a mountain moves the view gently instead of in steps.
	var target_y := global_position.y + _visual_offset + 1.0
	var eased := spring_toward(_camera_y, _camera_y_speed, target_y, CAMERA_HEIGHT_SMOOTHING, delta)
	_camera_y = eased.x
	_camera_y_speed = eased.y
	var target := Vector3(global_position.x, _camera_y, global_position.z)
	var direction := Basis(Vector3.UP, camera_yaw) * Vector3(0, sin(CAMERA_PITCH), cos(CAMERA_PITCH))
	# The camera keeps the zoom the player chose: it never pulls in because a
	# hill, wall or tree is between it and the character.
	_camera_reach = lerpf(_camera_reach, camera_distance, minf(1.0, delta * CAMERA_PULL_OUT_SPEED))
	var talking := is_instance_valid(talk_partner)
	_talk_blend = move_toward(_talk_blend, 1.0 if talking else 0.0, delta * TALK_BLEND_SPEED)
	var from := target + direction * _camera_reach
	if _talk_blend <= 0.0:
		camera.global_position = from
		camera.look_at(target)
	else:
		# Close and from the side, like a chat at the table: both of us in view.
		var other := talk_partner.global_position if talking else _talk_last
		_talk_last = other
		var mid := (global_position + other) * 0.5 + Vector3.UP * 1.05
		var across := Vector3(other.x - global_position.x, 0.0, other.z - global_position.z)
		var side := across.cross(Vector3.UP).normalized() if across.length() > 0.1 else Vector3.BACK
		if side.dot(from - mid) < 0.0:
			side = -side
		_talk_camera_timer -= delta
		if talking and (talk_partner != _talk_camera_partner or _talk_camera_timer <= 0.0):
			_talk_camera_partner = talk_partner
			_talk_camera_timer = 0.3
			_talk_camera_offset = _conversation_camera(mid, side, other) - mid
		var close := mid + _talk_camera_offset
		var k := smoothstep(0.0, 1.0, _talk_blend)
		camera.global_position = from.lerp(close, k)
		var look := target.lerp(mid, k)
		if camera.global_position.distance_to(look) > 0.01:
			camera.look_at(look)
		if talking:
			facing = lerp_angle(facing, atan2(-across.x, -across.z), minf(1.0, delta * 8.0))
			model.rotation.y = facing
	_apply_shake(delta)


## Try both sides and raised views, checking both speakers against world geometry.
func _conversation_camera(mid: Vector3, side: Vector3, other: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var span := global_position.distance_to(other)
	var distance := maxf(TALK_DISTANCE, span * 0.8 + 2.0)
	var heads := [global_position + Vector3.UP * 1.2, other + Vector3.UP * 1.2]
	for elevation in [TALK_HEIGHT, 4.5, 8.0, 16.0]:
		for angle in [0.0, PI, PI * 0.5, -PI * 0.5, PI * 0.25, -PI * 0.25, PI * 0.75, -PI * 0.75]:
			var candidate: Vector3 = mid + side.rotated(Vector3.UP, angle) * distance + Vector3.UP * elevation
			var clear := true
			for head: Vector3 in heads:
				var query := PhysicsRayQueryParameters3D.create(candidate, head, TERRAIN_LAYER | OBSTACLE_LAYER)
				query.exclude = [get_rid()]
				query.hit_from_inside = true
				if not space.intersect_ray(query).is_empty():
					clear = false
					break
			if clear:
				return candidate
	return mid + Vector3(0.2, maxf(24.0, span * 1.5), 0.2)


## Shake: smooth wobble (out-of-step sine waves) scaled by trauma squared, so
## small shakes stay gentle and only big ones really move the view.
func _apply_shake(delta: float) -> void:
	if _trauma <= 0.0:
		return
	_trauma = maxf(0.0, _trauma - SHAKE_DECAY * delta)
	_shake_time += delta
	var t := _shake_time * 28.0
	var amount := _trauma * _trauma
	var offset := Vector3(sin(t * 1.1) + sin(t * 2.3) * 0.5, sin(t * 1.7 + 1.0) + sin(t * 2.9) * 0.5, 0.0) / 1.5
	camera.global_position += camera.global_basis * (offset * SHAKE_MAX_OFFSET * amount)
	camera.rotate_object_local(Vector3.FORWARD, sin(t * 1.3 + 2.0) * SHAKE_MAX_ROLL * amount)


## Projectile impact: offline applies now; online references a server-issued shot.
func receive_attack_effects(attack: Dictionary) -> void:
	if GameServer.intro_protected(player_id) or stats.hp<=0.0: return
	if Net.is_client():
		var token := int(attack.get("status_token",0))
		if token>0: Net.client.send_action("status_hit",[token])
	else:
		GameServer.apply_effects(player_id,attack.get("effects",[]),str(attack.get("effect_source",attack.get("by","projectile"))))


func start_legacy_dash(destination: Vector3) -> bool:
	if not destination.is_finite() or frozen or controls_locked() or interacting() or _legacy_dash_left > 0.0: return false
	_legacy_dash_goal = destination
	_legacy_dash_left = float(LegacyDefs.data().abilities.dash.duration)
	_cancel_weapon_actions()
	GameAudio.play("legacy.dash")
	var glow := GearFX._motes(Color("b592e7"), 22, .35, Vector3.UP * .3, .45, .08)
	get_parent().add_child(glow)
	glow.global_position = global_position + up_direction * .7
	get_tree().create_timer(.6).timeout.connect(glow.queue_free)
	return true


## The crouch key toggles sneaking inside a raid place (and it ends on leaving one).
## The server hears of it, since it is what keepers notice (RaidWorld.stealth_notices).
func _update_crouch() -> void:
	var allowed := get_parent() is RaidWorld and not controls_locked()
	var want := crouching
	if allowed and InputMap.has_action("crouch") and Input.is_action_just_pressed("crouch"): want = not crouching
	if not allowed: want = false
	if want == crouching: return
	crouching = want
	if model is HeroModel: (model as HeroModel).crouch = 1.0 if crouching else 0.0
	if Net.is_client(): Net.client.send_action("crouch", [crouching])
