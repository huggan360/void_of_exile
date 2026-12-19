class_name WorldMap3D
extends Control
## The world map in the U menu's Map tab (M opens it): the realm as a tilted,
## sunlit 3D relief (shaders/world_map_terrain.gdshader), lifted from the
## world's height map and coloured from the minimap's picture. It has no
## backdrop of its own and fades out at its edges into the menu's glass.
## Glowing pins stand on it for you, the other players, beacons, towns,
## quests, lords and strongholds.
##
##   drag            move the map        right/middle drag  turn and tilt
##   mouse wheel     zoom (to the mouse) WASD / arrows      move, Q/E turn
##   Space           back to you
##
## Rest on players for their list with a Teleport button (PlayerPickList);
## click a beacon to travel there; click a town to fly to it. Space keeps its
## own star chart (SpaceTraversal), so this map only opens where the minimap
## shows a 2D map; elsewhere the Map tab keeps the round minimap.

## A beacon or a player was picked to travel to (the menu closes).
signal travelled

const HINT := "Drag: move   -   Right drag: turn   -   Wheel: zoom   -   Space: back to you"
const HEIGHT_SCALE := 1.5
const PITCH_MIN := 0.42   # radians above the ground
const PITCH_MAX := 1.45
const FOV := 40.0
const PIN_LIFT := 18.0
const PICK_RADIUS := 14.0  # screen pixels

var hud: Hud
var minimap: Minimap
var player: Player

var _world: GameWorld
var _container := SubViewportContainer.new()
var _view := SubViewport.new()
var _camera := Camera3D.new()
var _terrain := MeshInstance3D.new()
var _sea := MeshInstance3D.new()
var _material := ShaderMaterial.new()
var _sea_material := ShaderMaterial.new()
var _env := Environment.new()
var _sun := DirectionalLight3D.new()
var _overlay := Overlay.new()
var _city := WorldMapCity.new()
const TOP_PIXELS := 1024
var _top_view := SubViewport.new()
var _top_camera := Camera3D.new()
var _top_town := ""
## 0..1: how far the city view has come in (near a town, always in the Tavern).
var _city_blend := 0.0
var _city_town := {}
var _live_people: Array = []
var _live_timer := 0.0
var pick_list := PlayerPickList.new()

var _origin := Vector2.ZERO
var _size := 512.0
var _sea_y := -1000.0
var _height_scale := HEIGHT_SCALE
var _target := Vector3.ZERO
var _yaw := 0.0
var _pitch := 0.95
var _distance := 600.0
var _goal_target := Vector3.ZERO
var _goal_yaw := 0.0
var _goal_pitch := 0.95
var _goal_distance := 600.0
var _drag_button := 0
var _drag_moved := 0.0
var _last_mouse := Vector2.ZERO
var _hover := {}          # the pin under the mouse
var _near_players: Array = []
var _far_colors: Texture2D
var _own_colors: Texture2D  # a world whose map picture the map draws itself (the Tavern)

static var _surface_heights: ImageTexture
static var _surface_colors: ImageTexture
static var _surface_ground: ImageTexture
## Height maps of other worlds, by world instance id (meters, RF).
static var _heights := {}


class Overlay extends Control:
	var map: WorldMap3D
	func _draw() -> void: map._draw_pins(self)


