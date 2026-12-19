class_name FellowshipView
extends VBoxContainer
## Your fellowship at a glance, in fellowship red: its level and score, the
## house, the treasury, and every member as a card with their character, rank
## and when they were last seen. The character menu's Fellowship tab and the
## Fellowship Registrar's screen both show it. Outside a fellowship it shows
## your invitations and where to found one. Rebuilds wait for the next frame
## (never inside a button's own signal).

## Where confirmation dialogs go (a full-screen control).
var dialog_host: Control
## Also show the "found one at the Registrar" note when not in a fellowship.
var registrar_hint := true
## Outside a fellowship: only the invitations (the Registrar's own page).
var invites_only := false
var _dirty := true
var _avatars := {}  # "account:class" -> CharacterAvatar, kept across rebuilds
var _invite_field: LineEdit
var _status := UIStyle.label("", 16, UIStyle.TEXT_DIM)
var _managing := ""  # the member whose rank actions are open
var _last_signature := ""
var _request := FellowshipRequest.new()


func _ready() -> void:
	add_theme_constant_override("separation", 22)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_request)
	_request.finished.connect(refresh)
	FellowshipClient.events.changed.connect(refresh)
	FellowshipClient.events.failed.connect(func(_op: String, text: String) -> void: _say(text, UIStyle.BAD))
	visibility_changed.connect(refresh)


func refresh() -> void:
	_dirty = true


func _process(_delta: float) -> void:
	if _dirty and is_visible_in_tree():
		_dirty = false
		var sig := _signature()
		if sig != _last_signature:
			_last_signature = sig
			_rebuild()
			_request.hold_buttons(self)


func _signature() -> String:
	var view := FellowshipClient.view
	var members: Array = []
	for member: Dictionary in view.get("members", []):
		# Online members' last_seen moves on every save, but their label is
		# still just "Online". Compare only what the cards actually show.
		members.append([member.get("account_id"), member.get("username"), member.get("rank"),
				member.get("class"), member.get("level"), member.get("online"),
				FellowshipUI.ago(float(member.get("last_seen", 0))) if not member.get("online", false) else ""])
	return JSON.stringify([view.get("id"), view.get("name"), view.get("treasury"), members,
			view.get("permissions"), FellowshipClient.me, FellowshipClient.tier(), FellowshipCatalog.score(view),
			view.get("data", {}).get("slots", {}), view.get("data", {}).get("research", {}),
			FellowshipClient.invites, FellowshipClient.fellows_here(), _managing, registrar_hint, invites_only, Net.is_client()])


func _rebuild() -> void:
	var keep_text := _invite_field.text if is_instance_valid(_invite_field) else ""
	var editing := is_instance_valid(_invite_field) and _invite_field.has_focus()
	var caret := _invite_field.caret_column if editing else 0
	_invite_field = null
	var scroll: Node = get_parent()
	while scroll and not scroll is ScrollContainer: scroll = scroll.get_parent()
	var keep_scroll := (scroll as ScrollContainer).scroll_vertical if scroll else 0
	custom_minimum_size.y = size.y
	for a: Node in _avatars.values():
		if a.get_parent(): a.get_parent().remove_child(a)
	for c in get_children():
		if c == _status or c == _request: continue
		remove_child(c)
		c.queue_free()
	if _status.get_parent() == self: remove_child(_status)
	if FellowshipClient.member(): _member_view()
	else: _outsider_view()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	if is_instance_valid(_invite_field): _invite_field.text = keep_text
	if editing and is_instance_valid(_invite_field):
		_invite_field.grab_focus()
		_invite_field.caret_column = caret
	_restore_scroll.call_deferred(scroll, keep_scroll)


func _restore_scroll(scroll: Node, position: int) -> void:
	custom_minimum_size.y = 0.0
	if is_instance_valid(scroll): (scroll as ScrollContainer).scroll_vertical = position


func _send(op: String, args := {}) -> void:
	if _request.send(op, args): _request.hold_buttons(self)


func _say(text: String, color := UIStyle.TEXT_DIM) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", color)


# --- A member's view ---------------------------------------------------------------------------

