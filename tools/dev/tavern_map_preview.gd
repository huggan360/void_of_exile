extends Control
## Renders the world map's Tavern city view to a PNG (style check, no game):
## -- <out.png> [distance] [pitch] [yaw]
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://tavern_map.png"
	var dist := float(args[1]) if args.size() > 1 else 150.0
	var pitch := float(args[2]) if args.size() > 2 else 0.9
	var yaw := float(args[3]) if args.size() > 3 else 0.4
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back := ColorRect.new(); back.color = UIStyle.BG; back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(back)
	# The Tavern scene as plain nodes (its script off: no terrain, no people).
	var hall := (load("res://scenes/home/tavern.tscn") as PackedScene).instantiate()
	var terrain := HomeTerrain.from_scene(hall)
	hall.set_script(null)
	var holder := Node3D.new()
	holder.visible = false
	add_child(holder)
	holder.add_child(hall)
	var half := HomeTerrain.EXTENT
	var size := HomeTerrain.SIDE
	var colors := Image.create_empty(size, size, true, Image.FORMAT_RGB8)
	var heights := Image.create_empty(size, size, false, Image.FORMAT_RF)
	for z in size:
		for x in size:
			colors.set_pixel(x, z, terrain.map_color(x - half, z - half))
			heights.set_pixel(x, z, Color(terrain.stand_height(x - half, z - half), 0, 0))
	colors.generate_mipmaps()
	var white := Image.create_empty(1, 1, false, Image.FORMAT_L8)
	white.fill(Color.WHITE)
	var wm := WorldMap3D.new()
	add_child(wm)
	wm.show()
	wm._view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var mat: ShaderMaterial = wm._material
	var colors_tex := ImageTexture.create_from_image(colors)
	mat.set_shader_parameter("height_tex", ImageTexture.create_from_image(heights))
	mat.set_shader_parameter("map_tex", colors_tex)
	mat.set_shader_parameter("map_far", colors_tex)
	mat.set_shader_parameter("explored_tex", ImageTexture.create_from_image(white))
	mat.set_shader_parameter("map_origin", Vector2(-half, -half))
	mat.set_shader_parameter("map_size", float(size))
	mat.set_shader_parameter("height_scale", 1.0)
	mat.set_shader_parameter("crisp", true)
	mat.set_shader_parameter("sea_y", 8.6)
	var mesh := PlaneMesh.new(); mesh.size = Vector2(size, size); mesh.subdivide_width = size; mesh.subdivide_depth = size
	wm._terrain.mesh = mesh
	var plane := PlaneMesh.new(); plane.size = Vector2.ONE * size * 5.5
	wm._sea.mesh = plane
	wm._sea.position = Vector3(0, 8.6 - 0.6, 0)
	wm._sea_material.set_shader_parameter("land_center", Vector2.ZERO)
	wm._sea_material.set_shader_parameter("land_half", size * 0.5)
	wm._size = float(size)
	wm._origin = Vector2(-half, -half)
	wm._height_scale = 1.0
	var ground := func(x: float, z: float) -> Vector3: return Vector3(x, maxf(terrain.stand_height(floori(x), floori(z)), 8.6), z)
	wm._city.setup(ground, 1.0)
	for building in hall.get_node("Buildings").get_children(): wm._city.copy_models(building, hall)
	wm._city.copy_models(hall.get_node("Fountain"), hall)
	wm._target = ground.call(0.0, 30.0)
	wm._yaw = yaw
	wm._pitch = pitch
	wm._distance = dist
	wm._place_camera()
	wm._env.fog_density = 0.15 / (dist * 4.0)
	wm._sun.directional_shadow_max_distance = dist * 3.0 + 200.0
	var picture := wm.city_picture({name = "The Tavern", center = Vector2.ZERO, radius = 120.0})
	for i in 20: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	(picture.texture as Texture2D).get_image().save_png(out.replace(".png", "_top.png"))
	print("saved ", out)
	get_tree().quit()