func _exit_tree() -> void:
	if _prep_task >= 0: WorkerThreadPool.wait_for_task_completion(_prep_task)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_container.stretch = true
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Fade out at the edges into the menu's glass.
	var fade := ShaderMaterial.new()
	fade.shader = preload("res://shaders/world_map_fade.gdshader")
	_container.material = fade
	add_child(_container)
	_view.world_3d = World3D.new()  # its own world, shared with the top-down camera
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_container.add_child(_view)
	_env.background_mode = Environment.BG_CLEAR_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.62, 0.72, 0.86)
	_env.ambient_light_energy = 0.75
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_exposure = 1.05
	_env.ssao_enabled = true
	_env.ssao_radius = 2.0
	_env.ssao_intensity = 1.6
	_env.glow_enabled = true
	_env.glow_intensity = 0.25
	_env.glow_hdr_threshold = 1.2  # only what really shines (the Sanctum's orb)
	_env.adjustment_enabled = true
	_env.adjustment_saturation = 1.12
	_env.adjustment_contrast = 1.05
	# A light haze far off (the sky behind stays clear: the menu shows through).
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.7, 0.8, 0.92)
	_env.fog_sky_affect = 0.0
	var environment := WorldEnvironment.new()
	environment.environment = _env
	_view.add_child(environment)
	# The top-down city picture: clear (no haze) and a touch brighter, for the small minimap.
	var top_env := _env.duplicate() as Environment
	top_env.fog_enabled = false
	top_env.ssao_enabled = false
	top_env.tonemap_exposure = 1.2
	top_env.adjustment_saturation = 1.3
	_top_camera.environment = top_env
	# A warm afternoon sun from the south-west, casting the mountains' shadows.
	_sun.light_color = Color(1.0, 0.94, 0.82)
	_sun.light_energy = 1.35
	_sun.shadow_enabled = true
	_sun.shadow_blur = 1.5
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.rotation = Vector3(deg_to_rad(-38.0), deg_to_rad(-140.0), 0.0)
	_view.add_child(_sun)
	_camera.fov = FOV
	_camera.current = true
	_view.add_child(_camera)
	# The minimap's city picture: the same scene seen straight down, buildings only.
	_top_view.transparent_bg = true
	_top_view.msaa_3d = Viewport.MSAA_4X
	_top_view.size = Vector2i(TOP_PIXELS, TOP_PIXELS)
	_top_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_top_view.world_3d = _view.world_3d
	add_child(_top_view)
	_top_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_top_camera.cull_mask = WorldMapCity.CITY_LAYER
	_top_camera.current = true
	_top_view.add_child(_top_camera)
	_material.shader = preload("res://shaders/world_map_terrain.gdshader")
	_terrain.material_override = _material
	_terrain.extra_cull_margin = 4000.0  # the shader lifts it
	_view.add_child(_terrain)
	_sea_material.shader = preload("res://shaders/world_map_sea.gdshader")
	_sea.material_override = _sea_material
	_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_view.add_child(_sea)
	_view.add_child(_city)
	_overlay.map = self
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)
	add_child(pick_list)
	pick_list.teleported.connect(func() -> void: travelled.emit())
	hide()
	set_process(false)


## True where this map can open (a 2D map exists; not in space).
func can_open() -> bool:
	return is_instance_valid(minimap) and minimap.has_world_map()


func open() -> void:
	if not can_open(): return
	if minimap.world != _world and minimap.world != _prep_world: prepare(minimap.world)
	_finish_prepare()
	var here := _ground(player.global_position.x, player.global_position.z)
	_goal_target = here
	_goal_yaw = player.camera_yaw
	_goal_pitch = 0.95
	_goal_distance = _size * 0.6 if _city.always_city else clampf(_size * 0.18, 60.0, 900.0)
	_target = _goal_target
	_yaw = _goal_yaw - 0.35
	_pitch = 1.3
	_distance = _goal_distance * 1.8  # it swoops down as it opens
	_hover = {}
	_near_players = []
	_container.stretch = true  # sized by the menu again (see the warm-up frame)
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	show()
	set_process(true)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.25)


func close() -> void:
	if not visible or not is_node_ready(): return
	pick_list.close()
	hide()
	set_process(_prep_task >= 0)
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


# --- Building the map for a world (in the background) ------------------------------------

var _prep_task := -1
var _prep_world: GameWorld
var _prep := {}

## Gets the map ready for a world you just entered (Hud.set_world): the heavy
## pictures on a worker thread, then the scene, then one hidden render so its
## shaders are compiled, and M opens at once.
func prepare(world: GameWorld) -> void:
	if not is_node_ready() or not is_instance_valid(world) or world == _world or world == _prep_world: return
	if not (is_instance_valid(minimap) and minimap.world == world and minimap.has_world_map()): return
	_finish_prepare()
	_prep_world = world
	var info := {size = world.half_extent * 2, half = world.half_extent, hall = world as HallWorld}
	var island := world as IslandWorld
	info.surface = island.generator.map if island != null and island.generator != null and island.generator.map is SurfaceMap else null
	info.colors = minimap.map_image() if minimap.is_prebaked() else null
	_prep = {}
	_prep_task = WorkerThreadPool.add_task(_gather.bind(info))
	set_process(true)


