class_name SocialPanel
extends PanelContainer
## Persistent navigation and search, with live friend/request/party cards.
## Refreshes never recreate the input field or take away its keyboard focus.
const WIDTH := 620.0
const MIN_BODY := 220.0
var social: SocialClient
var chat: ChatPanel
var tab := ""
var _body := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _search := LineEdit.new()
var _search_row := HBoxContainer.new()
var _find := UIStyle.button("Find player")
var _filter_row := HBoxContainer.new()
var _all := UIStyle.button("All friends")
var _online := UIStyle.button("Online")
var _hint := UIStyle.label("",16,UIStyle.TEXT_DIM)
var _status := UIStyle.label("",16,UIStyle.TEXT_DIM)
var _navigation := {}
var _results: Array = []
var _searching := false
var _discovery := false
var _online_only := false
var _query_version := 0
var _busy := {}
var _queries := {friends="",party="",fellowship=""}
var _updating := false
var _problem_version := 0

class Confirmation extends UIModal:
	func _input(event: InputEvent) -> void:
		if event.is_action_pressed("menu") or event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()

func _ready() -> void:
	custom_minimum_size.x = WIDTH
	z_index = 45
	theme = UIStyle.theme()
	add_theme_stylebox_override("panel",UIStyle.ornament_panel())
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",10)
	add_child(column)
	var header := HBoxContainer.new()
	var title := UIStyle.heading("SOCIAL",30,UIStyle.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(_button("Close [Esc]",close))
	column.add_child(header)
	var navigation := HBoxContainer.new()
	navigation.add_theme_constant_override("separation",8)
	for key in ["friends","requests","party","fellowship"]:
		var button := UIStyle.button(key.capitalize())
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 40
		button.pressed.connect(_select_tab.bind(key))
		if key=="fellowship": UIStyle.button_styles(button,"fellowship_tab")
		navigation.add_child(button)
		_navigation[key] = button
	column.add_child(navigation)
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.custom_minimum_size.y = 40
	_search.max_length = 24
	_search.text_submitted.connect(func(_value: String) -> void: _submit())
	_search.text_changed.connect(_query_changed)
	_search.focus_entered.connect(_set_typing.bind(true))
	_search.focus_exited.connect(_set_typing.bind(false))
	_search_row.add_theme_constant_override("separation",8)
	_search_row.add_child(_search)
	_find.pressed.connect(_submit)
	_search_row.add_child(_find)
	column.add_child(_search_row)
	_filter_row.add_theme_constant_override("separation",8)
	for button in [_all,_online]:
		button.toggle_mode = true
		button.custom_minimum_size.y = 32
		_filter_row.add_child(button)
	_all.pressed.connect(func() -> void: _online_only=false; _rebuild())
	_online.pressed.connect(func() -> void: _online_only=true; _rebuild())
	column.add_child(_filter_row)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_hint)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation",10)
	_scroll.add_child(_body)
	column.add_child(_scroll)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.y = 22
	column.add_child(_status)
	social.party_changed.connect(_rebuild)
	Account.friends_changed.connect(_rebuild)
	Account.problem.connect(_problem)
	Account.changed.connect(_account_changed)
	FellowshipClient.events.changed.connect(_rebuild)
	FellowshipClient.events.failed.connect(func(_op: String,text: String) -> void:
		if visible and tab=="fellowship": _problem(text))
	resized.connect(_fit_body)
	hide()

func show_tab(which: String) -> void:
	if which.is_empty() or visible and tab==which:
		close()
		return
	_select_tab(which)
	Account.friends(true)

func _select_tab(which: String) -> void:
	if which not in ["friends","requests","party","fellowship"]: return
	if not tab.is_empty() and _queries.has(tab): _queries[tab]=_search.text
	if tab!=which: _query_version+=1
	tab=which
	if tab=="requests": _search.release_focus()
	_updating=true
	_search.text=str(_queries.get(tab,""))
	_updating=false
	_status.text=""
	var opening := not visible
	show()
	_rebuild()
	if opening: UIStyle.reveal(self)

func close() -> void:
	_search.release_focus()
	_set_typing(false)
	_query_version+=1
	tab=""
	hide()

func has_text_focus() -> bool:
	return visible and _search.has_focus()

func handle_input(event: InputEvent) -> bool:
	if not visible: return false
	if event.is_action_pressed("menu") or event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		close()
		return true
	if has_text_focus() and event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER,KEY_KP_ENTER]:
		_submit()
		return true
	return false

