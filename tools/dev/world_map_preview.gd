extends Control
## Renders the world map's look over the baked Surface to a PNG, on the menu's
## graphite (style check, no game): -- <out.png> [distance] [pitch] [x] [z]
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://world_map.png"
	var dist := float(args[1]) if args.size() > 1 else 2600.0
	var pitch := float(args[2]) if args.size() > 2 else 0.95
	var focus := Vector2(float(args[3]), float(args[4])) if args.size() > 4 else Vector2.ZERO
	get_window().size = Vector2i(1600, 900)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back := ColorRect.new(); back.color = UIStyle.BG; back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(back)
	var map := SurfaceMap.get_map()
	var file := FileAccess.open(SurfaceMap.DIR + "map.bin.gz", FileAccess.READ)
	var px := file.get_buffer(file.get_length()).decompress(SurfaceMap.N * SurfaceMap.N * 3, FileAccess.COMPRESSION_GZIP)
	var colors := Image.create_from_data(SurfaceMap.N, SurfaceMap.N, false, Image.FORMAT_RGB8, px)
	var far := colors.duplicate() as Image
	far.resize(2048, 2048, Image.INTERPOLATE_BILINEAR)
	far.generate_mipmaps()
	var white := Image.create_empty(1, 1, false, Image.FORMAT_L8)
	white.fill(Color.WHITE)
	var wm := WorldMap3D.new()
	add_child(wm)  # its scene setup; filled by hand below
	wm.show()
	var view: SubViewport = wm._view
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var mat: ShaderMaterial = wm._material
	mat.set_shader_parameter("height_tex", ImageTexture.create_from_image(Image.create_from_data(SurfaceMap.N, SurfaceMap.N, false, Image.FORMAT_RG8, map.height)))
	mat.set_shader_parameter("packed_u16", true)
	mat.set_shader_parameter("map_tex", ImageTexture.create_from_image(colors))
	mat.set_shader_parameter("map_far", ImageTexture.create_from_image(far))
	mat.set_shader_parameter("explored_tex", ImageTexture.create_from_image(white))
	mat.set_shader_parameter("map_origin", Vector2(-2048, -2048))
	mat.set_shader_parameter("map_size", 4096.0)
	mat.set_shader_parameter("height_scale", WorldMap3D.HEIGHT_SCALE)
	mat.set_shader_parameter("sea_y", 8.0)
	mat.set_shader_parameter("ground_tex", ImageTexture.create_from_image(Image.create_from_data(SurfaceMap.N, SurfaceMap.N, false, Image.FORMAT_R8, map.ground)))
	mat.set_shader_parameter("has_ground", true)
	var mesh := PlaneMesh.new(); mesh.size = Vector2(4096, 4096); mesh.subdivide_width = 640; mesh.subdivide_depth = 640
	wm._terrain.mesh = mesh
	var plane := PlaneMesh.new(); plane.size = Vector2.ONE * 12288
	wm._sea.mesh = plane
	wm._sea.position.y = 8 * WorldMap3D.HEIGHT_SCALE - 0.6
	wm._sea_material.set_shader_parameter("land_half", 2048.0)
	wm._size = 4096.0
	wm._origin = Vector2(-2048, -2048)
	wm._target = Vector3(focus.x, map.ground_y(focus.x, focus.y) * WorldMap3D.HEIGHT_SCALE, focus.y)
	wm._yaw = 0.4
	wm._pitch = pitch
	wm._distance = dist
	wm._place_camera()
	wm._env.fog_density = 0.15 / (dist * 4.0)
	wm._sun.directional_shadow_max_distance = dist * 3.0 + 200.0
	# Towns: the baked houses as the map's buildings, and the Sanctum.
	var hs := WorldMap3D.HEIGHT_SCALE
	var ground := func(x: float, z: float) -> Vector3: return Vector3(x, maxf(map.ground_y(x, z), 8.0) * hs, z)
	wm._city.setup(ground, hs)
	var models := {}
	for st: Dictionary in map.data.settlements:
		for h: Dictionary in st.houses + st.props:
			wm._city.place_model({asset = h.asset, pos = Vector3(h.pos[0], h.pos[1], h.pos[2]), yaw = h.yaw, scale = h.scale}, models)
	wm._city.add_batches(models)
	wm._city.towns.append({name = "Hearthwick", center = Vector2(664, 600), radius = 88.0})
	var t: Dictionary = map.data.mother_tree.temple
	wm._city.sanctum(ground.call(float(t.at[0]), float(t.at[1])))
	wm._city.mother_tree(ground.call(0.0, 0.0))
	wm._target = Vector3(focus.x, ground.call(focus.x, focus.y).y, focus.y)
	wm._place_camera()
	# The round maps' shaders, to compile them (small, in a corner).
	for path: String in ["res://shaders/minimap.gdshader", "res://shaders/space_local_map.gdshader"]:
		var quad := ColorRect.new()
		quad.size = Vector2(120, 120)
		quad.position = Vector2(10 + 130 * get_child_count(), 10)
		var m := ShaderMaterial.new()
		m.shader = load(path)
		quad.material = m
		add_child(quad)
	var picture := wm.city_picture(wm._city.towns[0])
	for i in 20: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	(picture.texture as Texture2D).get_image().save_png(out.replace(".png", "_top.png"))
	print("saved ", out)
	get_tree().quit()
