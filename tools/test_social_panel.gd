extends Node3D
## Behavioral checks against an in-memory service. Never sends a social request.
## Add -- --preview=/path to render Friends, Requests and Party.
var checks := 0
var failures := 0
var _preview := ""

class CaptureSocial extends SocialClient:
	var actions: Array = []
	func party_op(operation: String,name_value := "") -> void: actions.append([operation,name_value])
	func teleport(name_value: String) -> void: actions.append(["travel",name_value])
	func join_friend(name_value: String) -> void: actions.append(["join",name_value])

class ConnectedPanel extends SocialPanel:
	var connected := true
	func _connected() -> bool: return connected

class MemoryApi extends AccountApi:
	func call_api(_method: String,path: String,body: Dictionary = {}) -> Dictionary:
		await get_tree().create_timer(.04).timeout
		if path.begins_with("/players/search"):
			return {ok=true,data={players=[{username="Nova",online=true,server="The Reach",joinable=true}]},status=200,error=""}
		if path=="/friends": return {ok=true,data={friends=Account.friend_list,requests=Account.friend_requests,party_invites=Account.party_invites},status=200,error=""}
		if path=="/friends/add": Account.friend_requests.append({username=body.username,outgoing=true})
		if path=="/friends/respond": Account.friend_requests=Account.friend_requests.filter(func(r: Dictionary) -> bool: return str(r.username)!=str(body.username))
		if path=="/friends/remove": Account.friend_list=Account.friend_list.filter(func(f: Dictionary) -> bool: return str(f.username)!=str(body.username))
		if path=="/party/respond":
			if body.accept:
				for invitation: Dictionary in Account.party_invites:
					if int(invitation.id)==int(body.id): invitation.accepted=true
				return {ok=true,data={same_server=true,joinable=true},status=200,error=""}
			Account.party_invites=Account.party_invites.filter(func(i: Dictionary) -> bool: return int(i.id)!=int(body.id))
		return {ok=true,data={},status=200,error=""}

func check(condition: bool,message: String) -> void:
	checks+=1
	if not condition: failures+=1; push_error("SOCIAL: "+message)