func _member_view() -> void:
	var view := FellowshipClient.view
	var members: Array = (view.get("members", []) as Array).duplicate()
	var tier := FellowshipClient.tier()
	var points := FellowshipCatalog.score(view)
	var lvl := FellowshipCatalog.fellowship_level(points)
	# The banner: level badge, name, house, and the main actions.
	var banner := PanelContainer.new()
	var box := UIStyle.flat(Color(UIStyle.FELLOWSHIP_DEEP, 0.32), Color(UIStyle.FELLOWSHIP, 0.55), 10, 22)
	box.border_width_left = 6
	banner.add_theme_stylebox_override("panel", box)
	add_child(banner)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	banner.add_child(row)
	var start := FellowshipCatalog.level_start(lvl)
	var next := FellowshipCatalog.level_start(lvl + 1)
	row.add_child(LevelBadge.new(lvl, float(points - start) / maxf(1.0, next - start)))
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 2)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(names)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 14)
	names.add_child(name_row)
	name_row.add_child(UIStyle.heading("[%s]" % FellowshipClient.name(), 52, UIStyle.TEXT))
	name_row.add_child(_rank_tag(FellowshipClient.my_rank()))
	var house := HBoxContainer.new()
	house.add_theme_constant_override("separation", 12)
	names.add_child(house)
	house.add_child(UIStyle.label(str(FellowshipCatalog.tier(tier).get("name", "House")), 18, UIStyle.TEXT))
	house.add_child(FellowshipTab.TierPips.new(tier))
	names.add_child(UIStyle.label("%s points to level %d" % [_num(next - points), lvl + 1], 16, UIStyle.TEXT_DIM))
	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(actions)
	var here := FellowshipClient.fellows_here()
	actions.add_child(_button("Travel home", func() -> void:
		var menu := _menu()
		if menu and menu.has_method("close"): menu.close()
		TravelMapScreen.travel_to("fellowship_valley"), true, Net.is_client(), "Join a server first."))
	actions.add_child(_button("Invite fellows to party", _invite_party.bind(here), false,
			Net.is_client() and not here.is_empty(), "No other fellows on this server."))
	# The numbers.
	var tiles := HFlowContainer.new()
	tiles.add_theme_constant_override("h_separation", 14)
	tiles.add_theme_constant_override("v_separation", 14)
	add_child(tiles)
	var online := members.filter(func(m: Dictionary) -> bool: return m.get("online", false)).size()
	var built := 0
	for slot_id: String in FellowshipClient.data().get("slots", {}):
		if int((FellowshipClient.data().slots[slot_id] as Dictionary).get("lvl", 0)) > 0: built += 1
	var studied := 0
	for r: String in FellowshipClient.data().get("research", {}): studied += int(FellowshipClient.data().research[r])
	tiles.add_child(_tile("SCORE", _num(points)))
	tiles.add_child(_tile("MEMBERS", "%d / %d" % [members.size(), int(FellowshipCatalog.rules().get("max_members", 20))], "%d online" % online))
	tiles.add_child(_tile("TREASURY", "", "", DotsCounter.amount(int(view.get("treasury", 0)), 30)))
	tiles.add_child(_tile("BUILDINGS", str(built)))
	tiles.add_child(_tile("RESEARCH", str(studied)))
	# Members: leader first, then officers, online first.
	members.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := FellowshipCatalog.rank_value(str(a.get("rank", "")))
		var rb := FellowshipCatalog.rank_value(str(b.get("rank", "")))
		if ra != rb: return ra > rb
		if bool(a.get("online", false)) != bool(b.get("online", false)): return bool(a.get("online", false))
		return str(a.get("username", "")).naturalnocasecmp_to(str(b.get("username", ""))) < 0)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	add_child(head)
	var bar := ColorRect.new()
	bar.color = UIStyle.FELLOWSHIP
	bar.custom_minimum_size = Vector2(16, 3)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(bar)
	var title := UIStyle.heading("MEMBERS", 26, UIStyle.FELLOWSHIP)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	if FellowshipClient.can("invite"):
		_invite_field = LineEdit.new()
		_invite_field.placeholder_text = "Invite by exact name"
		_invite_field.custom_minimum_size = Vector2(280, 40)
		_invite_field.max_length = 24
		_invite_field.text_submitted.connect(func(_t: String) -> void: _invite_member())
		FellowshipUI.bind_typing(_invite_field)
		head.add_child(_invite_field)
		head.add_child(_button("Invite", _invite_member, true, Net.is_client(), "Join a server first."))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 14)
	flow.add_theme_constant_override("v_separation", 14)
	add_child(flow)
	var used := {}
	for m: Dictionary in members: flow.add_child(_member_card(m, used))
	for key: String in _avatars.keys():
		if not used.has(key):
			(_avatars[key] as Node).queue_free()
			_avatars.erase(key)
	# Leave / disband.
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	add_child(foot)
	var alone := members.size() <= 1
	if FellowshipClient.my_rank() == "leader" and alone:
		foot.add_child(_danger("Disband", _confirm.bind("Disband the fellowship?",
				"[%s] and its house will be gone for good. Chest contents go to your mail and the treasury back to you." % FellowshipClient.name(),
				_send.bind("disband"))))
	else:
		var leave := _danger("Leave the fellowship", _confirm.bind("Leave the fellowship?",
				"Leave [%s]? Your crafts in progress are sent to your Chambers." % FellowshipClient.name(),
				_send.bind("leave")))
		leave.disabled = not Net.is_client() or (FellowshipClient.my_rank() == "leader" and not alone)
		if leave.disabled: leave.tooltip_text = "Make someone else leader first." if Net.is_client() else "Join a server first."
		foot.add_child(leave)


