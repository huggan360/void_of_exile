class_name SpatialController
extends Node
## Drives the local player in a full 3D world (SpatialWorld): its own gravity,
## camera and aiming. Player delegates physics and aim to it while it exists.
var player: Player
var first_person := 0.0
var look_pitch := 0.0
var cinematic := false
var _fp_shield: MeshInstance3D

var _focus: CameraAttributesPractical
var _focus_camera: Camera3D
var _focus_distance := -1.0
var _see_through := 0.0
## 0..1 how far into the close shoulder view (rooms, houses, bars).
var close_view := 0.0
var _blend := 1.0
var _blend_key := ""
var _blend_from := Transform3D()
var _blend_from_fov := 0.0
var _last_pose := Transform3D()
var _last_fov := 0.0
const BLEND_TIME := 0.6


## Every drawn frame after the camera is placed, naming the view in use
## ("overhead", "shoulder"...): a change of view glides from where the
## camera was instead of cutting.
func blend_view(camera: Camera3D, key: String, delta: float) -> void:
	if not is_instance_valid(camera) or not camera.current:
		_blend_key = ""
		return
	if _blend_key != "" and key != _blend_key and _last_fov > 0.0:
		_blend_from = _last_pose
		_blend_from_fov = _last_fov
		_blend = 0.0
	_blend_key = key
	if _blend < 1.0:
		_blend = minf(1.0, _blend + delta / BLEND_TIME)
		var k := smoothstep(0.0, 1.0, _blend)
		camera.global_transform = _blend_from.interpolate_with(camera.global_transform, k)
		camera.fov = lerpf(_blend_from_fov, camera.fov, k)
	_last_pose = camera.global_transform
	_last_fov = camera.fov

func physics_step(_delta: float) -> void:
	pass

## Where the cursor (or the first-person crosshair) points in the world.
func mouse_point() -> Vector3:
	return player.global_position-player.global_basis.z*10.0

## [origin, direction] of the player's next shot.
func aim_ray() -> Array:
	var origin := player.global_position+player.up_direction
	return [origin,(player._aim_point-origin).normalized()]

func hide_overlay() -> void:
	pass

func start_gate_cinematic(_scene: Dictionary) -> void:
	pass

## Renders the inside of the actual shield bubble for first person (the
## bubble itself only shows its outside). It surrounds the body, follows
## local gravity and stays in place as the player turns their head.
func _build_first_person_shield() -> void:
	_fp_shield = MeshInstance3D.new()
	_fp_shield.name = "FirstPersonShield"
	_fp_shield.set_meta("portal_ignore",true)
	var shield_shape := player.shield._hex.mesh.duplicate() as SphereMesh
	shield_shape.flip_faces = true
	_fp_shield.mesh = shield_shape
	_fp_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fp_shield.hide()
	player.shield._hex.add_child(_fp_shield)

func _update_first_person_shield() -> void:
	if not is_instance_valid(_fp_shield): return
	var shield := player.shield
	var intensity := shield._intensity*smoothstep(0.75,1.0,first_person)
	_fp_shield.visible = intensity>0.01 and player.stats.hp>0.0 and not player.input_locked and not cinematic and not player.frozen
	if not _fp_shield.visible: return
	_fp_shield.material_override = shield._hex_material