## Worker thread: everything that is only number crunching.
func _gather(info: Dictionary) -> void:
	var out := {}
	var size: int = info.size
	var surface: SurfaceMap = info.surface
	if surface != null and size == SurfaceMap.N:
		if _surface_heights == null: out.heights = Image.create_from_data(SurfaceMap.N, SurfaceMap.N, false, Image.FORMAT_RG8, surface.height)
		if _surface_ground == null: out.ground = Image.create_from_data(SurfaceMap.N, SurfaceMap.N, false, Image.FORMAT_R8, surface.ground)
	elif info.hall != null:
		# The Tavern's whole baked island and its sea, straight from its columns
		# (read only): heights, and the ground's own colours (the world's map
		# colours mark where houses stand, but the map shows the real houses).
		var terrain: HomeTerrain = (info.hall as HallWorld).home_terrain
		var half := HomeTerrain.EXTENT
		var side := HomeTerrain.SIDE
		var img := Image.create_empty(side, side, false, Image.FORMAT_RF)
		var colors := Image.create_empty(side, side, true, Image.FORMAT_RGB8)
		for z in side:
			for x in side:
				img.set_pixel(x, z, Color(terrain.stand_height(x - half, z - half), 0, 0))
				colors.set_pixel(x, z, terrain.map_color(x - half, z - half))
		colors.generate_mipmaps()
		out.sampled = img
		out.colors = colors
	var colors: Image = info.colors
	if colors != null and (_surface_colors == null or _surface_colors.get_width() != size / 2):
		var img := colors.duplicate() as Image
		img.resize(size / 2, size / 2, Image.INTERPOLATE_BILINEAR)
		img.generate_mipmaps()
		out.far = img
	_prep = out


