class_name FellowshipTab
extends RefCounted
## The Social panel's Fellowship tab (SocialPanel builds its cards and
## buttons; this fills them): invites when you have none, otherwise the
## fellowship's banner, treasury and members with what your rank may do.

const RANK_TITLE := {leader = "LEADER", officer = "OFFICER", member = "MEMBER"}


static func build(panel: SocialPanel) -> void:
	if not FellowshipClient.member():
		_outsider(panel)
		return
	var view := FellowshipClient.view
	var tier := FellowshipClient.tier()
	panel._hint.text = "Your fellowship shares a house in Fellowship Valley. Travel there through any waygate."
	# Banner: the name, the house and the treasury.
	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", UIStyle.framed(16))
	panel._body.add_child(banner)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	banner.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	column.add_child(top)
	var title := UIStyle.heading("[%s]" % FellowshipClient.name(), 34, UIStyle.FELLOWSHIP)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(TierPips.new(tier))
	column.add_child(UIStyle.label("%s  /  Tier %d  /  %d member%s" % [FellowshipCatalog.tier(tier).get("name", "House"), tier,
			(view.get("members", []) as Array).size(), "" if (view.get("members", []) as Array).size() == 1 else "s"], 16, UIStyle.TEXT_DIM))
	var treasury := HBoxContainer.new()
	treasury.add_theme_constant_override("separation", 10)
	column.add_child(treasury)
	treasury.add_child(UIStyle.label("Treasury", 18, UIStyle.TEXT))
	treasury.add_child(DotsCounter.amount(int(view.get("treasury", 0)), 22))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	treasury.add_child(spacer)
	panel._action(treasury, "Deposit", func() -> void: DotsAmountDialog.ask(panel, "Deposit Dots",
			"Dots you put in the treasury belong to the fellowship.", Account.dots(),
			func(n: int) -> void: FellowshipClient.send("deposit", {dots = n})), panel._connected(), "", true)
	panel._action(treasury, "Withdraw", func() -> void: DotsAmountDialog.ask(panel, "Withdraw Dots",
			"Take Dots from the treasury to your own.", int(view.get("treasury", 0)),
			func(n: int) -> void: FellowshipClient.send("withdraw", {dots = n})), panel._connected() and FellowshipClient.can("bank_withdraw"),
			"Your rank can't withdraw from the treasury.")
	# Running projects at a glance.
	var projects := FellowshipClient.projects()
	if not projects.is_empty():
		panel._body.add_child(UIStyle.label("BUILDING", 16, UIStyle.FELLOWSHIP))
		for entry: Array in projects:
			panel._body.add_child(ProjectRow.new(str(entry[0]), entry[1]))
	# Members: leader first, then officers, online first.
	var members: Array = (view.get("members", []) as Array).duplicate()
	members.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := FellowshipCatalog.rank_value(str(a.get("rank", "")))
		var rb := FellowshipCatalog.rank_value(str(b.get("rank", "")))
		if ra != rb: return ra > rb
		if bool(a.get("online", false)) != bool(b.get("online", false)): return bool(a.get("online", false))
		return str(a.get("username", "")).naturalnocasecmp_to(str(b.get("username", ""))) < 0)
	panel._body.add_child(UIStyle.label("MEMBERS  /  %d OF %d" % [members.size(), int(FellowshipCatalog.rules().get("max_members", 20))], 16, UIStyle.FELLOWSHIP))
	var my_rank := FellowshipCatalog.rank_value(FellowshipClient.my_rank())
	var mine := int(FellowshipClient.me.get("account_id", 0))
	for m: Dictionary in members:
		var who := str(m.get("username", "?"))
		var rank := str(m.get("rank", "member"))
		var you := int(m.get("account_id", 0)) == mine
		var info := "%s  /  Gave %s Dots worth" % ["Online" if m.get("online", false) else "Offline", Dots.format(int(m.get("contributed", 0)))]
		var card := panel._card("%s  /  %s%s" % [who, RANK_TITLE.get(rank, rank.to_upper()), "  /  YOU" if you else ""], info, bool(m.get("online", false)))
		if you: continue
		var actions := panel._actions(card)
		var lower := FellowshipCatalog.rank_value(rank) < my_rank
		if FellowshipClient.can("ranks") and rank == "member":
			panel._action(actions, "Make officer", FellowshipClient.send.bind("set_rank", {username = who, rank = "officer"}), panel._connected())
		if FellowshipClient.can("ranks") and rank == "officer":
			panel._action(actions, "Make member", FellowshipClient.send.bind("set_rank", {username = who, rank = "member"}), panel._connected())
		if FellowshipClient.my_rank() == "leader":
			panel._action(actions, "Make leader", panel._confirm.bind("Pass leadership?", "Make %s the leader of [%s]? You become an officer." % [who, FellowshipClient.name()],
					FellowshipClient.send.bind("transfer", {username = who})), panel._connected())
		if FellowshipClient.can("kick") and lower:
			panel._action(actions, "Remove", panel._confirm.bind("Remove member?", "Remove %s from the fellowship? What they gave stays with the fellowship." % who,
					FellowshipClient.send.bind("kick", {username = who})), panel._connected(), "", false, true)
	var footer := panel._actions(panel._body)
	panel._action(footer, "Travel home", func() -> void:
		panel.close()
		TravelMapScreen.travel_to("fellowship_valley"), panel._connected(), "", true)
	var alone := members.size() <= 1
	if FellowshipClient.my_rank() == "leader" and alone:
		panel._action(footer, "Disband", panel._confirm.bind("Disband the fellowship?",
				"[%s] and its house will be gone for good. Chest contents go to your mail and the treasury back to you." % FellowshipClient.name(),
				FellowshipClient.send.bind("disband")), panel._connected(), "", false, true)
	else:
		panel._action(footer, "Leave", panel._confirm.bind("Leave the fellowship?",
				"Leave [%s]? What you gave stays with the fellowship. Your crafts in progress are sent to your Chambers." % FellowshipClient.name(),
				FellowshipClient.send.bind("leave")), panel._connected() and (FellowshipClient.my_rank() != "leader" or alone),
				"Make someone else leader first.", false, true)


