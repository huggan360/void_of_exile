class_name ReportDialog
extends UIModal
## Report a player to the developers: who, what it is about, and what
## happened. Opened by /report <name> and from the Esc menu. The server sends
## it with the chat around it (ModerationServer.report).

const CATEGORIES := [["harassment", "Harassment or threats"], ["language", "Offensive chat"],
	["cheating", "Cheating or exploits"], ["name", "Offensive name"], ["spam", "Spam or scams"],
	["griefing", "Griefing"], ["other", "Something else"]]

var social: SocialClient
var player: Node
var target := ""
var _locked_before := false
var _name := LineEdit.new()
var _reason := TextEdit.new()
var _category := ""
var _categories := ButtonGroup.new()
var _status := UIStyle.label("", UIStyle.SIZE_SMALL, UIStyle.TEXT_DIM)
var _send: Button


func _init() -> void:
	super("REPORT A PLAYER", 640.0)


## `hud` hosts it (Hud.add_dialog); the player can't move while it's open.
static func open_for(hud: Node, p_player: Node, p_social: SocialClient, p_target := "") -> void:
	if not hud.get_tree().get_nodes_in_group("report_dialogs").is_empty(): return
	var dialog := ReportDialog.new()
	dialog.social = p_social
	dialog.player = p_player
	dialog.target = p_target
	hud.add_dialog(dialog)


func _ready() -> void:
	super._ready()
	add_to_group("report_dialogs")
	if is_instance_valid(player):
		_locked_before = player.input_locked
		player.input_locked = true
		player.typing = true  # keys go to the text fields, not the game
		tree_exiting.connect(func() -> void:
			if is_instance_valid(player):
				player.input_locked = _locked_before
				player.typing = false)
	var intro := UIStyle.label("The developers read every report, with the chat from around it.", UIStyle.SIZE_NORMAL, UIStyle.TEXT_DIM)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(intro)

	body.add_child(_caption("Who"))
	_name.placeholder_text = "Player name"
	_name.max_length = 24
	_name.text = target
	_name.custom_minimum_size.y = 44
	body.add_child(_name)
	var seen := _recent_names()
	if not seen.is_empty():
		var picks := HFlowContainer.new()
		picks.add_theme_constant_override("h_separation", 8)
		picks.add_theme_constant_override("v_separation", 8)
		for who: String in seen:
			var b := UIStyle.button(who)
			UIStyle.button_styles(b, "selector")
			b.set_meta("ui_keep_rectangular", true)
			b.custom_minimum_size.y = 36
			b.pressed.connect(func() -> void: _name.text = who)
			picks.add_child(b)
		body.add_child(picks)

	body.add_child(_caption("What happened"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for entry: Array in CATEGORIES:
		var b := UIStyle.button(str(entry[1]))
		UIStyle.button_styles(b, "selector")
		b.set_meta("ui_keep_rectangular", true)
		b.toggle_mode = true
		b.button_group = _categories
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 40
		b.pressed.connect(func() -> void:
			_category = str(entry[0])
			_refresh())
		grid.add_child(b)
	body.add_child(grid)

	body.add_child(_caption("Tell us more"))
	_reason.placeholder_text = "What did they do? When and where?"
	_reason.custom_minimum_size = Vector2(0, 110)
	_reason.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_reason.text_changed.connect(func() -> void:
		if _reason.text.length() > 500: _reason.text = _reason.text.left(500)
		_refresh())
	body.add_child(_reason)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(_status)

	_send = UIModal.button("Send report", _submit, 180)
	UIStyle.button_styles(_send, "primary")
	buttons([UIModal.button("Cancel", close), _send])
	_name.text_changed.connect(func(_t: String) -> void: _refresh())
	social.report_done.connect(_on_done)
	_refresh()
	(_reason if target != "" else _name).grab_focus.call_deferred()


func _caption(text: String) -> Label:
	var l := UIStyle.label(text.to_upper(), UIStyle.SIZE_SMALL, UIStyle.TEXT_DIM)
	l.add_theme_font_override("font", UIStyle.bold())
	return l


## People this player has seen in chat or in the party, newest first.
func _recent_names() -> Array[String]:
	var out: Array[String] = []
	for i in range(social.lines.size() - 1, -1, -1):
		var who := str(social.lines[i].get("from", ""))
		if who != "" and who != social.my_name and str(social.lines[i].get("channel", "")) in ["say", "tell", "party"] and not who in out:
			out.append(who)
	for m: Dictionary in social.party.get("members", []):
		var who := str(m.get("name", ""))
		if who != "" and who != social.my_name and not who in out: out.append(who)
	return out.slice(0, 8)


func _refresh() -> void:
	if _send == null: return
	_send.disabled = _name.text.strip_edges() == "" or _category == "" or not Net.is_client()
	if not Net.is_client():
		_status.text = "Reports need an online server."


func _submit() -> void:
	if _send.disabled: return
	_send.disabled = true
	_status.text = "Sending..."
	_status.add_theme_color_override("font_color", UIStyle.TEXT_DIM)
	Net.client.send_action("report", [_name.text.strip_edges(), _category, _reason.text.strip_edges()])


func _on_done(ok: bool, text: String) -> void:
	if ok:
		close()  # Main shows the thank-you
		return
	_status.text = text
	_status.add_theme_color_override("font_color", UIStyle.BAD)
	_send.disabled = false
