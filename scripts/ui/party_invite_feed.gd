class_name PartyInviteFeed
extends VBoxContainer
## Actionable invitations in the existing top-left toast stack. One card per inviter.
var social: SocialClient
var _cards := {}
var _busy := {}

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.x=380
	add_theme_constant_override("separation",8)
	social.party_changed.connect(sync)
	Account.friends_changed.connect(sync)
	Account.changed.connect(sync)
	sync()

func sync() -> void:
	var active := {}
	var accepted := {}
	for invitation: Dictionary in Account.party_invites:
		var key := str(invitation.username).to_lower()
		if invitation.get("accepted",false): accepted[key]=true
		else: active[key]={name=str(invitation.username),id=int(invitation.id)}
	for leader: String in social.invites:
		var key := leader.to_lower()
		if not active.has(key): active[key]={name=leader,id=0}
	for key: String in active.keys():
		if accepted.has(key) or social.in_party(str(active[key].name)): active.erase(key)
	for key: String in _cards.keys():
		if not active.has(key):
			_cards[key].panel.queue_free()
			_cards.erase(key)
			_busy.erase(key)
	for key: String in active:
		if not _cards.has(key): _make_card(key,active[key])
		_cards[key].invitation=active[key]
	visible=not _cards.is_empty()

func _make_card(key: String,invitation: Dictionary) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",UIStyle.panel_outlined(UIStyle.ACCENT))
	panel.mouse_filter=Control.MOUSE_FILTER_STOP
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",7)
	panel.add_child(column)
	column.add_child(UIStyle.label("PARTY INVITATION",14,UIStyle.ACCENT))
	var message := UIStyle.label("%s has invited you to their party." % str(invitation.name),18,UIStyle.TEXT)
	message.custom_minimum_size.x=340
	message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	column.add_child(message)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation",10)
	var join := UIStyle.button("Join")
	UIStyle.button_styles(join,"primary")
	var decline := UIStyle.button("Decline")
	for button in [join,decline]:
		button.custom_minimum_size=Vector2(120,36)
		actions.add_child(button)
	join.pressed.connect(_respond.bind(key,true))
	decline.pressed.connect(_respond.bind(key,false))
	column.add_child(actions)
	var status := UIStyle.label("",14,UIStyle.TEXT_DIM)
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.hide()
	column.add_child(status)
	_cards[key]={panel=panel,join=join,decline=decline,status=status,invitation=invitation}
	add_child(panel)
	panel.modulate.a=0.0
	panel.create_tween().tween_property(panel,"modulate:a",1.0,.2)

func _respond(key: String,accept: bool) -> void:
	if _busy.has(key) or not _cards.has(key): return
	_busy[key]=true
	var entry: Dictionary=_cards[key]
	entry.join.disabled=true
	entry.decline.disabled=true
	entry.join.text="Joining..." if accept else "Join"
	entry.status.text="Joining party..." if accept else "Declining..."
	entry.status.show()
	var invitation: Dictionary=entry.invitation
	if int(invitation.id)>0:
		await social.respond_invite(int(invitation.id),accept)
	else:
		social.party_op("accept" if accept else "decline",str(invitation.name))
		# The server's party update removes the card. A refusal leaves a usable retry.
		if accept: await get_tree().create_timer(2.0).timeout
	if not is_inside_tree(): return
	sync()
	_busy.erase(key)
	if _cards.has(key):
		entry=_cards[key]
		entry.join.disabled=false
		entry.decline.disabled=false
		entry.join.text="Join"
		entry.status.text="Still pending. Try again, or open Party for details."
		entry.status.show()