func _set_typing(value: bool) -> void:
	if is_instance_valid(chat) and is_instance_valid(chat.player):
		chat.player.typing=value
		if value: chat.player._cancel_weapon_actions()

func _account_changed() -> void:
	_query_version+=1
	_results.clear()
	_discovery=false
	_rebuild()

func _query_changed(_value: String) -> void:
	if _updating: return
	_query_version+=1
	_status.text=""
	if _queries.has(tab): _queries[tab]=_search.text
	if tab=="friends": _discovery=false
	_rebuild()

func _rebuild() -> void:
	if not is_node_ready() or not visible: return
	var position_before := _scroll.scroll_vertical
	for child in _body.get_children(): child.free()
	var incoming := Account.friend_requests.filter(func(r: Dictionary) -> bool: return not r.get("outgoing",false)).size()
	var online := Account.friend_list.filter(func(f: Dictionary) -> bool: return f.get("online",false)).size()
	_navigation.friends.text="Friends %d/%d" % [online,Account.friend_list.size()]
	_navigation.requests.text="Requests"+ (" [%d]" % incoming if incoming>0 else "")
	_navigation.party.text="Party %d/%d" % [social.party.get("members",[]).size(),SocialServer.MAX_PARTY]
	_navigation.fellowship.text=("[%s]" % FellowshipClient.name()) if FellowshipClient.member() else "Fellowship"+(" [%d]" % FellowshipClient.invites.size() if not FellowshipClient.invites.is_empty() else "")
	for key: String in _navigation: _navigation[key].set_pressed_no_signal(key==tab)
	_search_row.visible=tab!="requests" and (tab!="fellowship" or FellowshipClient.can("invite"))
	_filter_row.visible=tab=="friends" and not _discovery
	_all.set_pressed_no_signal(not _online_only)
	_online.set_pressed_no_signal(_online_only)
	_search.placeholder_text="Filter friends or find a new player" if tab=="friends" else "Invite a player to the fellowship by exact name" if tab=="fellowship" else "Invite a player by exact name"
	_find.text="Searching..." if _searching and tab=="friends" else "Find player" if tab=="friends" else "Invite"
	_find.disabled=_search.text.strip_edges().is_empty() or (tab=="friends" and _searching) or not Account.is_logged_in() or (tab=="party" and not _can_invite()) or (tab=="fellowship" and not _connected())
	if Account.social_error!="":
		_notice("Social service unavailable. Your last roster is shown. "+Account.social_error,UIStyle.BAD)
	if tab=="friends": _friends()
	elif tab=="requests": _requests()
	elif tab=="fellowship": FellowshipTab.build(self)
	else: _party()
	_fit_body.call_deferred()
	_restore_scroll.call_deferred(position_before)

func _restore_scroll(value: int) -> void:
	if is_inside_tree(): _scroll.scroll_vertical=value

func _fit_body() -> void:
	if not is_node_ready(): return
	var parent := get_parent() as Control
	var logical_height := parent.size.y if parent else get_viewport_rect().size.y
	var limit := clampf(logical_height-360.0,MIN_BODY,420.0)
	var desired := clampf(_body.get_combined_minimum_size().y,MIN_BODY,limit)
	if not is_equal_approx(_scroll.custom_minimum_size.y,desired):
		_scroll.custom_minimum_size.y=desired
		reset_size()

func _friends() -> void:
	_hint.text="Online friends first. Filter locally, or use Find player to search all players."
	if _discovery:
		_hint.text="Player search results"
		_body.add_child(_button("< Back to friends",func() -> void: _discovery=false; _rebuild()))
		if _results.is_empty(): _empty("No players found","Check the spelling and try another name.")
		for result: Dictionary in _results:
			var name_value := str(result.get("username",""))
			if name_value.nocasecmp_to(Account.username())==0: continue
			var card := _card(name_value,_friend_status(result),result.get("online",false))
			var pending := Account.friend_requests.any(func(r: Dictionary) -> bool: return str(r.username).nocasecmp_to(name_value)==0)
			if Account.is_friend(name_value) or result.get("friend",false): card.add_child(UIStyle.label("Already friends",16,UIStyle.ACCENT))
			elif pending: card.add_child(UIStyle.label("Request pending - see Requests",16,UIStyle.TEXT_DIM))
			else: _action(card,"Send friend request",_friend_action.bind("add",name_value),not _busy.has(name_value),"",true)
		return
	var friends := filtered_friends()
	if friends.is_empty():
		_empty("No matching friends" if not Account.friend_list.is_empty() else "Find your people",
			"Try another name or switch to All friends." if not Account.friend_list.is_empty() else "Enter a name above and choose Find player to send a friend request.")
	for friend: Dictionary in friends:
		var name_value := str(friend.username)
		var online := bool(friend.get("online",false))
		var here := _on_this_server(friend)
		var card := _card(name_value,_friend_status(friend),online)
		var actions := _actions(card)
		_action(actions,"Whisper",_whisper.bind(name_value),here and _connected(),"Whispers are available on the same server.")
		var joinable: bool = online and friend.get("joinable",false) and str(friend.get("server",""))!="Singleplayer"
		_action(actions,"Travel" if here else "Join server",_travel.bind(name_value,here),here and _connected() or not here and joinable,"This friend is offline or their server is private.")
		_action(actions,"Invite",_invite.bind(name_value),online and _can_invite() and not social.in_party(name_value),"The party leader can invite online players while connected.")
		_action(actions,"Remove",_confirm.bind("Remove friend?","Remove %s from your friends?" % name_value,_friend_action.bind("remove",name_value)),not _busy.has(name_value),"",false,true)

