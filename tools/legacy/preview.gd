extends Node3D
## Deterministic UI review, no account writes. -- --tab=0|1|2 --shot=/absolute.png
var checks := 0
var failures := 0
var _hud: Hud
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("[legacy-ui] ", "PASS " if ok else "FAIL ", label)

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := {}
	for arg in OS.get_cmdline_user_args():
		var pair := arg.trim_prefix("--").split("=",true,1)
		args[pair[0]] = pair[1] if pair.size()>1 else ""
	Account.data = {account = {username = "Legacy Preview"}, progress = {level = 50, xp = 0, into = 0, needed = 10000}, rewards = []}
	var id := GameServer.join()
	var stats := GameServer.character(id)
	stats.level = 26
	stats.base_hp = 420
	stats.base_mp = 240
	stats.give([Items.make("G4_bow"), Items.make("elixir_hp"), Items.make("backpack")])
	var player := Player.new()
	player.player_id = id
	player.stats = stats
	add_child(player)
	player.frozen = false
	player.set_physics_process(false)
	_hud = Hud.new(stats, player)
	add_child(_hud)
	_hud.set_process(false)
	_hud.legacy_cooldowns.set_process(false)
	var selected: Array = []
	for tier in range(1,6): selected.append(str(LegacyDefs.branch_nodes("combat", tier)[0].id))
	for tier in range(1,4): selected.append(str(LegacyDefs.branch_nodes("void", tier)[0].id))
	Legacy.state = LegacyRules.initial(50)
	Legacy.state.selected = selected
	Legacy.state.spent = LegacyDefs.spent(selected)
	Legacy.state.available = 25-int(Legacy.state.spent)
	Legacy.state.active = "battle_focus"
	Legacy.state.cooldowns = {dash = Legacy.now()+8.0, battle_focus = Legacy.now()+50.0}
	Legacy.blessing = {id = "fleetfoot", window = 0}
	Legacy.offer = LegacyDefs.data().blessings[1].duplicate(true)
	Legacy.offer.merge({window = 0, ends = Legacy.now()+6420.0, now = Legacy.now()})
	stats.set_identity(selected, Legacy.blessing)
	Legacy.changed.emit()
	var world := GameWorld.new()
	world.realm_id = "legacy_preview"
	world.half_extent = 64
	add_child(world)
	GameServer.report_position(id, world.realm_id, Vector3.ZERO)
	_hud.set_world(world, FogOfWar.new())
	_hud.dossier.show()
	_hud.dossier.show_tab(int(args.get("tab", "0")))
	_hud.dossier.refresh()
	await get_tree().process_frame
	await get_tree().process_frame
	check(_hud.dossier._avatar.full_body and _hud.dossier._gear.size()==4, "character page uses full-body model and real four equipment slots")
	check(_hud.dossier._inventory._slots.size()==stats.backpack.size(), "character page uses live backpack capacity")
	var tree := _hud.dossier._pages[1] as LegacyPanel
	check(tree._cards.size()==15, "branch shows all fifteen illustrated choices")
	tree.inspect("combat_executioner")
	check(tree._purchase.disabled and not tree._purchase.visible, "locked parent remains inspectable without a purchase button")
	tree.inspect("combat_desperate_strength")
	check(tree._purchase.visible and not tree._purchase.disabled and tree._purchase_label.text == "Change choice" and not tree._cost.visible, "last-tier alternatives offer free changes")
	var changeable := 0
	for perk: Dictionary in LegacyDefs.branch_nodes("combat",5):
		tree.inspect(str(perk.id))
		if tree._purchase.visible and not tree._purchase.disabled: changeable += 1
	check(changeable == 2, "only the two unchosen alternatives at the latest tier offer a change")
	tree._cards.combat_battle_focus.pressed.emit()
	var inspected := tree._picked
	var equipped := str(Legacy.state.active)
	tree._cards.combat_executioner.mouse_entered.emit()
	check(tree._picked == inspected and str(Legacy.state.active) == equipped, "hover leaves the inspected perk and equipped ability unchanged")
	check(not tree._purchase.visible, "purchased perk has no buy button")
	tree._cards.combat_desperate_strength.pressed.emit()
	check(tree._picked == "combat_desperate_strength" and tree._cards.combat_desperate_strength.inspected and not tree._cards.combat_battle_focus.inspected, "click changes the selected artwork and purchase target together")
	check(tree._cards.combat_executioner.muted and not tree._cards.combat_sharpened_instinct.muted, "chosen path stays vibrant while purchased-tier alternatives are muted")
	_hud.dossier.show_tab(2)
	await get_tree().process_frame
	check(_hud.minimap.get_parent()==_hud.dossier._map_host and _hud.minimap.expanded, "map tab embeds the same round map")
	_hud.dossier.show_tab(0)
	check(_hud.minimap.get_parent()==_hud._ui_root and not _hud.minimap.expanded, "changing tabs restores the HUD minimap")
	_hud.legacy_cooldowns._process(0.0)
	check(_hud.legacy_cooldowns._cells.size()==2, "unlocked dash and equipped ability have separate cooldown cells")
	check(_hud.legacy_cooldowns._cells.dash.timer.text.ends_with("s"), "cooldown timer is visible")
	var dock := _hud.legacy_cooldowns.get_global_rect()
	var bars := _hud._bars.get_global_rect()
	check(not dock.intersects(bars) and dock.end.x < bars.position.x, "ability squares stay left of both resource bars")
	check(_hud.legacy_cooldowns._cells.dash.button.size.is_equal_approx(Vector2(48,48)), "ability buttons stay compact and square")
	check(_hud.legacy_cooldowns._cells.dash.ring.fraction > 0 and _hud.legacy_cooldowns._cells.dash.ring.fraction <= 1, "cooldown uses a circular fraction")
	stats.activate_legacy("battle_focus",Time.get_unix_time_from_system()+5.0)
	_hud.legacy_cooldowns._process(0.0)
	check(_hud.legacy_cooldowns._cells.battle_focus.ring.active, "active ability displays its red artwork overlay")

	check(_hud.dossier._badge.visible, "Blessed badge is shown for a blessed character")
	# Visual locking follows progression even if the player has no points.
	var saved := Legacy.state.duplicate(true)
	Legacy.state.selected = []
	Legacy.state.available = 0
	tree.refresh()
	check(not tree._cards.combat_sharpened_instinct.locked and tree._cards.combat_precision.locked, "first tier stays in colour without points; future tier is locked")
	Legacy.state.selected = ["combat_sharpened_instinct"]
	tree.refresh()
	check(not tree._cards.combat_precision.locked and tree._cards.combat_battle_focus.locked, "next tier stays in colour without points; only future tiers are grey")
	Legacy.state.available = 25
	tree.inspect("combat_precision")
	check(not tree._purchase.disabled and tree._purchase_label.text == "Unlock" and tree._cost.text == "1" and tree._cost_icon.visible, "purchase shows Unlock with yellow card icon and numeric cost")
	check(not tree._balance.text.contains("allocated") and tree._cards.combat_precision.tooltip_text == "Precision", "compact balance and names on hover")
	Legacy.state = saved
	if args.has("empty"):
		Legacy.state.selected = []
		Legacy.state.spent = 0
		Legacy.state.available = 25
		Legacy.state.active = ""
	if args.has("picker"):
		for branch in ["survival", "exploration"]:
			for tier in range(1,4): Legacy.state.selected.append(str(LegacyDefs.branch_nodes(branch,tier)[0].id))
		Legacy.state.spent = LegacyDefs.spent(Legacy.state.selected)
		Legacy.state.available = 25-int(Legacy.state.spent)
	Legacy.changed.emit()
	tree.refresh()
	check(tree._ability_buttons.size() == LegacyRules.unlocked_abilities(Legacy.state.selected).size(), "visual ability picker shows only unlocked abilities")
	_hud.dossier.show_tab(int(args.get("tab", "0")))
	if int(args.get("tab", "0")) == 1: tree.inspect("combat_sharpened_instinct" if args.has("empty") else "combat_battle_focus")
	# Overflow must stay inside the text viewport, with fixed footer geometry.
	_hud.dossier.show_tab(1)
	tree.inspect("combat_executioner" if args.has("empty") else "combat_desperate_strength")
	await get_tree().process_frame
	await get_tree().process_frame
	var buy_before := tree._purchase.get_global_rect()
	var dock_before := tree._ability_frame.get_global_rect()
	var description_before := tree._description.text
	tree._description.text = "Long description used to verify scrolling within the card. ".repeat(150)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var bar := tree._detail_scroll.get_v_scroll_bar()
	check(bar.max_value > bar.page and tree._purchase.get_global_rect().is_equal_approx(buy_before), "long details scroll without moving the visible purchase button")
	check(tree._ability_frame.get_global_rect().is_equal_approx(dock_before) and absf(dock_before.end.y-tree.get_global_rect().end.y)<1.0, "equipped ability stays docked to the bottom")
	tree._detail_scroll.scroll_vertical = 500
	await get_tree().process_frame
	check(tree._detail_scroll.scroll_vertical>0 and tree._purchase.visible and tree._purchase.get_global_rect().is_equal_approx(buy_before), "scrolling the text leaves the action fixed and visible")
	if not args.has("longtext"):
		tree._description.text = description_before
		tree._detail_scroll.scroll_vertical = 0
		tree.inspect("combat_sharpened_instinct" if args.has("empty") else "combat_battle_focus")
	_hud.dossier.show_tab(int(args.get("tab", "0")))
	if args.has("cooldowns"):
		_hud.dossier.hide()
		_hud.legacy_cooldowns._process(0.0)
	if args.has("blessing"):
		_hud.dossier.hide()
		_hud.blessing_panel.show()
		_hud.blessing_panel.refresh()
		check(_hud.blessing_panel._bad.get_child_count()==2 and _hud.blessing_panel._good.get_child_count()==3, "blessing trade-offs show every cost and benefit as visual stat rows")
		check(_hud.blessing_panel._claim.disabled and _hud.blessing_panel._remove.visible, "held current blessing can be removed but cannot be purchased twice")
		check(_hud.blessing_panel._timer.text.count(":")==2, "global blessing countdown is visible")
		_hud.blessing_panel.set_process(false)
	await get_tree().create_timer(.7).timeout
	if args.has("shot") and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(str(args.shot))
	print("[legacy-ui] %d checks, %d failures" % [checks,failures])
	_hud.dossier.close()
	_hud.queue_free()
	player.queue_free()
	world.queue_free()
	GameServer.remove_player(id)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit(1 if failures else 0)
