extends Node3D
## The fellowship house models alone, lit like the valley by day, from four
## sides (no server, no game), for checking how they are built:
##   godot --path . res://tools/dev/house_model_preview.tscn -- <out_dir> [tiers e.g. 1,2,3]
## Optional --props=chest,vault,... renders construction props instead.
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://house_preview"
	var tiers := (args[1] if args.size() > 1 and not args[1].begins_with("--") else "1,2,3,4,5").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	get_window().size = Vector2i(1280, 720)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("9fc3dc")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c9d8e8")
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("6f9a4a")
	ground.material_override = gm
	ground.position.y = -0.01
	add_child(ground)
	var camera := Camera3D.new()
	camera.fov = 45
	add_child(camera)
	for tier_text in tiers:
		var tier := int(tier_text)
		var house := _house(tier)
		add_child(house)
		var lay := FellowshipHouse.layout(tier)
		var fp: Array = lay.get("footprint", [-13, -8, -3, 2])
		var centre := Vector3((float(fp[0]) + float(fp[2])) * 0.5, 2.5 + tier * 0.5, (float(fp[1]) + float(fp[3])) * 0.5)
		var reach := maxf(float(fp[2]) - float(fp[0]), float(fp[3]) - float(fp[1])) * 1.25 + 6.0
		var views := {front = Vector3(0.45, 0.35, 1), back = Vector3(-0.5, 0.4, -1), left = Vector3(-1, 0.3, 0.35), right = Vector3(1, 0.25, 0.2), eave = Vector3(0.9, -0.05, 0.6)}
		for name: String in views:
			var dir: Vector3 = (views[name] as Vector3).normalized()
			var dist := reach * (0.42 if name == "eave" else 1.0)
			camera.global_position = centre + dir * dist + (Vector3(0, -1.5, 0) if name == "eave" else Vector3.ZERO)
			camera.look_at(centre, Vector3.UP)
			for i in 4: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("t%d_%s.png" % [tier, name]))
		house.queue_free()
		await get_tree().process_frame
	print("saved ", out)
	get_tree().quit()


func _house(tier: int) -> Node3D:
	var root := Node3D.new()
	var folder := FellowshipHouse.ART + "house_t%d/" % tier
	var rig: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "rig.json"))
	var unit := float(rig.get("voxel_size", 0.125))
	for part: String in rig.get("parts", {}):
		var path := folder + part + ".vox"
		if not FileAccess.file_exists(path) and not ResourceLoader.exists(path): continue
		var frame: Array = rig.parts[part].get("frame_min", rig.frame_min)
		var mesh := MeshInstance3D.new()
		mesh.mesh = VoxModel.load_mesh(path)
		mesh.position = Vector3(frame[0], frame[1], frame[2]) * unit
		mesh.scale = Vector3.ONE * unit
		mesh.material_override = FellowshipHouse._glass() if part.begins_with("windows_glow") else VoxModel.material()
		var key := str(FellowshipHouse.TINTS.get(part.trim_suffix("_upper"), ""))
		if key != "": mesh.set_instance_shader_parameter("tint", FellowshipCatalog.cosmetic_color({cosmetics = {}}, key))
		root.add_child(mesh)
	return root