func filtered_friends() -> Array:
	var query := _search.text.strip_edges().to_lower()
	var friends := Account.friend_list.filter(func(f: Dictionary) -> bool:
		return (not _online_only or f.get("online",false)) and (query.is_empty() or str(f.username).to_lower().contains(query)))
	friends.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		if bool(a.get("online",false))!=bool(b.get("online",false)): return bool(a.get("online",false))
		return str(a.username).naturalnocasecmp_to(str(b.username))<0)
	return friends

func _requests() -> void:
	_hint.text="Accept incoming requests, or manage invitations you have sent."
	for outgoing in [false,true]:
		var requests := Account.friend_requests.filter(func(r: Dictionary) -> bool: return bool(r.get("outgoing",false))==outgoing)
		_body.add_child(UIStyle.label("SENT REQUESTS" if outgoing else "INCOMING REQUESTS",16,UIStyle.ACCENT))
		if requests.is_empty(): _notice("No sent requests." if outgoing else "No incoming requests.",UIStyle.TEXT_DIM)
		for request: Dictionary in requests:
			var name_value := str(request.username)
			var card := _card(name_value,"Waiting for a response" if outgoing else "Wants to be your friend",false)
			var actions := _actions(card)
			if outgoing: _action(actions,"Cancel request",_friend_action.bind("remove",name_value),not _busy.has(name_value))
			else:
				_action(actions,"Accept",_friend_action.bind("accept",name_value),not _busy.has(name_value),"",true)
				_action(actions,"Decline",_friend_action.bind("decline",name_value),not _busy.has(name_value))

func _party() -> void:
	_hint.text="Invite by name or from Friends." if _can_invite() else "Join a server to invite players." if not _connected() else "Only the party leader can invite players." if not social.is_leader() else "Your party is full."
	if FellowshipClient.member(): _invite_fellowship_row()
	var listed := {}
	for invitation: Dictionary in Account.party_invites:
		var leader := str(invitation.username)
		listed[leader.to_lower()]=true
		var card := _card(leader,"Joining party..." if invitation.get("accepted",false) else "Invites you to their party",true)
		var actions := _actions(card)
		_action(actions,"Retry join" if invitation.get("accepted",false) else "Accept invite",social.respond_invite.bind(int(invitation.id),true),true,"",true)
		_action(actions,"Decline",social.respond_invite.bind(int(invitation.id),false))
	for leader: String in social.invites:
		if listed.has(leader.to_lower()): continue
		var card := _card(leader,"Invites you to their party",true)
		var actions := _actions(card)
		_action(actions,"Accept invite",social.party_op.bind("accept",leader),_connected(),"Join a server first.",true)
		_action(actions,"Decline",social.party_op.bind("decline",leader))
	var members: Array = social.party.get("members",[]).duplicate()
	if members.is_empty():
		_empty("Adventure together","Accept a party invitation or invite a friend. The first invitation creates your party.")
		return
	members.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return bool(a.get("leader",false)) and not bool(b.get("leader",false)))
	_body.add_child(UIStyle.label("PARTY MEMBERS  /  %d OF %d" % [members.size(),SocialServer.MAX_PARTY],16,UIStyle.ACCENT))
	for member: Dictionary in members:
		var name_value := str(member.name)
		var you := name_value.nocasecmp_to(social.my_name)==0
		var suffix := "  /  LEADER" if member.get("leader",false) else "  /  YOU" if you else ""
		var class_id := str(member.get("class_id",""))
		var info := "%s  /  Level %d  /  %s" % [PlayerClasses.display_name(class_id) if not class_id.is_empty() else "Exile",int(member.get("level",1)),"Fallen" if member.get("dead",false) else str(member.get("place",""))]
		var card := _card(name_value+suffix,info,not member.get("dead",false))
		if not you:
			var actions := _actions(card)
			_action(actions,"Whisper",_whisper.bind(name_value),_connected())
			_action(actions,"Travel",_travel.bind(name_value,true),_connected() and not member.get("dead",false),"A fallen character cannot be a travel destination.")
			if social.is_leader():
				_action(actions,"Make leader",_confirm.bind("Pass leadership?","Make %s party leader? The campaign remains its current owner's." % name_value,social.party_op.bind("lead",name_value)),_connected())
				_action(actions,"Remove",_confirm.bind("Remove party member?","Remove %s from the party?" % name_value,social.party_op.bind("kick",name_value)),_connected(),"",false,true)
	var camp := social.campaign_playing()
	if not camp.is_empty():
		var card := _card(str(camp.get("title","Campaign")),"Paused" if camp.get("status","")=="paused" else "Active campaign",true)
		var step := Campaigns.step_def(str(camp.id),int(camp.get("step",0)))
		card.add_child(UIStyle.label(Campaigns.objective_text(step,int(camp.get("count",0))),16,UIStyle.TEXT_DIM))
		if social.is_leader() and camp.get("status","")=="active": _action(card,"Pause campaign",social.campaign.bind(["pause"]),_connected())
	var footer := _actions(_body)
	_action(footer,"Party chat",_party_chat,_connected(),"",true)
	_action(footer,"Leave party",_confirm.bind("Leave party?","Leave this party? Leadership passes to another member if you lead it.",social.party_op.bind("leave")),_connected(),"",false,true)

