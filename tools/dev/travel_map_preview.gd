extends Node
## The travel map screen alone, for its look (no server, no game):
##   godot --path . res://tools/dev/travel_map_preview.tscn -- <out_dir> [page id]
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://travel_map_preview"
	DirAccess.make_dir_recursive_absolute(out)
	get_window().size = Vector2i(1600, 900)
	var screen := TravelMapScreen.open(self, "hall", true)
	await get_tree().create_timer(2.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join("map.png"))
	if args.size() > 1:
		screen._select(args[1])
		await get_tree().create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join("page.png"))
	print("saved ", out)
	get_tree().quit()