func _finish_prepare() -> void:
	if _prep_task < 0: return
	WorkerThreadPool.wait_for_task_completion(_prep_task)
	_prep_task = -1
	var world := _prep_world
	_prep_world = null
	if is_instance_valid(world) and minimap.world == world: _build(world, _prep)
	_prep = {}
	if not visible:
		# One hidden frame compiles the map's shaders before anyone opens it.
		_target = _ground(player.global_position.x, player.global_position.z)
		_distance = clampf(_size * 0.18, 60.0, 900.0)
		_place_camera()
		# In the closed menu the container may be laid out at a pixel or two;
		# SSAO's buffers need the view at least 32 px wide and tall (smaller,
		# its depth mipmaps fail with a burst of render errors). Drawn at a
		# fixed size then; open() hands the size back to the container.
		if _container.size.x < 64.0 or _container.size.y < 64.0:
			_container.stretch = false
			_view.size = Vector2i(256, 256)
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _build(world: GameWorld, data: Dictionary) -> void:
	_world = world
	_size = float(world.half_extent * 2)
	_origin = Vector2(-world.half_extent, -world.half_extent)
	_own_colors = null
	if world is HallWorld:
		# The whole baked island with the sea round it (wider than the playable area).
		_size = float(HomeTerrain.SIDE)
		_origin = -Vector2.ONE * HomeTerrain.EXTENT
		if data.has("colors"): _own_colors = ImageTexture.create_from_image(data.colors)
	var island := world as IslandWorld
	var surface: SurfaceMap = island.generator.map if island != null and island.generator != null else null
	var packed := surface != null and int(_size) == SurfaceMap.N
	var heights: Texture2D
	if packed:
		if data.has("heights"): _surface_heights = ImageTexture.create_from_image(data.heights)
		if data.has("ground"): _surface_ground = ImageTexture.create_from_image(data.ground)
		heights = _surface_heights
		_sea_y = float(IslandGenerator.SEA_LEVEL)
		_material.set_shader_parameter("ground_tex", _surface_ground)
	elif data.has("sampled"):
		heights = ImageTexture.create_from_image(data.sampled)
		_sea_y = float(IslandGenerator.SEA_LEVEL) + 0.6 if world is HallWorld else -1000.0
	else:
		heights = _sampled_heights(world)
		_sea_y = -1000.0
	# Low spots of small worlds (dungeons, halls) barely rise: lift them more.
	_height_scale = HEIGHT_SCALE if _size > 1024.0 else 1.0
	_far_colors = null
	if data.has("far"): _surface_colors = ImageTexture.create_from_image(data.far)
	if minimap.is_prebaked(): _far_colors = _surface_colors
	_city.build(world, _ground, _height_scale)
	_top_town = ""
	_city_blend = 0.0
	_city_town = {}
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(_size, _size)
	# Big worlds: a vertex every ~6 m; small ones (the Tavern, halls): every metre.
	var cells := clampi(int(_size / 6.0) if _size > 1024.0 else int(_size), 16, 640)
	mesh.subdivide_width = cells
	mesh.subdivide_depth = cells
	_terrain.mesh = mesh
	_terrain.position = Vector3(_origin.x + _size * 0.5, 0, _origin.y + _size * 0.5)
	_material.set_shader_parameter("height_tex", heights)
	_material.set_shader_parameter("packed_u16", packed)
	_material.set_shader_parameter("has_ground", packed)
	_material.set_shader_parameter("map_origin", _origin)
	_material.set_shader_parameter("map_size", _size)
	_material.set_shader_parameter("height_scale", _height_scale)
	_material.set_shader_parameter("sea_y", _sea_y)
	_material.set_shader_parameter("map_tex", _own_colors if _own_colors else minimap.map_texture())
	_material.set_shader_parameter("map_far", _own_colors if _own_colors else _far_colors if _far_colors else minimap.map_texture())
	# Small worlds: every block drawn crisp (no blur) with a fine grain, like the voxel ground.
	_material.set_shader_parameter("crisp", _size <= 1024.0)
	_material.set_shader_parameter("explored_tex", minimap.explored_texture())
	_sea.visible = _sea_y > -999.0
	if _sea.visible:
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * _size * 5.5
		_sea.mesh = plane
		_sea.position = Vector3(_origin.x + _size * 0.5, _sea_y * _height_scale - 0.6, _origin.y + _size * 0.5)
		_sea_material.set_shader_parameter("land_center", _origin + Vector2.ONE * _size * 0.5)
		_sea_material.set_shader_parameter("land_half", _size * 0.5)


## Ground heights of a small world without a baked map, sampled once (meters).
func _sampled_heights(world: GameWorld) -> Texture2D:
	var key := world.get_instance_id()
	if _heights.has(key): return _heights[key]
	var res := clampi(int(_size), 8, 256)
	var step := _size / res
	var img := Image.create_empty(res, res, false, Image.FORMAT_RF)
	for z in res:
		for x in res:
			img.set_pixel(x, z, Color(world.ground_height(_origin.x + (x + 0.5) * step, _origin.y + (z + 0.5) * step), 0, 0))
	_heights.clear()  # only the world you're in
	_heights[key] = ImageTexture.create_from_image(img)
	return _heights[key]


## Where a world point sits on the map's relief.
func _ground(x: float, z: float) -> Vector3:
	var h := _world.ground_height(x, z) if is_instance_valid(_world) else 0.0
	return Vector3(x, maxf(h, _sea_y) * _height_scale, z)


# --- Every frame -----------------------------------------------------------------------

func _process(delta: float) -> void:
	if _prep_task >= 0 and WorkerThreadPool.is_task_completed(_prep_task): _finish_prepare()
	if not visible:
		if _prep_task < 0: set_process(false)
		return
	if not is_instance_valid(_world) or minimap.world != _world:
		close()
		return
	_keys(delta)
	var k := 1.0 - exp(-12.0 * delta)
	_target = _target.lerp(_goal_target, k)
	_yaw = lerp_angle(_yaw, _goal_yaw, k)
	_pitch = lerpf(_pitch, _goal_pitch, k)
	_distance = lerpf(_distance, _goal_distance, k)
	_place_camera()
	if _own_colors == null:
		var near := minimap.map_texture()
		_material.set_shader_parameter("map_tex", near)
		_material.set_shader_parameter("map_far", _far_colors if _far_colors else near)
	_material.set_shader_parameter("explored_tex", minimap.explored_texture())
	_update_city(delta)
	_env.fog_density = 0.15 / maxf(_distance * 4.0, 1.0)
	_sun.directional_shadow_max_distance = _distance * 3.0 + 200.0
	_overlay.queue_redraw()


