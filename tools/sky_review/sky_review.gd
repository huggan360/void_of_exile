extends Node3D
## Stills of the Surface sky (Atmosphere + world_sky.gdshader) from a standing
## eye looking a little up, at a few times of day and compass bearings.
##   godot --path . res://tools/sky_review/sky_review.tscn -- --shots=<dir> [--times=0.5,0.75,0.0] [--yaws=0,90,180,270] [--pitch=18]

func _ready() -> void:
	var dir := ""
	var times := [0.5, 0.74, 0.0]
	var yaws := [0.0, 90.0, 180.0, 270.0]
	var pitch := 18.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="): dir = arg.trim_prefix("--shots=")
		elif arg.begins_with("--times="): times = Array(arg.trim_prefix("--times=").split(",")).map(func(v: String) -> float: return float(v))
		elif arg.begins_with("--yaws="): yaws = Array(arg.trim_prefix("--yaws=").split(",")).map(func(v: String) -> float: return float(v))
		elif arg.begins_with("--pitch="): pitch = float(arg.trim_prefix("--pitch="))
	DirAccess.make_dir_recursive_absolute(dir)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4000, 4000)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.5, 0.25)
	ground.material_override = mat
	add_child(ground)
	var atmosphere := Atmosphere.new()
	add_child(atmosphere)
	atmosphere.day_cycle = true
	var biome := Biomes.get_biome(0)
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 4000.0
	add_child(cam)
	cam.position = Vector3(0, 2.0, 0)
	for t in times:
		DayNight.forced = float(t)
		atmosphere.snap_to(biome)
		for yaw in yaws:
			cam.rotation_degrees = Vector3(pitch, float(yaw), 0)
			for i in 12: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/t%03d_y%03d.png" % [dir, int(float(t) * 100), int(yaw)])
	get_tree().quit()
