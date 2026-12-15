extends Control
## Every class's portrait (CharacterAvatar) as the game shows them: the
## picker's face (64, still), the lobby's full body (220, live) and the class
## choice's bust (120, live) in a graded armour.
##
##     godot --path . res://tools/character_preview/portraits.tscn [-- --shot=FILE]
## --shot saves a picture after two seconds and quits.

const IDS := ["archer", "wizard", "priest", "alchemist", "merrow"]
const ARMOURS := {"archer": "A_cloak_starparade", "wizard": "A_robe_impossiblemorning",
		"priest": "A_robe_impossiblemorning", "alchemist": "A_cloak_starparade", "merrow": "A_cloak_starparade"}


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.13, 0.16)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var grid := GridContainer.new()
	grid.columns = IDS.size()
	grid.position = Vector2(10, 10)
	add_child(grid)
	for id: String in IDS: grid.add_child(CharacterAvatar.new(id, 64))
	for id: String in IDS:
		var body := CharacterAvatar.new(id, 220, true)
		body.full_body = true
		grid.add_child(body)
	for id: String in IDS:
		var bust := CharacterAvatar.new(id, 120, true)
		grid.add_child(bust)
		bust.set_gear({"weapon": PlayerClasses.gear_item(id, "weapon", 1), "armor": ARMOURS[id]})
	var shot := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="): shot = arg.substr(7)
	if shot != "":
		await get_tree().create_timer(2.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot)
		get_tree().quit()
