class_name FellowshipQA
extends Node
## --fellowship-test (online, a local stack like Desktop/Play Fellowship.sh with
## a short fellowship_time_scale): found a fellowship, go home to the valley,
## gather for tier 2 and claim it, build a refinery, refine a plank. Prints
## [fq] lines and quits 0 when all went through.

var main: Node
var _changed := 0
var _errors: Array[String] = []


func run() -> void:
	FellowshipClient.events.changed.connect(func() -> void: _changed += 1)
	FellowshipClient.events.failed.connect(func(op: String, text: String) -> void:
		_errors.append("%s: %s" % [op, text])
		print("[fq] refused ", op, ": ", text))
	await _wait(3.0)
	print("[fq] member=%s name=%s dots=%d" % [FellowshipClient.member(), FellowshipClient.name(), Account.dots()])
	if not FellowshipClient.member():
		FellowshipClient.send("create", {name = "QA %d" % (randi() % 900 + 100)})
		await _until(func() -> bool: return FellowshipClient.member(), 8.0)
		if not FellowshipClient.member(): return _quit(2, "create failed")
	print("[fq] fellowship [%s] tier %d" % [FellowshipClient.name(), FellowshipClient.tier()])
	await main.travel("fellowship_valley")
	await _wait(3.0)
	var houses: Dictionary = main.world.get("houses") if main.world.get("houses") != null else {}
	print("[fq] in %s, %d houses" % [main.world.realm_id, houses.size()])
	if houses.is_empty(): return _quit(3, "no house in the valley")
	if FellowshipClient.tier() < 2:
		for spec: Array in [["M_wood", 16], ["M_wood", 14], ["M_ore", 15], ["M_herb", 10]]:
			_give(spec[0], spec[1])
		await _wait(2.0)
		if not (FellowshipClient.data().get("tier_project") is Dictionary):
			FellowshipClient.send("start", {kind = "tier", target = 2})
			await _until(func() -> bool: return FellowshipClient.data().get("tier_project") is Dictionary, 5.0)
		FellowshipClient.send("fund", {project = "tier", dots = 6000, items = {M_wood = 30, M_ore = 15, M_herb = 10}})
		await _until(func() -> bool: return FellowshipClient.project_state(FellowshipClient.data().get("tier_project")) in ["building", "ready"], 6.0)
		print("[fq] tier project: %s" % FellowshipClient.project_state(FellowshipClient.data().get("tier_project")))
		await _until(func() -> bool: return FellowshipClient.project_state(FellowshipClient.data().get("tier_project")) == "ready", 60.0)
		FellowshipClient.send("claim", {project = "tier"})
		await _until(func() -> bool: return FellowshipClient.tier() >= 2, 6.0)
		print("[fq] tier now %d" % FellowshipClient.tier())
		if FellowshipClient.tier() < 2: return _quit(4, "tier claim failed")
	if str(FellowshipClient.data().get("slots", {}).get("i1", {}).get("c", "")) == "":
		_give("M_wood", 6)
		_give("M_ore", 4)
		await _wait(1.5)
		FellowshipClient.send("start", {kind = "build", target = "refinery", slot = "i1"})
		await _until(func() -> bool: return str(FellowshipClient.data().get("slots", {}).get("i1", {}).get("c", "")) == "refinery", 5.0)
		FellowshipClient.send("fund", {project = "i1", dots = 800, items = {M_wood = 6, M_ore = 4}})
		await _until(func() -> bool: return FellowshipClient.project_state(FellowshipServer.project_of(FellowshipClient.data(), "i1")) == "ready", 30.0)
		FellowshipClient.send("claim", {project = "i1"})
		await _until(func() -> bool: return FellowshipClient.facility_level("i1") >= 1, 6.0)
	print("[fq] refinery level %d" % FellowshipClient.facility_level("i1"))
	# Buying from the House screen: the piece takes a free spot, carries its
	# green "new" mark until used, and moves to another spot.
	var target := FellowshipCatalog.free_slot(FellowshipClient.data(), "armchair")
	if target != "":
		FellowshipClient.send("buy", {kind = "build", target = "armchair", slot = target, dots = 300, items = {}, from_treasury = false})
		await _until(func() -> bool: return int(FellowshipClient.data().get("slots", {}).get(target, {}).get("lvl", 0)) >= 1, 6.0)
		var entry: Dictionary = FellowshipClient.data().get("slots", {}).get(target, {})
		print("[fq] bought an armchair in %s: level %d, new mark %s" % [target, int(entry.get("lvl", 0)), entry.get("fresh", false)])
		if int(entry.get("lvl", 0)) < 1 or not entry.get("fresh", false): return _quit(9, "buy failed")
		FellowshipClient.send("seen", {slot = target})
		await _until(func() -> bool: return not FellowshipClient.data().get("slots", {}).get(target, {}).get("fresh", false), 5.0)
		var spot := FellowshipCatalog.free_slot(FellowshipClient.data(), "armchair")
		if spot != "":
			await _wait(0.5)
			FellowshipClient.send("move", {from_slot = target, to_slot = spot})
			await _until(func() -> bool: return str(FellowshipClient.data().get("slots", {}).get(spot, {}).get("c", "")) == "armchair", 5.0)
			print("[fq] armchair moved %s -> %s: %s" % [target, spot, str(FellowshipClient.data().get("slots", {}).get(spot, {}).get("c", "")) == "armchair"])
	_give("M_wood", 3)
	await _wait(1.5)
	FellowshipClient.send("craft", {slot = "i1", recipe = "plank"})
	await _until(func() -> bool: return not FellowshipClient.jobs_in("i1").is_empty(), 5.0)
	var jobs := FellowshipClient.jobs_in("i1")
	print("[fq] jobs in the refinery: %d" % jobs.size())
	if jobs.is_empty(): return _quit(5, "craft failed")
	await _wait(maxf(0.5, float(jobs[0].ends) - FellowshipClient.now()) + 1.0)
	FellowshipClient.send("collect", {job = int(jobs[0].id)})
	await _until(func() -> bool: return FellowshipServer.count_of(main.stats, "M_plank") > 0, 6.0)
	print("[fq] planks carried: %d" % FellowshipServer.count_of(main.stats, "M_plank"))
	if FellowshipServer.count_of(main.stats, "M_plank") <= 0: return _quit(6, "collect failed")
	# Storage: put the plank in the house's chest, leave, come back: still there.
	var chest := _chest()
	print("[fq] chest bag: %s" % [chest.get("label", "none")])
	if chest.is_empty(): return _quit(7, "no chest bag")
	await _walk_to(chest.pos)
	var held: int = main.stats.backpack.find_custom(func(i: Variant) -> bool: return i != null and i.id == "M_plank")
	GameServer.request_move(main.player.player_id, {kind = "pack", key = held}, {kind = "bag", key = 0, bag = int(chest.id)})
	await _wait(4.0)
	print("[fq] chest now: %s" % [GameServer.bag(int(chest.id)).items.map(func(i: Variant) -> String: return i.id if i else "-")])
	await main.travel("hall")
	await _wait(3.0)
	await main.travel("fellowship_valley")
	await _wait(4.0)
	chest = _chest()
	var kept: Array = chest.get("items", []).filter(func(i: Variant) -> bool: return i != null and i.id == "M_plank")
	print("[fq] after a trip the chest holds %d plank stack(s)" % kept.size())
	if kept.is_empty(): return _quit(8, "chest lost the plank")
	_quit(0, "all good")


func _chest() -> Dictionary:
	for b: Dictionary in GameServer.bags_in(main.world.realm_id, main.player.player_id):
		if b.type == "vault": return b
	return {}


func _walk_to(at: Vector3) -> void:
	var start: Vector3 = main.player.global_position
	var steps := maxi(30, ceili(start.distance_to(at) / 0.2))
	for k in steps:
		main.player.global_position = start.lerp(Vector3(at.x, at.y + 0.1, at.z), (k + 1.0) / steps)
		await get_tree().create_timer(0.05).timeout
	await _wait(1.0)


func _give(id: String, n: int) -> void:
	Net.client.send_action("chat", ["/give %s %s %d" % [Account.username(), id, n]])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
	while main.get("_traveling"): await get_tree().process_frame


func _until(check: Callable, timeout: float) -> void:
	var end := Time.get_ticks_msec() / 1000.0 + timeout
	while not check.call() and Time.get_ticks_msec() / 1000.0 < end:
		await get_tree().create_timer(0.25).timeout


func _quit(code: int, why: String) -> void:
	print("[fq] done (%d): %s  errors: %s" % [code, why, _errors])
	get_tree().quit(code)