## One button that invites every fellow on this server who isn't in the party yet.
func _invite_fellowship_row() -> void:
	var waiting := FellowshipClient.fellows_here().filter(func(who: String) -> bool: return not social.in_party(who))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	_body.add_child(row)
	var note := UIStyle.label("[%s]  /  %d here, not in the party" % [FellowshipClient.name(),waiting.size()],16,UIStyle.FELLOWSHIP)
	note.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	note.clip_text=true
	row.add_child(note)
	var button := _button("Invite fellowship",func() -> void:
		var room := SocialServer.MAX_PARTY-maxi(1,social.party.get("members",[]).size())
		var sent: Array[String] = []
		for who: String in waiting:
			if sent.size()>=room: break
			social.party_op("invite",who)
			sent.append(who)
		_status.text="Invited %s." % ", ".join(sent) if not sent.is_empty() else "No room in the party."
		_status.add_theme_color_override("font_color",UIStyle.FELLOWSHIP))
	UIStyle.button_styles(button,"fellowship")
	button.custom_minimum_size.y=34
	button.add_theme_font_size_override("font_size",16)
	button.disabled=waiting.is_empty() or not _can_invite()
	button.tooltip_text="" if not button.disabled else "No fellows on this server outside the party." if waiting.is_empty() else "Only the party leader can invite players."
	row.add_child(button)

func _submit() -> void:
	if tab=="fellowship":
		var who := _search.text.strip_edges()
		if who.is_empty() or not _connected(): return
		FellowshipClient.send("invite",{username=who})
		_status.text="Invitation sent to %s." % who
		_status.add_theme_color_override("font_color",UIStyle.TEXT_DIM)
		_search.clear()
	elif tab=="party": _invite(_search.text.strip_edges())
	elif tab=="friends": _do_search()

func _do_search() -> void:
	var query := _search.text.strip_edges()
	if _searching or query.is_empty() or not Account.is_logged_in(): return
	var version := _query_version
	_searching=true
	_status.text="Searching players..."
	_rebuild()
	var results := await Account.search_players(query)
	_searching=false
	if not is_inside_tree() or version!=_query_version or tab!="friends":
		if is_inside_tree(): _rebuild()
		return
	_results=results
	_discovery=true
	_status.text="%d player%s found" % [results.size(),"" if results.size()==1 else "s"]
	_rebuild()

func _friend_action(operation: String,name_value: String) -> void:
	if _busy.has(name_value): return
	_busy[name_value]=true
	var session := Account.token()
	var before := _problem_version
	_rebuild()
	match operation:
		"add": await Account.add_friend(name_value)
		"remove": await Account.remove_friend(name_value)
		"accept": await Account.respond_friend(name_value,true)
		"decline": await Account.respond_friend(name_value,false)
	_busy.erase(name_value)
	if not is_inside_tree() or Account.token()!=session: return
	if before==_problem_version:
		_status.text={add="Friend request sent.",remove="Request or friendship removed.",accept="Friend request accepted.",decline="Friend request declined."}.get(operation,"")
		_status.add_theme_color_override("font_color",UIStyle.ACCENT)
	_rebuild()