func _member_card(m: Dictionary, used: Dictionary) -> Control:
	var who := str(m.get("username", "?"))
	var rank := str(m.get("rank", "member"))
	var you := int(m.get("account_id", 0)) == int(FellowshipClient.me.get("account_id", 0))
	var online := bool(m.get("online", false))
	var panel := PanelContainer.new()
	var box := UIStyle.flat(Color(UIStyle.CONTROL_SURFACE), Color.TRANSPARENT, 8, 16)
	if online:
		box.border_width_left = 4
		box.border_color = UIStyle.FELLOWSHIP
	panel.add_theme_stylebox_override("panel", box)
	panel.custom_minimum_size = Vector2(360, 0)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	column.add_child(top)
	var class_id := str(m.get("class", ""))
	if class_id == "" or class_id == "<null>": class_id = "archer"
	var key := "%d:%s" % [int(m.get("account_id", 0)), class_id]
	if not _avatars.has(key): _avatars[key] = CharacterAvatar.new(class_id, 76)
	used[key] = true
	var avatar: CharacterAvatar = _avatars[key]
	avatar.modulate = Color.WHITE if online else Color(1, 1, 1, 0.55)
	top.add_child(avatar)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 2)
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(lines)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	lines.add_child(name_row)
	var name_label := UIStyle.heading(who, 26, SocialClient.SELF_COLOR if you else UIStyle.FELLOWSHIP)
	name_label.clip_text = true
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(name_label)
	name_row.add_child(_rank_tag(rank))
	var info := HBoxContainer.new()
	info.add_theme_constant_override("separation", 10)
	lines.add_child(info)
	info.add_child(UIStyle.label(PlayerClasses.display_name(class_id), 17, UIStyle.TEXT))
	var level := int(m.get("level", 0))
	if level > 0: info.add_child(_level_chip(level))
	var status := HBoxContainer.new()
	status.add_theme_constant_override("separation", 8)
	lines.add_child(status)
	var dot := ColorRect.new()
	dot.custom_minimum_size = Vector2(9, 9)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.color = Color("7ee08a") if online else Color(UIStyle.TEXT_DIM, 0.45)
	status.add_child(dot)
	var seen := "Online" if online else ("Seen " + FellowshipUI.ago(float(m.get("last_seen", 0.0)))) if float(m.get("last_seen", 0.0)) > 0.0 else "Offline"
	status.add_child(UIStyle.label(seen, 15, UIStyle.TEXT if online else UIStyle.TEXT_DIM))
	if you: return panel
	# What my rank may do to theirs, behind Manage.
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 6)
	actions.add_theme_constant_override("v_separation", 6)
	var lower := FellowshipCatalog.rank_value(rank) < FellowshipCatalog.rank_value(FellowshipClient.my_rank())
	if FellowshipClient.can("ranks") and rank == "member":
		actions.add_child(_small("Make officer", _send.bind("set_rank", {username = who, rank = "officer"})))
	if FellowshipClient.can("ranks") and rank == "officer":
		actions.add_child(_small("Make member", _send.bind("set_rank", {username = who, rank = "member"})))
	if FellowshipClient.my_rank() == "leader":
		actions.add_child(_small("Make leader", _confirm.bind("Pass leadership?", "Make %s the leader of [%s]? You become an officer." % [who, FellowshipClient.name()],
				_send.bind("transfer", {username = who}))))
	if FellowshipClient.can("kick") and lower:
		actions.add_child(_small("Remove", _confirm.bind("Remove member?", "Remove %s from the fellowship?" % who,
				_send.bind("kick", {username = who}))))
	if actions.get_child_count() == 0:
		actions.free()
		return panel
	var open := _managing == who
	var manage := _small("Close" if open else "Manage", func() -> void:
		_managing = "" if _managing == who else who
		refresh())
	manage.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(manage)
	if open: column.add_child(actions)
	else: actions.free()
	return panel


