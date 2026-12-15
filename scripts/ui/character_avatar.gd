class_name CharacterAvatar
extends SubViewportContainer
## A portrait of a class's character, face on: its real model in a little
## lit scene of its own. Used in the character picker, the class choice and
## the death record.

var full_body := false
var class_id := ""
var _viewport := SubViewport.new()
var _model: Node3D
var _camera := Camera3D.new()
var _live := false
var _gear: Dictionary = {}
var _gear_key := "unset"
static var _portrait_materials: Dictionary = {}
static var _cut_shaders: Dictionary = {}  # Shader -> has the see-through cut


## size_px: square size; live: keeps animating (breathing) instead of a still.
func _init(p_class_id := "archer", size_px := 56, live := false) -> void:
	stretch = true
	custom_minimum_size = Vector2(size_px, size_px)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_live = live
	# The picture is premultiplied: gear glows (GearFX) add light without alpha, so
	# they shine over whatever is behind the portrait instead of on a dark square.
	var composite := CanvasItemMaterial.new()
	composite.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	material = composite
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.size = Vector2i(size_px, size_px) * 2
	_viewport.msaa_3d = Viewport.MSAA_4X
	add_child(_viewport)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(deg_to_rad(-35.0), deg_to_rad(200.0), 0.0)
	light.light_energy = 1.2
	_viewport.add_child(light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.78, 0.95)
	env.environment.ambient_light_energy = 0.9
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	_viewport.add_child(env)
	_viewport.add_child(_camera)
	set_class(p_class_id)


func set_class(p_class_id: String) -> void:
	if p_class_id == class_id and _model != null:
		return
	class_id = p_class_id
	_gear_key = "unset"
	if _model:
		_model.queue_free()
	_model = PlayerClasses.make_model(class_id)
	_viewport.add_child(_model)
	set_gear(_gear)
	_sync_visibility()
	_frame_head.call_deferred(_model)


## Frames the head and shoulders (the body and head vertices above the
## shoulder pivots, so hats count but weapons do not), or the whole figure.
func _frame_head(model: Node3D) -> void:
	if not is_inside_tree():
		await tree_entered
	await get_tree().process_frame
	if model != _model or not is_instance_valid(model):
		return
	# Let the mantle fall into place before the picture is taken (a still
	# portrait never animates).
	if model is HeroModel:
		for i in 60: (model as HeroModel).animate(0.0, 1.0 / 60.0)
	# Portraits have their own camera and must ignore the world's dissolve window.
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var material := part.material_override as ShaderMaterial
		if material == null or not _has_cut(material.shader): continue
		var material_key := material.get_instance_id()
		if not _portrait_materials.has(material_key):
			var portrait_material := material.duplicate() as ShaderMaterial
			portrait_material.set_shader_parameter("see_through_cut", false)
			_portrait_materials[material_key] = portrait_material
			_portrait_materials[portrait_material.get_instance_id()] = portrait_material
		part.material_override = _portrait_materials[material_key]
	var body := model.find_child("Body", true, false) as Node3D
	var shoulder := model.find_child("ArmL", true, false) as Node3D
	if body == null or shoulder == null:
		return
	var points := PackedVector3Array()
	var cutoff := shoulder.global_position.y
	# Head and shoulders: the body and the head (its own part on the heroes),
	# not the weapon.
	var framed: Array = [model] if full_body else [body]
	var head := model.find_child("Head", true, false)
	if not full_body and head and not body.is_ancestor_of(head): framed.append(head)
	var meshes: Array = []
	for root: Node in framed: meshes.append_array(root.find_children("*", "MeshInstance3D", true, false))
	for node: Node in meshes:
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		for surface in mesh_node.mesh.get_surface_count():
			var arrays := mesh_node.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for vertex: Vector3 in vertices:
				var point := mesh_node.global_transform * vertex
				if full_body or point.y >= cutoff:
					points.append(point)
	if points.is_empty():
		return
	var bounds := AABB(points[0], Vector3.ZERO)
	for point: Vector3 in points:
		bounds = bounds.expand(point)
	var center := bounds.get_center()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = maxf(bounds.size.x, bounds.size.y) * (1.14 if full_body else 1.22) + 0.04
	_camera.look_at_from_position(center + Vector3(0, 0, -bounds.size.z - 3.0), center)
	_sync_visibility()


static func _has_cut(shader: Shader) -> bool:
	if shader == null: return false
	if not _cut_shaders.has(shader):
		_cut_shaders[shader] = shader.get_shader_uniform_list().any(func(u: Dictionary) -> bool: return u.name == "see_through_cut")
	return _cut_shaders[shader]


func _ready() -> void:
	visibility_changed.connect(_sync_visibility)
	resized.connect(_sync_visibility)
	_sync_visibility()

## Draws only while shown and laid out: a viewport rendered at a pixel or two
## (before layout, or squeezed) fails to make its screen buffers' mipmaps.
func _sync_visibility() -> void:
	if not is_inside_tree() or not is_visible_in_tree() or size.x < 8.0 or size.y < 8.0:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	else: _viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _live else SubViewport.UPDATE_ONCE

func _process(delta: float) -> void:
	if _live and is_visible_in_tree() and _model and _model.has_method("animate"):
		_model.animate(0.0, delta)


## Accepts live Items or serialized gear from character/death records.
func set_gear(gear: Dictionary) -> void:
	_gear = gear
	if _model == null: return
	var items := {}
	for slot: String in ["weapon", "armor"]:
		var value: Variant = gear.get(slot)
		if value is Item: items[slot] = value
		elif value is String: items[slot] = Items.make(value)
		elif value is Dictionary: items[slot] = Items.make(str(value.get("id", "")))
		else: items[slot] = PlayerClasses.gear_item(class_id, slot, 1) if gear.is_empty() else null
	var key := "%s|%s" % [items.weapon.id if items.weapon else "", items.armor.id if items.armor else ""]
	if key == _gear_key: return
	_gear_key = key
	_model.set_equipment(items.weapon, items.armor)
	_frame_head.call_deferred(_model)