func _place_camera() -> void:
	var dir := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	_camera.position = _target + dir * _distance
	_camera.look_at(_target, Vector3.UP)
	_camera.near = maxf(0.5, _distance * 0.01)
	_camera.far = _distance * 6.0 + _size * 2.0


func _keys(delta: float) -> void:
	if player.typing: return
	var move := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP): move.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): move.y += 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): move.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): move.x += 1
	if move != Vector2.ZERO:
		var forward := Vector3(-sin(_yaw), 0, -cos(_yaw))
		var right := Vector3(cos(_yaw), 0, -sin(_yaw))
		var step := (right * move.x - forward * move.y).normalized() * _distance * 1.2 * delta
		_goal_target = _clamp_target(_goal_target + step)
	if Input.is_physical_key_pressed(KEY_Q): _goal_yaw += 1.6 * delta
	if Input.is_physical_key_pressed(KEY_E): _goal_yaw -= 1.6 * delta


func _clamp_target(at: Vector3) -> Vector3:
	var lo := _origin - Vector2.ONE * 64.0
	var hi := _origin + Vector2.ONE * (_size + 64.0)
	var flat := Vector2(clampf(at.x, lo.x, hi.x), clampf(at.z, lo.y, hi.y))
	return Vector3(flat.x, _ground(flat.x, flat.y).y, flat.y)


## The point on the ground (at the target's height) under a screen position.
func _ground_under(screen: Vector2) -> Vector3:
	var from := _camera.project_ray_origin(screen)
	var ray := _camera.project_ray_normal(screen)
	var hit: Variant = Plane(Vector3.UP, _target.y).intersects_ray(from, ray)
	return hit if hit != null else _target


# --- Input -------------------------------------------------------------------------------

## Keys while open (Hud._input; the menu itself closes on M / Esc): Space comes back to you.
func handle_key(event: InputEvent) -> bool:
	if not is_visible_in_tree(): return false
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		_goal_target = _ground(player.global_position.x, player.global_position.z)
		return true
	return false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and mb.pressed:
			_zoom_at(mb.position, -1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0)
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if mb.pressed:
				_drag_button = mb.button_index
				_drag_moved = 0.0
				_last_mouse = mb.position
				if mb.double_click and mb.button_index == MOUSE_BUTTON_LEFT:
					_goal_target = _clamp_target(_ground_under(mb.position))
					_goal_distance = maxf(_goal_distance * 0.5, 25.0)
			elif mb.button_index == _drag_button:
				if _drag_moved < 5.0 and mb.button_index == MOUSE_BUTTON_LEFT: _click()
				_drag_button = 0
		accept_event()
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if _drag_button != 0:
			_drag_moved += motion.relative.length()
			if _drag_button == MOUSE_BUTTON_LEFT:
				var a := _ground_under(_last_mouse)
				var b := _ground_under(motion.position)
				_target = _clamp_target(_target + a - b)
				_goal_target = _target
				_place_camera()
			else:
				_goal_yaw -= motion.relative.x * 0.006
				_goal_pitch = clampf(_goal_pitch + motion.relative.y * 0.004, PITCH_MIN, PITCH_MAX)
			_last_mouse = motion.position
			pick_list.release()
		else:
			_hover_at(motion.position)
		accept_event()


func _zoom_at(screen: Vector2, steps: float) -> void:
	var before := _goal_distance
	_goal_distance = clampf(_goal_distance * pow(1.18, steps), 25.0, _size * 1.15)
	# Zoom towards the point under the mouse.
	var toward := _ground_under(screen)
	var shift := 1.0 - _goal_distance / before
	_goal_target = _clamp_target(_goal_target + (toward - _goal_target) * shift)


