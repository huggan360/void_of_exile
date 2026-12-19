class_name ModerationTest
extends Node
## --moderation-test=<shots dir> (online, a local account service): says a
## chat line, waits for a gift from the developers and claims it, files a
## report on p3, then watches backpack slot 3 for a live edit from the admin
## panel. Prints [moderation] lines and saves stills of the two dialogs.
## Driven by ~/tmp/voidweb/moderation_test.sh.

var main: Node


func run(shots: String) -> void:
	var social: SocialClient = main.social
	var wait := func(seconds: float) -> void: await get_tree().create_timer(seconds).timeout
	var shot := func(file: String) -> void:
		if shots == "": return
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots.path_join(file))
	while main._traveling or main.player.frozen: await get_tree().process_frame
	await wait.call(2.0)
	print("[moderation] joined as %s, character %d" % [Account.username(), Net.client.character_id])
	Net.client.send_action("chat", ["hello from the moderation test"])

	# A gift waits for this account: the dialog opens by itself.
	var gift_ok := [false, ""]
	social.gift_done.connect(func(_id: int, ok: bool, text: String) -> void:
		gift_ok[0] = ok
		gift_ok[1] = text)
	for i in 40:
		if not get_tree().get_nodes_in_group("cursor_ui").filter(func(n: Node) -> bool: return n is GiftDialog).is_empty(): break
		await wait.call(0.5)
	var dialogs := get_tree().get_nodes_in_group("cursor_ui").filter(func(n: Node) -> bool: return n is GiftDialog)
	print("[moderation] gift dialog shown: %s" % (not dialogs.is_empty()))
	if not dialogs.is_empty():
		await wait.call(0.6)
		await shot.call("gift_dialog.png")
		var before: int = main.player.stats.backpack.count(null)
		dialogs[0]._on_claim()
		await wait.call(3.0)
		print("[moderation] gift claimed: %s %s (free slots %d -> %d)" % [gift_ok[0], gift_ok[1], before, main.player.stats.backpack.count(null)])

	# A report on p3.
	var report_ok := [false, ""]
	social.report_done.connect(func(ok: bool, text: String) -> void:
		report_ok[0] = ok
		report_ok[1] = text)
	social.send_chat("/report p3")
	await wait.call(1.0)
	var reports := get_tree().get_nodes_in_group("report_dialogs")
	print("[moderation] report dialog shown: %s" % (not reports.is_empty()))
	if not reports.is_empty():
		var r: ReportDialog = reports[0]
		r._category = "spam"
		r._reason.text = "Moderation test report"
		r._refresh()
		await wait.call(0.4)
		await shot.call("report_dialog.png")
		r._submit()
		await wait.call(3.0)
		print("[moderation] report sent: %s %s" % [report_ok[0], report_ok[1]])

	# The admin panel puts something in backpack slot 3 while we play.
	var seen := ""
	for i in 60:
		var item: Variant = main.player.stats.backpack[3] if main.player.stats.backpack.size() > 3 else null
		var now := (item as Item).id if item != null else "-"
		if now != seen:
			print("[moderation] backpack slot 3: %s" % now)
			seen = now
		await wait.call(0.5)
	print("[moderation] done")