func key(code: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode=code
	event.physical_keycode=code
	event.pressed=true
	return event

func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--preview="): _preview=argument.trim_prefix("--preview=")
	GameServer.set_physics_process(false)
	Account.set_process(false)
	var original_api := Account.api
	var api := MemoryApi.new()
	add_child(api)
	Account.api=api
	Account.profile.set_value("account","username","Exile")
	Account.profile.set_value("account","saved",{Exile="memory-only"})
	Account.data={progress=AccountLevels.progress(5200)}
	Account.friend_list=[{username="Ash",online=false},{"username":"Rook","online":true,"same_server":true,"server":"The Surface","class":"archer","level":18},{"username":"Luna","online":true,"same_server":false,"server":"The Reach","joinable":true,"class":"wizard","level":24}]
	Account.friend_requests=[{username="Nova",outgoing=false},{username="Vale",outgoing=true}]
	var player := Player.new()
	player.stats=PlayerStats.new()
	add_child(player)
	add_child(player.aim_marker)
	player.set_physics_process(false)
	var social := CaptureSocial.new()
	add_child(social)
	social.set_process(false)
	var layer := ResponsiveUILayer.new()
	add_child(layer)
	var root := layer.make_ui_root()
	var art := TextureRect.new()
	art.texture=preload("res://assets/ui/tactical/mother_tree_title.png")
	art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	root.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var chat := ChatPanel.new()
	chat.social=social
	chat.player=player
	root.add_child(chat)
	chat.hide()
	var panel := ConnectedPanel.new()
	panel.social=social
	panel.chat=chat
	root.add_child(panel)
	panel.position=Vector2(48,48)
	panel._select_tab("friends")
	await get_tree().process_frame
	check(panel.filtered_friends()[0].username=="Luna" and panel.filtered_friends()[2].username=="Ash","Online friends sort first, then by name")
	panel._online_only=true
	check(panel.filtered_friends().size()==2,"Online filter excludes offline friends")
	panel._search.text="RO"
	panel._query_changed("RO")
	check(panel.filtered_friends().size()==1 and panel.filtered_friends()[0].username=="Rook","Filtering is case-insensitive")
	panel._search.grab_focus()
	await get_tree().process_frame
	var field := panel._search.get_instance_id()
	panel._rebuild()
	Account.friends_changed.emit()
	await get_tree().process_frame
	check(panel._search.get_instance_id()==field and panel._search.text=="RO" and panel.has_text_focus(),"Live refresh preserves the field, draft and keyboard focus")
	check(player.typing,"Focused search locks gameplay typing")
	panel._do_search()
	panel._search.text="Changed"
	panel._query_changed("Changed")
	await get_tree().create_timer(.07).timeout
	check(not panel._discovery,"Late responses cannot replace a newer query")
	panel._search.text="Nova"
	panel._query_changed("Nova")
	await panel._do_search()
	check(panel._discovery and panel._results.size()==1,"Global player search displays a completed response")
	await panel._friend_action("add","NewFriend")
	check(Account.friend_requests.any(func(r: Dictionary) -> bool: return r.username=="NewFriend"),"Send request uses the account action")
	check(panel._busy.is_empty(),"Completed request releases its busy state")
	await panel._friend_action("accept","Nova")
	check(not Account.friend_requests.any(func(r: Dictionary) -> bool: return r.username=="Nova"),"Accept request refreshes pending state")
	panel._select_tab("party")
	panel._search.text=" Vale "
	panel._query_changed(" Vale ")
	panel._search.grab_focus()
	check(panel.handle_input(key(KEY_ENTER)),"Enter in the invite field is consumed by Social")
	check(social.actions.back()==["invite","Vale"] and panel._search.text.is_empty(),"Enter dispatches one trimmed invitation and clears the input")
	social.party={leader="Rook",members=[{name="Rook",leader=true,class_id="archer",level=18,place="The Surface",dead=false},{name="Exile",leader=false,class_id="wizard",level=12,place="The Tavern",dead=false}]}
	panel._rebuild()
	var before := social.actions.size()
	panel._invite("Luna")
	check(social.actions.size()==before and not panel._can_invite(),"A nonleader cannot send invitations")
	social.party.leader="Exile"
	for member: Dictionary in social.party.members: member.leader=member.name=="Exile"
	panel._rebuild()
	var leader_buttons := panel._body.find_children("*","Button",true,false).filter(func(b: Button) -> bool: return b.text=="Make leader")
	check(leader_buttons.size()==1,"Leader can discover leadership transfer on another member")
	leader_buttons[0].pressed.emit()
	check(social.actions.size()==before,"Leadership action waits for confirmation")
	var confirmations := root.get_children().filter(func(n: Node) -> bool: return n is SocialPanel.Confirmation)
	var confirm_buttons: Array = confirmations[0].find_children("*","Button",true,false).filter(func(b: Button) -> bool: return b.text=="Confirm")
	confirm_buttons[0].pressed.emit()
	confirm_buttons[0].pressed.emit()
	check(social.actions.size()==before+1 and social.actions.back()==["lead","Rook"],"Confirmation transfers leadership once")
	await get_tree().create_timer(.15).timeout
	panel._whisper("Rook")
	check(not panel.visible and chat.is_open() and chat._input.text=="/t Rook ","Whisper opens the correct conversation and clears the hub")
	chat.close()
	panel._select_tab("friends")
	check(panel.handle_input(key(KEY_ESCAPE)) and not panel.visible and not player.typing,"Escape closes the hub and releases gameplay typing")
	panel.connected=false
	check(not panel._can_invite(),"Disconnected players cannot issue party actions")
	var toasts := ToastFeed.new()
	root.add_child(toasts)
	var invitations := PartyInviteFeed.new()
	invitations.social=social
	toasts.add_child(invitations)
	Account.party_invites=[{id=71,username="Nova",accepted=false}]
	social.invites.append("Nova")
	invitations.sync()
	check(invitations._cards.size()==1,"Account and server invitations from one player produce one toast")
	for i in 12: toasts.push("Notice %d" % i)
	check(invitations.get_parent()==toasts and invitations._cards.size()==1,"Ordinary notice bursts never evict invitation actions")
	await invitations._respond("nova",false)
	social.invites.clear()
	invitations.sync()
	check(invitations._cards.is_empty() and Account.party_invites.is_empty(),"Decline uses the account flow and removes the invitation")
	Account.party_invites=[{id=72,username="Nova",accepted=false}]
	invitations.sync()
	await invitations._respond("nova",true)
	check(invitations._cards.is_empty() and Account.party_invites[0].accepted,"Join uses the existing cross-server party flow and hides accepted invitations")
	Account.party_invites=[]
	social.invites.append("Vale")
	invitations.sync()
	check(invitations._cards.has("vale"),"Same-server invites also create actionable cards")
	social.invites.clear()
	social.party_changed.emit()
	check(invitations._cards.is_empty(),"Expired or withdrawn invites disappear on the next state update")
	toasts.queue_free()
	if not _preview.is_empty():
		DirAccess.make_dir_recursive_absolute(_preview)
		panel.connected=true
		panel._queries.friends=""
		panel._online_only=false
		panel._discovery=false
		Account.friend_requests=[{username="Nova",outgoing=false},{username="Vale",outgoing=true}]
		for page in ["friends","requests","party"]:
			panel._select_tab(page)
			await get_tree().create_timer(.3).timeout
			if DisplayServer.get_name()!="headless":
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(_preview+"/social-"+page+".png")
	Account.api=original_api
	layer.queue_free()
	player.queue_free()
	player.aim_marker.queue_free()
	social.queue_free()
	await get_tree().process_frame
	print("SOCIAL PANEL: %d checks, %d failures" % [checks,failures])
	get_tree().quit(1 if failures else 0)