## Depth of field (Graphics setting) for the ground cameras: the character is
## in focus; the distance, and whatever stands between the camera and them
## (treetops seen from overhead), go soft. Free-look views (over the shoulder,
## first person) pass `target`, what the crosshair is on: that stays sharp and
## only what lies well beyond it softens. A null camera or `off` takes it away.
func _update_focus(camera: Camera3D, delta: float, off := false, target := Vector3.INF) -> void:
	if camera != _focus_camera and is_instance_valid(_focus_camera) and _focus_camera.attributes == _focus:
		_focus_camera.attributes = null
	_focus_camera = camera
	if off or AppSettings.graphics.get("depth_of_field", "on") == "off" or not is_instance_valid(camera):
		if _focus and is_instance_valid(camera) and camera.attributes == _focus: camera.attributes = null
		_focus_distance = -1.0
		return
	if _focus == null or camera.attributes != _focus:
		if _focus == null:
			_focus = CameraAttributesPractical.new()
			_focus.dof_blur_far_enabled = true
		camera.attributes = _focus
	var aimed := target.is_finite()
	# Focus on what the crosshair is on, but never farther than this: past it
	# the far band starts, so the near world stays sharp and the distance soft.
	const FOCUS_REACH := 40.0
	# The character is always in focus; the near band is measured from them,
	# so whatever stands between the lens and the character (a tree, a roof
	# edge, a wall corner) blurs more the closer it is to the camera, in every
	# view and at every camera distance (the close view's band is closer too).
	var character := camera.global_position.distance_to(player.global_position + player.up_direction)
	var aim := character
	if aimed: aim = clampf(camera.global_position.distance_to(target), character, FOCUS_REACH)
	# Eased, so the bands don't breathe with every step, shake, hill or the
	# crosshair crossing a tree (and glide when the view changes).
	if _focus_distance < 0.0: _focus_distance = aim
	else: _focus_distance = lerpf(_focus_distance, aim, 1.0 - exp(-3.0 * delta))
	var focus := maxf(_focus_distance, character)
	var close := close_view if aimed else 0.0
	_focus.dof_blur_near_enabled = true
	if aimed:
		_focus.dof_blur_near_distance = character * 0.8
		_focus.dof_blur_near_transition = character * 0.55
	else:
		# Overhead the band starts just above the character, so treetops and
		# roofs a few metres up already soften.
		_focus.dof_blur_near_distance = maxf(character - 3.0, character * 0.6)
		_focus.dof_blur_near_transition = character * 0.35
	# The blur is stronger now (for the near band); the far band starts and
	# ramps later in step, so the distance looks as soft as it did.
	var depth := maxf(24.0, focus * 0.6) if not aimed else lerpf(maxf(20.0, focus * 0.7), maxf(4.0, focus * 0.45), close)
	_focus.dof_blur_far_distance = focus + depth
	_focus.dof_blur_far_transition = maxf(40.0, focus * 1.4) if not aimed else lerpf(maxf(48.0, focus * 1.6), maxf(10.0, focus * 0.8), close)
	_focus.dof_blur_amount = 0.12 if not aimed else lerpf(0.11, 0.13, close)

## A soft round window opens around the character through whatever stands
## between them and the camera (treetops, roofs, trunks, bushes), overhead and
## over the shoulder: see voxel_model.gdshader. `share` is the window's radius
## as a share of the screen height; 0 closes it.
func _update_see_through(camera: Camera3D, delta: float, share: float) -> void:
	var want := 1.0 if share > 0.0 and is_instance_valid(camera) and player.stats.hp > 0.0 and (not player.interacting() or (self is GroundView and (self as GroundView).world.roofed)) else 0.0
	# A cut to another camera closes the window at once (it never fades over a film).
	_see_through = move_toward(_see_through, want, delta * 3.0) if want > 0.0 or camera == player.camera else 0.0
	if _see_through <= 0.0 or not is_instance_valid(camera):
		RenderingServer.global_shader_parameter_set("see_through", Vector4.ZERO)
		return
	var body := player.global_position + player.up_direction * 0.9
	if camera.is_position_behind(body):
		RenderingServer.global_shader_parameter_set("see_through", Vector4.ZERO)
		return
	var viewport := get_viewport()
	var scale := viewport.scaling_3d_scale if viewport is Viewport else 1.0
	var at := camera.unproject_position(body) * scale
	var depth := -(camera.global_transform.affine_inverse() * body).z
	var radius := viewport.get_visible_rect().size.y * scale * share * _see_through
	RenderingServer.global_shader_parameter_set("see_through", Vector4(at.x, at.y, radius, depth))

func _clear_view_effects() -> void:
	RenderingServer.global_shader_parameter_set("see_through", Vector4.ZERO)
	if _focus and is_instance_valid(_focus_camera) and _focus_camera.attributes == _focus:
		_focus_camera.attributes = null