func _level_chip(level: int) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIStyle.flat(Color(1, 1, 1, 0.08), Color.TRANSPARENT, 4, 4))
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(UIStyle.label("LV %d" % level, 13, UIStyle.TEXT))
	return box


func _rank_tag(rank: String) -> Control:
	var box := PanelContainer.new()
	var strong := rank != "member"
	box.add_theme_stylebox_override("panel", UIStyle.flat(UIStyle.FELLOWSHIP if strong else Color(UIStyle.FELLOWSHIP, 0.18), Color.TRANSPARENT, 4, 4))
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(UIStyle.label(str(FellowshipTab.RANK_TITLE.get(rank, rank.to_upper())), 12, UIStyle.BG if strong else UIStyle.FELLOWSHIP))
	return box


func _tile(caption: String, value: String, note := "", counter: Control = null) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.flat(Color(UIStyle.CONTROL_SURFACE), Color.TRANSPARENT, 8, 16))
	panel.custom_minimum_size = Vector2(176, 0)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	panel.add_child(column)
	column.add_child(UIStyle.label(caption, 15, UIStyle.FELLOWSHIP))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	column.add_child(line)
	if counter: line.add_child(counter)
	else: line.add_child(UIStyle.heading(value, 34, UIStyle.TEXT))
	if note != "":
		var n := UIStyle.label(note, 15, UIStyle.TEXT_DIM)
		n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(n)
	return panel


# --- Outside a fellowship ----------------------------------------------------------------------

func _outsider_view() -> void:
	if invites_only:
		_invitations(false)
		return
	var banner := PanelContainer.new()
	var box := UIStyle.flat(Color(UIStyle.FELLOWSHIP_DEEP, 0.25), Color(UIStyle.FELLOWSHIP, 0.4), 10, 26)
	box.border_width_left = 6
	banner.add_theme_stylebox_override("panel", box)
	add_child(banner)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	banner.add_child(column)
	column.add_child(UIStyle.label("FELLOWSHIP", 15, UIStyle.FELLOWSHIP))
	column.add_child(UIStyle.heading("NOT IN A FELLOWSHIP YET", 44, UIStyle.TEXT))
	var text := UIStyle.label("A fellowship shares a house in Fellowship Valley with workshops, chests and a Pet Yard, a treasury and a name that hangs under yours. A fellowship of one is fine.", 18, UIStyle.TEXT_DIM)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = 520
	column.add_child(text)
	if registrar_hint:
		column.add_child(UIStyle.label("Found one at the Fellowship Registrar in the Fellowship Hall, beside the Grand Tavern (%s Dots)." % Dots.format(int(FellowshipCatalog.rules().get("creation_cost", 2500))), 16, UIStyle.FELLOWSHIP))
	_invitations(true)


func _invitations(heading: bool) -> void:
	var invites := FellowshipClient.invites
	if heading: add_child(UIStyle.heading("INVITATIONS" if not invites.is_empty() else "NO INVITATIONS", 26, UIStyle.FELLOWSHIP))
	if invites.is_empty():
		var l := UIStyle.label("When a fellowship invites you, it shows here.", 16, UIStyle.TEXT_DIM)
		add_child(l)
		return
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 14)
	flow.add_theme_constant_override("v_separation", 14)
	add_child(flow)
	for invite: Dictionary in invites:
		var panel := PanelContainer.new()
		var card := UIStyle.flat(Color(UIStyle.CONTROL_SURFACE), Color.TRANSPARENT, 8, 18)
		card.border_width_left = 4
		card.border_color = UIStyle.FELLOWSHIP
		panel.add_theme_stylebox_override("panel", card)
		panel.custom_minimum_size = Vector2(360, 0)
		var c := VBoxContainer.new()
		c.add_theme_constant_override("separation", 8)
		panel.add_child(c)
		c.add_child(UIStyle.heading("[%s]" % str(invite.get("name", "?")), 30, UIStyle.FELLOWSHIP))
		c.add_child(UIStyle.label("%s invites you to join" % str(invite.get("sender", "Someone")), 16, UIStyle.TEXT_DIM))
		var buttons := HBoxContainer.new()
		buttons.add_theme_constant_override("separation", 8)
		c.add_child(buttons)
		var id := int(invite.get("fellowship_id", 0))
		buttons.add_child(_button("Join", _send.bind("respond", {fellowship_id = id, accept = true}), true, Net.is_client(), "Join a server first."))
		buttons.add_child(_button("Decline", _send.bind("respond", {fellowship_id = id, accept = false}), false, Net.is_client()))
		flow.add_child(panel)


