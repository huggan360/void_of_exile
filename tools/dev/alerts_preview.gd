extends Node
## Still of the developers' alert cards (GameAlerts) over a dark backdrop:
##   godot --path . res://tools/dev/alerts_preview.tscn -- --out=<png>


func _ready() -> void:
	var out := "user://alerts_preview.png"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	var bg := ColorRect.new()
	bg.color = Color(0.22, 0.3, 0.2)
	bg.size = Vector2(800, 600)
	add_child(bg)
	var alerts := GameAlerts.new()
	alerts.position = Vector2(400, 20)
	alerts.theme = UIStyle.theme()
	add_child(alerts)
	alerts.set_process(false)
	alerts.set("_alerts", [
		{id = 1, rev = 1, level = "critical", closable = false, title = "Servers restart at 20:00", body = "Finish your dungeon run before then. Back in about ten minutes."},
		{id = 2, rev = 1, level = "warning", closable = true, title = "Market closed for maintenance", body = "Listings are safe and come back tonight."},
		{id = 3, rev = 1, level = "info", closable = true, title = "Double XP weekend", body = "", link = "https://example.com"}])
	alerts.call("_show_cards")
	for i in 30: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()