func _hover_at(mouse: Vector2) -> void:
	var near := []
	for entry: Array in minimap.others():
		var at := _ground(float(entry[2]), float(entry[3]))
		if _camera.is_position_behind(at): continue
		var d := _camera.unproject_position(at).distance_to(mouse)
		if d < PICK_RADIUS: near.append([d, entry])
	near.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	_near_players = near.map(func(x: Array) -> Array: return x[1])
	if not _near_players.is_empty():
		pick_list.offer(_near_players, get_global_transform() * mouse)
		_hover = {}
	else:
		pick_list.release()
		_hover = _pin_at(mouse)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not _hover.is_empty() or not _near_players.is_empty() else Control.CURSOR_ARROW


func _pin_at(mouse: Vector2) -> Dictionary:
	var best := {}
	var best_d := PICK_RADIUS + 4.0
	for m: Dictionary in _badges():
		var at := _ground(m.pos.x, m.pos.z)
		if _camera.is_position_behind(at): continue
		var d := (_camera.unproject_position(at) - Vector2(0, PIN_LIFT)).distance_to(mouse)
		if d < best_d:
			best_d = d
			best = m
	if not best.is_empty(): return best
	for m: Dictionary in _pins():
		if str(m.get("kind", "")) not in ["beacon", "town", "home", "raid"]: continue
		var at := _ground(m.pos.x, m.pos.z)
		if _camera.is_position_behind(at): continue
		var icon := _camera.unproject_position(at) - Vector2(0, PIN_LIFT + 4.0)
		var d := icon.distance_to(mouse)
		if d < best_d:
			best_d = d
			best = m
	return best


func _click() -> void:
	if _hover.is_empty(): return
	match str(_hover.get("kind", "")):
		"beacon":
			if Net.is_client() and Net.client != null:
				Net.client.send_action("beacon", [int(_hover.beacon)])
				travelled.emit()
		_:
			# A town flies into its city view; a person or landmark closer still.
			_goal_target = _ground(_hover.pos.x, _hover.pos.z)
			_goal_distance = minf(_goal_distance, 80.0 if _hover.has("town") or str(_hover.kind) in ["orb", "tree"] else 200.0)


# --- Pins --------------------------------------------------------------------------------

func _pins() -> Array:
	var all: Array = minimap.markers.duplicate()
	all.append_array(minimap.realm_markers())
	all.append_array(minimap.live_markers)
	return all


func _draw_pins(canvas: Control) -> void:
	if not visible or not is_instance_valid(_world): return
	var font := UIStyle.font()
	var bold := UIStyle.bold()
	var screen := canvas.get_rect().grow(-10)  # pins stop short of the faded edge
	var close_up := _distance < _size * 0.22
	# Pins, back to front so near ones sit on top.
	var shown := []
	for m: Dictionary in _pins():
		var at := _ground(m.pos.x, m.pos.z)
		if _camera.is_position_behind(at): continue
		var p := _camera.unproject_position(at)
		if not screen.has_point(p): continue
		shown.append([_camera.global_position.distance_squared_to(at), p, m])
	shown.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for s: Array in shown:
		var p: Vector2 = s[1]
		var m: Dictionary = s[2]
		var kind := str(m.get("kind", ""))
		var color: Color = m.get("color", Color.WHITE)
		if kind == "contact":
			canvas.draw_circle(p, 7.0, Color(color, 0.18))
			MapIcons.draw(canvas, kind, p, color, 1.1)
			continue
		var hovered: bool = not _hover.is_empty() and _hover == m
		canvas.draw_circle(p, 10.0, Color(color, 0.12))
		canvas.draw_circle(p, 5.0, Color(color, 0.25))
		canvas.draw_circle(p, 2.0, color)
		var icon := p - Vector2(0, PIN_LIFT)
		canvas.draw_line(p, icon, Color(1, 1, 1, 0.45), 1.5, true)
		MapIcons.draw(canvas, kind, icon - Vector2(0, 4), color, 1.45 if hovered else 1.25)
		var label := str(m.get("label", ""))
		if label != "" and (kind in ["town", "home"] or close_up or hovered):
			if hovered and kind == "beacon": label += "  -  click to travel"
			var size := 15 if kind in ["town", "home"] else 13
			var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			var at := icon + Vector2(-width * 0.5, -18)
			canvas.draw_string_outline(bold if hovered else font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.75))
			canvas.draw_string(bold if hovered else font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, UIStyle.ACCENT if hovered else UIStyle.TEXT)
	# Other players: gold dots, named when close.
	var picked := {}
	for e: Array in _near_players: picked[str(e[1])] = true
	for entry: Array in minimap.others():
		var at := _ground(float(entry[2]), float(entry[3]))
		if _camera.is_position_behind(at): continue
		var p := _camera.unproject_position(at)
		if not screen.has_point(p): continue
		var on := picked.has(str(entry[1]))
		canvas.draw_circle(p, 13.0 if on else 9.0, Color(Minimap.PLAYER_DOT, 0.22))
		canvas.draw_circle(p, 5.2, MapIcons.INK)
		canvas.draw_circle(p, 3.8, Minimap.PLAYER_DOT)
		if close_up or on:
			var text := str(entry[1])
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			canvas.draw_string_outline(font, p + Vector2(-width * 0.5, -12), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0, 0, 0, 0.75))
			canvas.draw_string(font, p + Vector2(-width * 0.5, -12), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Minimap.PLAYER_DOT)
	_draw_badges(canvas, font, bold, screen)
	_draw_me(canvas)
	_draw_city_title(canvas)