static func _outsider(panel: SocialPanel) -> void:
	panel._hint.text = "Fellowships share a house, a treasury and their pets. A fellowship of one is fine."
	for invite: Dictionary in FellowshipClient.invites:
		var card := panel._card("[%s]" % str(invite.get("name", "?")), "%s invites you to join" % str(invite.get("sender", "Someone")), true)
		var actions := panel._actions(card)
		panel._action(actions, "Join", FellowshipClient.send.bind("respond", {fellowship_id = int(invite.get("fellowship_id", 0)), accept = true}), panel._connected(), "Join a server first.", true)
		panel._action(actions, "Decline", FellowshipClient.send.bind("respond", {fellowship_id = int(invite.get("fellowship_id", 0)), accept = false}), panel._connected())
	panel._empty("Found a fellowship", "Visit the Fellowship Registrar in the Fellowship Hall, beside the Grand Tavern. It costs %s Dots, and your first cottage in Fellowship Valley comes with it." % Dots.format(int(FellowshipCatalog.rules().get("creation_cost", 2500))))


## Five small diamonds: the house tier, red up to it.
class TierPips:
	extends Control
	var tier := 1
	func _init(p_tier: int) -> void:
		tier = p_tier
		custom_minimum_size = Vector2(5 * 18, 22)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		for i in FellowshipCatalog.max_tier():
			var c := Vector2(9 + i * 18, 11)
			var r := 6.5
			var points := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
			draw_colored_polygon(points, UIStyle.FELLOWSHIP if i < tier else Color(UIStyle.TEXT_DIM, 0.35))
