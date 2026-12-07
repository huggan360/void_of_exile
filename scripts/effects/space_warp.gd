class_name SpaceWarp
extends MeshInstance3D
## Bent light with no colour of its own (shaders/space_warp.gdshader): a small
## black-hole lens that swirls the world behind it, or a shockwave ring of bent
## light racing outwards. Beams open on a lens, and blasts, explosions and spell
## rings push a shockwave through the air or along the floor. Only drawn where
## there is a screen to bend (no headless server, no "low" particles).

enum Shape { LENS, SHOCKWAVE }

const SHADER := preload("res://shaders/space_warp.gdshader")
const MAX_WAVES := 10  # shockwaves alive at once; more are skipped, never queued

static var _waves := 0

var material: ShaderMaterial


static func shows() -> bool:
	return not Net.is_server() and DisplayServer.get_name() != "headless" and SpellFX.quality() >= 1.0


## A swirling lens `size` metres across that turns to the camera. The caller
## adds and moves it; set_strength() fades it.
static func lens(size: float, bend := 0.3, swirl := 1.6) -> SpaceWarp:
	var warp := SpaceWarp.new()
	warp._build(Shape.LENS, size, true)
	warp.material.set_shader_parameter("bend", bend)
	warp.material.set_shader_parameter("swirl", swirl)
	return warp


## A shockwave from `pos` out to `radius` metres over `seconds`, then gone.
## flat: it runs along the floor (blasts on the ground) instead of facing the camera.
static func shockwave(parent: Node, pos: Vector3, radius: float, seconds := 0.45, flat := false, bend := 0.35) -> void:
	if not shows() or _waves >= MAX_WAVES or not is_instance_valid(parent) or not parent.is_inside_tree(): return
	var warp := SpaceWarp.new()
	# The ring stops at 0.85 of the half size, so the quad is a little wider than the wave.
	warp._build(Shape.SHOCKWAVE, radius * 2.0 / 0.85, not flat)
	warp.material.set_shader_parameter("bend", bend)
	parent.add_child(warp)
	warp.global_position = pos
	if flat: warp.global_basis = Basis()
	_waves += 1
	warp.tree_exited.connect(func() -> void: _waves -= 1)
	var m := warp.material
	var tween := warp.create_tween().set_parallel()
	tween.tween_method(func(v: float) -> void: m.set_shader_parameter("wave", v), 0.08, 0.85, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_method(func(v: float) -> void: m.set_shader_parameter("thickness", v), 0.06, 0.16, seconds)
	tween.tween_method(func(v: float) -> void: m.set_shader_parameter("intensity", v), 1.0, 0.0, seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.chain().tween_callback(warp.queue_free)


func set_strength(value: float) -> void:
	material.set_shader_parameter("intensity", clampf(value, 0.0, 1.0))
	visible = value > 0.01


func _build(shape: Shape, size: float, billboard: bool) -> void:
	material = ShaderMaterial.new()
	material.shader = SHADER
	material.render_priority = -100  # drawn before every other see-through thing
	material.set_shader_parameter("shape", shape)
	material.set_shader_parameter("billboard", billboard)
	if billboard:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * size
		mesh = quad
	else:
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * size
		mesh = plane
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Bounds that cover the turned quad from any side.
	custom_aabb = AABB(-Vector3.ONE * size * 0.5, Vector3.ONE * size)
