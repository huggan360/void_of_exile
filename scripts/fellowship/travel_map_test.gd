class_name TravelMapTest
extends Node
## --map-test=<dir> --map-role=lead|follow (online, two games on a real
## window): the leader invites the follower into a party, both walk into the
## Tavern's realm gate onto the travel map, the leader picks the Surface and
## asks to enter together, the follower says yes, and both must arrive in the
## same Surface. Stills of every step land in <dir>; "[map] PASS" or
## "[map] FAIL ..." ends the log.

var main: Node
var dir := ""
var role := "lead"
var partner := "p3"


func run(out: String, as_role: String, other: String) -> void:
	dir = out
	role = as_role
	partner = other
	DirAccess.make_dir_recursive_absolute(dir)
	await _wait(4.0)
	var social: SocialClient = main.social
	if role == "lead":
		for i in 24:
			if social.party.get("members", []).size() >= 2: break
			Net.client.send_action("chat", ["/invite " + partner])
			await get_tree().create_timer(5.0).timeout
		if not await _until(func() -> bool: return social.party.get("members", []).size() >= 2, 10.0):
			await _fail("no party")
			return
	else:
		for i in 24:
			if social.party.get("members", []).size() >= 2: break
			Net.client.send_action("chat", ["/accept"])
			await get_tree().create_timer(5.0).timeout
		if not await _until(func() -> bool: return social.party.get("members", []).size() >= 2, 10.0):
			await _fail("no party")
			return
	await _wait(3.0)
	await _snap(role + "_00_tavern")
	main._on_portal("realm_1")
	if not await _until(func() -> bool: return main.world is TravelMapWorld and not main._traveling, 60.0):
		await _fail("never reached the map")
		return
	await get_tree().create_timer(1.5).timeout
	print("[map] on the map: player visible %s, hud %s, mouse %d" % [main.player.visible, main.hud.visible, Input.mouse_mode])
	await _snap(role + "_01_map")
	var screen: TravelMapScreen = get_tree().get_first_node_in_group("travel_map_screen")
	if screen == null:
		await _fail("no map screen")
		return
	if role == "lead":
		screen._select("hall")
		await _snap("lead_02_page")
		if not await _until(func() -> bool: return not screen._fellows_here().is_empty(), 60.0):
			await _fail("the follower never came onto the map")
			return
		screen._select("realm_1")
		await _snap("lead_03_together")
		screen._social_action(["together", "realm_1"])
		await get_tree().create_timer(1.0).timeout
		await _snap("lead_04_vote")
	else:
		if not await _until(func() -> bool: return not social.map_vote.is_empty(), 60.0):
			await _fail("no vote came")
			return
		await get_tree().create_timer(1.0).timeout
		await _snap("follow_02_vote")
		screen._answer(true)
	if not await _until(func() -> bool: return main.world is IslandWorld and not main._traveling, 150.0):
		await _fail("never arrived on the Surface")
		return
	await get_tree().create_timer(2.0).timeout
	print("[map] arrived in %s, player visible %s" % [main.world.realm_id, main.player.visible])
	await _snap(role + "_05_arrived")
	print("[map] PASS")
	get_tree().quit(0)


func _fail(why: String) -> void:
	print("[map] FAIL ", why)
	await _snap(role + "_fail")
	get_tree().quit(1)


func _snap(name: String) -> void:
	await get_tree().create_timer(0.9).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name])
	print("[map] still ", name)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
	while main.get("_traveling"): await get_tree().process_frame


func _until(check: Callable, timeout: float) -> bool:
	var end := Time.get_ticks_msec() / 1000.0 + timeout
	while not check.call():
		if Time.get_ticks_msec() / 1000.0 > end: return false
		await get_tree().create_timer(0.25).timeout
	return true