func _connected() -> bool: return Net.is_client()

func _can_invite() -> bool:
	return _connected() and social.is_leader() and social.party.get("members",[]).size()<SocialServer.MAX_PARTY

func _invite(name_value: String) -> void:
	name_value=name_value.strip_edges()
	if name_value.is_empty() or not _can_invite(): return
	if name_value.nocasecmp_to(social.my_name)==0: _problem("Choose another player to invite."); return
	if social.in_party(name_value): _problem("This player is already in your party."); return
	social.party_op("invite",name_value)
	_status.text="Invitation requested for %s. Server updates appear in chat." % name_value
	_status.add_theme_color_override("font_color",UIStyle.TEXT_DIM)
	if tab=="party": _search.clear()

func _whisper(name_value: String) -> void:
	close()
	chat.open("/t %s " % name_value)

func _party_chat() -> void:
	close()
	chat.open("/p ")

func _travel(name_value: String,here: bool) -> void:
	if here: social.teleport(name_value)
	else: social.join_friend(name_value)

func _on_this_server(friend: Dictionary) -> bool:
	if not friend.get("online",false): return false
	if friend.get("same_server",false): return true
	if not Net.is_client() or Net.client==null: return false
	var wanted := str(friend.username).to_lower()
	return Net.client.roster.any(func(entry: Array) -> bool: return str(entry[1]).to_lower()==wanted)

func _friend_status(friend: Dictionary) -> String:
	if not friend.get("online",false): return "Offline"
	var location := "This server" if _on_this_server(friend) else str(friend.get("server","Online"))
	var class_id := str(friend.get("class",""))
	return location+("  /  %s %d" % [PlayerClasses.display_name(class_id),int(friend.get("level",1))] if not class_id.is_empty() else "")

func _problem(message: String) -> void:
	_problem_version+=1
	_status.text=message
	_status.add_theme_color_override("font_color",UIStyle.BAD)

func _confirm(title: String,message: String,action: Callable) -> void:
	var dialog := Confirmation.new(title,520)
	dialog.z_index=120
	var label := UIStyle.label(message,18)
	label.custom_minimum_size.x=480
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	dialog.body.add_child(label)
	var accepted := [false]
	dialog.buttons([UIModal.button("Cancel",dialog.close),UIModal.button("Confirm",func() -> void:
		if accepted[0]: return
		accepted[0]=true
		dialog.close()
		action.call())])
	get_parent().add_child(dialog)

func _card(title: String,info: String,online: bool) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",UIStyle.framed(14))
	_body.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",8)
	panel.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation",10)
	var dot := ColorRect.new()
	dot.color=UIStyle.ACCENT if online else Color(UIStyle.TEXT_DIM,.4)
	dot.custom_minimum_size=Vector2(6,6)
	dot.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	header.add_child(dot)
	var name_label := UIStyle.label(title,20,UIStyle.TEXT)
	name_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	name_label.clip_text=true
	name_label.tooltip_text=title
	header.add_child(name_label)
	column.add_child(header)
	var detail := UIStyle.label(info,16,UIStyle.TEXT_DIM)
	detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	column.add_child(detail)
	return column

func _actions(parent: Control) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation",6)
	row.add_theme_constant_override("v_separation",6)
	parent.add_child(row)
	return row

func _action(parent: Control,caption: String,action: Callable,enabled := true,reason := "",primary := false,danger := false) -> Button:
	var button := _button(caption,action)
	if primary or danger: UIStyle.button_styles(button,("fellowship" if tab=="fellowship" else "primary") if primary else "red")
	button.disabled=not enabled
	button.tooltip_text=reason if not enabled else ""
	parent.add_child(button)
	return button

func _button(caption: String,action: Callable) -> Button:
	var button := UIStyle.button(caption)
	button.custom_minimum_size.y=34
	button.add_theme_font_size_override("font_size",16)
	button.pressed.connect(action)
	return button

func _notice(message: String,color: Color) -> void:
	var label := UIStyle.label(message,16,color)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(label)

func _empty(title: String,message: String) -> void:
	_body.add_child(UIStyle.heading(title,27,UIStyle.TEXT))
	_notice(message,UIStyle.TEXT_DIM)

func _exit_tree() -> void:
	_set_typing(false)
