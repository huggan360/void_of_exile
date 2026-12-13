extends Node3D
## Rounded voxel edges (shaders/include/voxel_bevel.gdshaderinc): the same
## Surface blocks meshed by SurfaceBlocks.mesher(), bevel off on the left and
## on on the right. Saves voxel_bevel.png (and a close-up) to --shots.

func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_SKY
	env.environment.sky = Sky.new()
	env.environment.sky.sky_material = ProceduralSkyMaterial.new()
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var mesh := _mesh()
	for side in 2:
		var shape := MeshInstance3D.new()
		shape.mesh = mesh
		shape.scale = Vector3.ONE * 0.25
		shape.position = Vector3(-7.0 + side * 7.0, 0, 0)
		var material := SurfaceBlocks.material().duplicate() as ShaderMaterial
		if side == 0: material.set_shader_parameter("bevel_radius", 0.0)
		elif OS.get_cmdline_user_args().has("--big"): material.set_shader_parameter("bevel_radius", 0.5)
		shape.material_override = material
		add_child(shape)
	var camera := Camera3D.new()
	add_child(camera)
	camera.look_at_from_position(Vector3(0, 6.5, 9.5), Vector3(0, 1.2, 1.5))
	var dir := "/tmp"
	for a in OS.get_cmdline_user_args(): if a.begins_with("--shots="): dir = a.substr(8)
	for i in 30: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/voxel_bevel.png")
	for side in 2:
		var x := -7.0 + side * 7.0
		camera.look_at_from_position(Vector3(x + 3.6, 2.4, 3.2), Vector3(x + 2.2, 1.5, 1.2))
		for i in 10: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir + "/voxel_bevel_close_%s.png" % ["off", "on"][side])
	get_tree().quit()


## Ground, a stair, a pillar, a ledge and loose blocks in grass, stone and planks.
func _mesh() -> Mesh:
	var buffer := VoxelBuffer.new()
	buffer.set_channel_depth(VoxelBuffer.CHANNEL_TYPE, VoxelBuffer.DEPTH_16_BIT)
	buffer.create(26, 14, 26)
	for x in range(1, 25):
		for z in range(1, 25):
			buffer.set_voxel(SurfaceBlocks.GRASS, x, 1, z)
	for step in 5:
		for x in range(3 + step * 2, 13):
			for z in range(3, 9):
				buffer.set_voxel(SurfaceBlocks.STRATA_GREY, x, 2 + step, z)
	for y in range(2, 11):
		for x in range(16, 19):
			for z in range(4, 7):
				buffer.set_voxel(SurfaceBlocks.COBBLE, x, y, z)
	for x in range(4, 22):
		for z in range(14, 17):
			buffer.set_voxel(SurfaceBlocks.PLANKS, x, 2, z)
	for p: Vector3i in [Vector3i(8, 2, 20), Vector3i(12, 2, 21), Vector3i(12, 3, 21), Vector3i(18, 2, 20), Vector3i(19, 2, 20), Vector3i(19, 3, 20)]:
		buffer.set_voxel(SurfaceBlocks.MOSS_ROCK, p.x, p.y, p.z)
	return SurfaceBlocks.mesher().build_mesh(buffer, [SurfaceBlocks.material()])
