extends Node
## Gear magic review (GearFX, GearMotion, CharacterAvatar): portraits with fire
## and frost gear over the title art (gear_portraits.png: glows must sit on the
## art, no dark squares), then a wizard in fire gear and one with a frost wand
## running past (gear_run_<n>.png: flames lean back, a short curved wake).
## Saves to --shots.

func _pick(kind: String, element: int) -> Item:
	for item: Item in Items.all():
		if item.kind == kind and GearFX.special(item) and MagicOrb.element_of(item) == element: return item
	return null


func _ready() -> void:
	var dir := "/tmp"
	for a in OS.get_cmdline_user_args(): if a.begins_with("--shots="): dir = a.substr(8)
	var fire_wand := _pick("Wand", MagicOrb.Element.FIRE)
	var fire_robe := _pick("Robe", MagicOrb.Element.FIRE)
	var frost_wand := _pick("Wand", MagicOrb.Element.FROST)
	print("[gear] ", fire_wand.id if fire_wand else "-", " ", fire_robe.id if fire_robe else "-", " ", frost_wand.id if frost_wand else "-")
	# Portraits.
	var ui := Control.new()
	ui.theme = UIStyle.theme()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(ui)
	var art := TextureRect.new()
	art.texture = load("res://assets/ui/tactical/mother_tree_title.png")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(art)
	var row := HBoxContainer.new()
	row.position = Vector2(80, 120)
	ui.add_child(row)
	for gear: Array in [[fire_wand, fire_robe], [frost_wand, null]]:
		var avatar := CharacterAvatar.new("wizard", 380, true)
		avatar.full_body = true
		avatar.set_gear({weapon = gear[0], armor = gear[1]})
		row.add_child(avatar)
	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/gear_portraits.png")
	ui.queue_free()
	# Running.
	var world := Node3D.new()
	add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.09, 0.1, 0.12)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.62, 0.7)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 30, 0)
	world.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 20)
	floor_mesh.mesh = plane
	world.add_child(floor_mesh)
	var runners: Array[Node3D] = []
	for i in 2:
		var model := PlayerClasses.make_model("wizard")
		world.add_child(model)
		model.set_equipment(fire_wand if i == 0 else frost_wand, fire_robe if i == 0 else null)
		model.position = Vector3(-12 + i * 3.5, 0, -2.0 * i)
		model.rotation.y = PI * 0.5
		runners.append(model)
	var camera := Camera3D.new()
	world.add_child(camera)
	var shots := [1.2, 2.4, 3.2]
	var t := 0.0
	var shot := 0
	while shot < shots.size():
		var delta := get_process_delta_time()
		t += delta
		var speed := 6.0 if t < 2.6 else 0.0  # run, then stop
		for model in runners:
			model.position.x += speed * delta
			if model.has_method("animate"): model.animate(1.0 if speed > 0.0 else 0.0, delta)
		var mid := (runners[0].position + runners[1].position) * 0.5
		camera.look_at_from_position(mid + Vector3(-1.5, 2.4, 8.5), mid + Vector3(-1.5, 1.2, 0.0))
		if t >= shots[shot]:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(dir + "/gear_run_%d.png" % shot)
			shot += 1
		await get_tree().process_frame
	get_tree().quit()