# --- The city view ---------------------------------------------------------------------------

## The town around a world point (or {}), once the map is ready for `world`.
func town_near(world: GameWorld, at: Vector2) -> Dictionary:
	if world != _world or not is_instance_valid(_world): return {}
	return _city.town_at(at, 12.0)


## A top-down picture of a town's buildings for the minimap (rendered once per
## town): {texture, origin (world x/z of its top-left), size (meters)}.
func city_picture(town: Dictionary) -> Dictionary:
	var span := float(town.radius) * 2.0 + 24.0
	var center: Vector2 = town.center
	if _top_town != str(town.name):
		_top_town = str(town.name)
		_top_camera.size = span
		_top_camera.near = 1.0
		_top_camera.far = 500.0
		var ground := _ground(center.x, center.y)
		_top_camera.look_at_from_position(Vector3(center.x, ground.y + 200.0, center.y), Vector3(center.x, ground.y, center.y), Vector3.FORWARD)
		_top_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	return {texture = _top_view.get_texture(), origin = center - Vector2.ONE * span * 0.5, size = span}


## Who to show in a town (Surface plans, or the Tavern's people where they stand now).
func town_people(town: Dictionary) -> Array:
	if _city.always_city:
		_live_timer -= get_process_delta_time()
		if _live_timer <= 0.0 or _live_people.is_empty():
			_live_timer = 0.4
			_live_people = _city.live_people()
		return _live_people
	return _city.people.filter(func(p: Dictionary) -> bool: return p.town == town.name)

## Near a town (and always in the Tavern) its people come in as badges and its name shows.
func _update_city(delta: float) -> void:
	var town := _city.town_at(Vector2(_target.x, _target.z))
	var close := not town.is_empty() and (_city.always_city or _distance < maxf(260.0, float(town.radius) * 3.2))
	if close and town.name != _city_town.get("name", ""):
		if _city_blend > 0.05: close = false  # fade the old town out first
		else: _city_town = town
	_city_blend = move_toward(_city_blend, 1.0 if close else 0.0, delta * 3.0)
	if _city.always_city:
		_live_timer -= delta
		if _live_timer <= 0.0:
			_live_timer = 0.4
			_live_people = _city.live_people()


## Landmarks always; a town's people while its city view is in.
func _badges() -> Array:
	var out: Array = _city.landmarks.duplicate()
	if _city_blend > 0.5:
		if _city.always_city: out.append_array(_live_people)
		else:
			var town_name := str(_city_town.get("name", ""))
			out.append_array(_city.people.filter(func(p: Dictionary) -> bool: return p.town == town_name))
	return out


