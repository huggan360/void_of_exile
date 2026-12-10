extends Node3D
## Renders real controls with an in-memory roster. Run with isolated XDG_DATA_HOME.
## -- --out=/path [--size=1280,720] [--scale=large]
var _output := "/tmp/void-tactical-ui"
var _headless := false

func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="): _output = argument.trim_prefix("--out=")
		if argument.begins_with("--size="):
			var parts := argument.trim_prefix("--size=").split(",")
			get_window().size = Vector2i(int(parts[0]),int(parts[1]))
		if argument.begins_with("--scale="): AppSettings.video.gui_scale = argument.trim_prefix("--scale=")
	_headless = DisplayServer.get_name() == "headless"
	DirAccess.make_dir_recursive_absolute(_output)
	GameServer.set_physics_process(false)
	Account.set_process(false)
	Account.profile.set_value("account","username","UI Preview")
	Account.profile.set_value("account","saved",{"UI Preview":"preview-only"})
	Account.data = {characters=[{"id":1,"class":"archer","level":18},{"id":2,"class":"wizard","level":12}],max_characters=4,progress=AccountLevels.progress(5200)}
	var menus := Menus.new()
	add_child(menus)
	menus.show_start()
	await _shot("01-title")
	var motion := InputEventMouseMotion.new()
	motion.position=menus._start_nav[1].get_global_transform_with_canvas()*(menus._start_nav[1].size*.5)
	get_viewport().push_input(motion)
	await _shot("01-title-hover")
	motion=InputEventMouseMotion.new()
	motion.position=Vector2(800,160)
	get_viewport().push_input(motion)
	motion=InputEventMouseMotion.new()
	motion.position=menus.account._button.get_global_transform_with_canvas()*(menus.account._button.size*.5)
	get_viewport().push_input(motion)
	await _shot("01-account-hover")
	menus.account._toggle()
	motion=InputEventMouseMotion.new()
	motion.position=Vector2(800,160)
	get_viewport().push_input(motion)
	await _shot("01-account-open")
	menus.account._toggle()
	motion=InputEventMouseMotion.new()
	motion.position=Vector2(800,160)
	get_viewport().push_input(motion)
	menus.show_options()
	for index in [0,1,2,3,4]:
		menus.options._select_tab(index)
		await _shot("02-options-"+["general","audio","video","graphics","controls"][index])
	menus.back_from_options()
	var dialog := NewCharacterDialog.new()
	menus.add_dialog(dialog)
	await _shot("03-new-character")
	dialog.queue_free()
	await get_tree().process_frame
	menus.hide_all()
	var layer := ResponsiveUILayer.new()
	add_child(layer)
	var root := layer.make_ui_root()
	var background := TextureRect.new()
	background.texture = preload("res://assets/ui/tactical/mother_tree_title.png")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	root.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stats := PlayerStats.new()
	stats.reset()
	var player := Player.new()
	player.player_id = GameServer.add_player(stats)
	player.stats = stats
	add_child(player)
	add_child(player.aim_marker)
	player.frozen = false
	player.input_locked = false
	player.set_physics_process(false)
	player.set_process(false)
	var hud := Hud.new(stats,player)
	add_child(hud)
	var social := SocialClient.new()
	add_child(social)
	hud.add_social(social,Callable())
	hud.set_process(false)
	hud.minimap.hide()
	hud._hp_bar.set_values(58,100)
	hud._mp_bar.set_values(72,100)
	hud._xp_ring.set_values(18,.62)
	await _shot("04-hud")
	motion=InputEventMouseMotion.new()
	motion.position=hud.picker._button.get_global_transform_with_canvas()*(hud.picker._button.size*.5)
	get_viewport().push_input(motion)
	await _shot("04-character-hover")
	# Preview the open state without calling the live account refresh path.
	hud.picker._fill_alive()
	hud.picker._drop.show()
	await _shot("04-character-open")
	hud.picker.close_drop()
	motion=InputEventMouseMotion.new()
	motion.position=Vector2(800,160)
	get_viewport().push_input(motion)
	Account.party_invites=[{id=31,username="Rook",accepted=false}]
	Account.friends_changed.emit()
	hud.toasts.position.y=134
	await _shot("party-invitation")
	Account.party_invites=[]
	Account.friends_changed.emit()
	hud.dossier.open(0)
	await _shot("05-character")
	hud.dossier.show_tab(1)
	await _shot("06-legacy-tree")
	hud.dossier.close()
	hud.shop.pinned = true
	hud.shop.open_for(null,"bowyer")
	await _shot("07-shop")
	hud.shop.close()
	var conversation := SceneDialog.new()
	conversation.social = social
	conversation.player = player
	conversation.my_id = 1
	conversation.scene = {kind="talk",driver=1,title="Gerald",pages=["Welcome back, [npc]Exile[/npc]. The Surface is changing. Rest here before your next journey."],page=0}
	conversation.focus_camera = false
	hud.add_dialog(conversation)
	conversation._next()
	await _shot("08-conversation")
	conversation.queue_free()
	hud.hide()
	var loader := InkLoadingScreen.new()
	root.add_child(loader)
	loader.set_destination("The Surface")
	loader.set_progress(.64)
	await _shot("09-loading")
	if hud.social_panel._search.get_parent() == null: hud.social_panel._search.free()
	for child in get_children(): child.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("[tactical] Real UI review complete: ",_output)
	get_tree().quit()

func _shot(filename: String) -> void:
	await get_tree().create_timer(.35).timeout
	for i in 3: await get_tree().process_frame
	if _headless: return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_output+"/"+filename+".png")