# --- Actions ------------------------------------------------------------------------------------

func _invite_member() -> void:
	if not is_instance_valid(_invite_field): return
	var who := _invite_field.text.strip_edges()
	if who.is_empty() or not Net.is_client() or _request.busy(): return
	_send("invite", {username = who})
	_say("Invitation sent to %s." % who, UIStyle.FELLOWSHIP)
	_invite_field.clear()


func _invite_party(names: Array[String]) -> void:
	var social: SocialClient = _social()
	if social == null: return
	if not social.is_leader():
		_say("Only the party leader can invite players.", UIStyle.BAD)
		return
	var room := SocialServer.MAX_PARTY - maxi(1, social.party.get("members", []).size())
	var sent: Array[String] = []
	for who: String in names:
		if sent.size() >= room: break
		if social.in_party(who): continue
		social.party_op("invite", who)
		sent.append(who)
	_say("Party invitation sent to %s." % ", ".join(sent) if not sent.is_empty() else "Everyone here is in your party already, or it is full.", UIStyle.FELLOWSHIP)


func _social() -> SocialClient:
	var main := get_tree().root.get_node_or_null("Main")
	var s: Variant = main.get("social") if main else null
	return s as SocialClient if s is SocialClient else null


## The menu this view sits in (closed before travelling).
func _menu() -> Node:
	var n := get_parent()
	while n and not (n is CharacterMenu or n is GameScreen): n = n.get_parent()
	return n


func _confirm(title: String, message: String, action: Callable) -> void:
	var d := UIModal.new(title, 520)
	d.z_index = 130
	var l := UIStyle.label(message, 18)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 480
	d.body.add_child(l)
	var ok := UIModal.button("Confirm", func() -> void:
		d.close()
		action.call())
	UIStyle.button_styles(ok, "fellowship")
	d.buttons([UIModal.button("Cancel", d.close), ok])
	(dialog_host if is_instance_valid(dialog_host) else get_parent()).add_child(d)


func _button(caption: String, action: Callable, main := false, enabled := true, reason := "") -> Button:
	var b := UIStyle.button(caption)
	if main: UIStyle.button_styles(b, "fellowship")
	b.custom_minimum_size = Vector2(maxf(140, caption.length() * 10 + 40), 42)
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = not enabled
	if not enabled: b.tooltip_text = reason
	b.pressed.connect(func() -> void:
		GameAudio.play("ui.click", Vector3.INF, {cooldown = 0.05})
		action.call())
	return b


func _small(caption: String, action: Callable) -> Button:
	var b := _button(caption, action, false, Net.is_client(), "Join a server first.")
	b.custom_minimum_size = Vector2(0, 32)
	b.add_theme_font_size_override("font_size", 15)
	# On a card the usual button face matches the card: a darker one shows.
	var face := UIStyle.flat(Color(UIStyle.BG, 0.75), Color.TRANSPARENT, UIStyle.BUTTON_RADIUS, 6)
	face.content_margin_left = 12
	face.content_margin_right = 12
	for state: String in ["normal", "disabled"]: b.add_theme_stylebox_override(state, face)
	return b


func _danger(caption: String, action: Callable) -> Button:
	var b := _button(caption, action)
	UIStyle.button_styles(b, "red")
	b.disabled = not Net.is_client()
	return b


static func _num(n: int) -> String:
	return Dots.format(n)


## The fellowship level in a red diamond, ringed by how far it is to the next.
class LevelBadge:
	extends Control
	var level := 1
	var progress := 0.0
	func _init(p_level: int, p_progress: float) -> void:
		level = p_level
		progress = clampf(p_progress, 0.0, 1.0)
		custom_minimum_size = Vector2(132, 132)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := size * 0.5
		draw_arc(c, 60, 0, TAU, 64, Color(UIStyle.FELLOWSHIP, 0.18), 7, true)
		if progress > 0.0: draw_arc(c, 60, -PI / 2, -PI / 2 + TAU * progress, 64, UIStyle.FELLOWSHIP, 7, true)
		var r := 44.0
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), UIStyle.FELLOWSHIP)
		var inner := r - 6.0
		draw_polyline(PackedVector2Array([c + Vector2(0, -inner), c + Vector2(inner, 0), c + Vector2(0, inner), c + Vector2(-inner, 0), c + Vector2(0, -inner)]), Color(UIStyle.BG, 0.35), 2.0, true)
		var font := UIStyle.heading_font()
		var text := str(level)
		var fs := 44 if level < 100 else 34
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, c + Vector2(-w * 0.5, fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIStyle.BG)
