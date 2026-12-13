extends Control
## The Chronicler's book with sample progress, saved to --shots (art check):
## tales_shelf.png, tales_timeline.png, tales_page.png.
func _ready() -> void:
	theme = UIStyle.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var social := SocialClient.new()
	add_child(social)
	var book := CampaignBrowser.new(social)
	book._runs = {lily_thief = {status = "done", stars_best = 5}, frozen_whisper = {status = "done", stars_best = 3},
		sunken_court = {status = "active", step = 4, stars_best = 0, elapsed = 812.0}}
	add_child(book)
	var dir := "/tmp"
	for a in OS.get_cmdline_user_args(): if a.begins_with("--shots="): dir = a.substr(8)
	var shot := func(file: String) -> void:
		await get_tree().create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir + "/" + file)
	await shot.call("tales_shelf.png")
	book._open_pack("hidden_power")
	await shot.call("tales_timeline.png")
	book._select("sunken_court")
	await shot.call("tales_page.png")
	book._deselect()
	book.scroll_to_fraction(1.0)
	await shot.call("tales_end.png")
	book._go_back()
	await get_tree().create_timer(0.5).timeout
	book._open_pack("astral_frontier")
	await shot.call("tales_astral.png")
	get_tree().quit()