func _draw_badges(canvas: Control, font: Font, bold: Font, screen: Rect2) -> void:
	var people: Array = []
	if _city_blend > 0.01:
		if _city.always_city: people = _live_people
		else:
			var town_name := str(_city_town.get("name", ""))
			people = _city.people.filter(func(p: Dictionary) -> bool: return p.town == town_name)
	var fade_in := _city_blend * _city_blend * (3.0 - 2.0 * _city_blend)
	for group: Array in [[_city.landmarks, 1.0], [people, fade_in]]:
		var alpha: float = group[1]
		if alpha <= 0.01: continue
		for m: Dictionary in group[0]:
			var at := _ground(m.pos.x, m.pos.z)
			if _camera.is_position_behind(at): continue
			var p := _camera.unproject_position(at)
			if not screen.has_point(p): continue
			var hovered: bool = not _hover.is_empty() and _hover == m
			# Badges rise into place as the city view comes in.
			var icon := p - Vector2(0, PIN_LIFT * (0.4 + 0.6 * alpha))
			canvas.draw_line(p, icon, Color(1, 1, 1, 0.4 * alpha), 1.2, true)
			canvas.draw_circle(p, 2.2, Color(1, 1, 1, 0.8 * alpha))
			MapIcons.badge(canvas, str(m.kind), icon, alpha, (1.15 if hovered else 0.95) * (0.7 + 0.3 * alpha))
			if hovered or (alpha > 0.6 and _distance < 140.0) or (str(m.kind) in ["orb", "tree"] and _distance < 900.0):
				var text := str(m.label)
				var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
				var where := icon + Vector2(-width * 0.5, -17)
				var f := bold if hovered else font
				canvas.draw_string_outline(f, where, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0, 0.75 * alpha))
				canvas.draw_string(f, where, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(UIStyle.ACCENT if hovered else UIStyle.TEXT, alpha))


## The town's name slides in at the top left with the city view.
func _draw_city_title(canvas: Control) -> void:
	if _city_blend <= 0.01 or _city_town.is_empty(): return
	var fade_in := _city_blend * _city_blend * (3.0 - 2.0 * _city_blend)
	var at := Vector2(40.0 - (1.0 - fade_in) * 30.0, 58.0)
	var heading := UIStyle.heading_font()
	var town_name := str(_city_town.name)
	var kind := str(_city_town.get("kind", "")).capitalize()
	canvas.draw_string_outline(heading, at, town_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 6, Color(0, 0, 0, 0.5 * fade_in))
	canvas.draw_string(heading, at, town_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(UIStyle.TEXT, fade_in))
	var line_w := heading.get_string_size(town_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	var town_color: Color = _city_town.get("color", UIStyle.ACCENT)
	canvas.draw_line(at + Vector2(0, 10), at + Vector2(line_w * fade_in, 10), Color(town_color, fade_in), 3.0, true)
	if kind != "":
		canvas.draw_string(UIStyle.font(), at + Vector2(0, 34), kind, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(UIStyle.TEXT_DIM, fade_in))


## You: a pulsing ring and an arrow the way you face.
func _draw_me(canvas: Control) -> void:
	var pos := player.global_position
	var at := _ground(pos.x, pos.z)
	if _camera.is_position_behind(at): return
	var p := _camera.unproject_position(at)
	var forward := Vector3(-sin(player.facing), 0, -cos(player.facing))
	var ahead := _camera.unproject_position(at + forward * maxf(_distance * 0.02, 1.0))
	var dir := (ahead - p).normalized() if ahead.distance_to(p) > 0.01 else Vector2.UP
	var pulse := fmod(Time.get_ticks_msec() / 1400.0, 1.0)
	canvas.draw_arc(p, 8.0 + pulse * 22.0, 0, TAU, 40, Color(UIStyle.ACCENT, 0.6 * (1.0 - pulse)), 2.0, true)
	canvas.draw_circle(p, 12.0, Color(UIStyle.ACCENT, 0.18))
	var side := dir.orthogonal()
	var shape := PackedVector2Array([p + dir * 11.0, p - dir * 7.0 + side * 8.0, p - dir * 3.0, p - dir * 7.0 - side * 8.0])
	canvas.draw_polyline(shape + PackedVector2Array([shape[0]]), MapIcons.INK, 4.0, true)
	canvas.draw_colored_polygon(shape, Color.WHITE)
