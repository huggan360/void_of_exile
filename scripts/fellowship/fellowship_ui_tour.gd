class_name FellowshipUITour
extends Node
## --ui-tour=<dir> (online, on a real window): stills of the fellowship and
## character screens as a player sees them in game, over the world, at the
## window's own GUI scale. For reviewing the look, not a test.

var main: Node
var dir := ""


func run(out: String) -> void:
	dir = out
	DirAccess.make_dir_recursive_absolute(dir)
	await _wait(4.0)
	await _snap("00_hud")
	var reg := RegistrarDialog.open(main)
	await _snap("03_registrar")
	reg.show_page("about")
	await _snap("03_registrar_about")
	reg.queue_free()
	await _wait(0.5)
	if not FellowshipClient.member():
		FellowshipClient.send("create", {name = "Tour %d" % (randi() % 900 + 100)})
		await _until(func() -> bool: return FellowshipClient.member(), 8.0)
	var hud: Hud = main.hud
	for i in 4:
		if i >= hud.dossier._tabs.size(): break
		hud.dossier.open(i)
		await _snap("01_character_%d" % i)
	hud.dossier.close()
	for t: String in ["party", "fellowship"]:
		hud.social_panel.show_tab(t)
		await _snap("02_social_" + t)
	hud.social_panel.close()
	var ms := MarketScreen.open(main, main.stats, null)
	await _snap("04_market")
	ms.queue_free()
	await main.travel("fellowship_valley")
	await _wait(4.0)
	await _snap("05_valley")
	var hs := HouseScreen.open(main, main.stats, null)
	for p: String in ["home", "shop", "upgrades", "planner"]:
		hs.show_page(p)
		await _snap("06_house_" + p)
	hs.queue_free()
	await _wait(0.5)
	var fp := FacilityPanel.open(main, main.stats, "i1", null)
	await _snap("07_facility")
	fp.queue_free()
	print("[tour] done")
	get_tree().quit(0)


func _snap(name: String) -> void:
	await get_tree().create_timer(0.9).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name])
	print("[tour] ", name)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
	while main.get("_traveling"): await get_tree().process_frame


func _until(check: Callable, timeout: float) -> void:
	var end := Time.get_ticks_msec() / 1000.0 + timeout
	while not check.call() and Time.get_ticks_msec() / 1000.0 < end:
		await get_tree().create_timer(0.25).timeout
