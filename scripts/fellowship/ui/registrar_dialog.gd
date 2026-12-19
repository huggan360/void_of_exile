class_name RegistrarDialog
extends GameScreen
## The Fellowship Registrar's desk (Fellowship Hall, Tavern), full screen in
## fellowship red. Outside a fellowship: Found one (its name shown live as it
## will hang under yours, the price, Found), your Invitations, and what a
## fellowship gives. In one: your fellowship (FellowshipView) and the same
## guide. The account service checks the name.

const ABOUT := [
	["home", "A house in Fellowship Valley", "A cottage of your own that grows over five tiers, from Wizard's Cottage to Grand Wizard Estate. Furnish it from the House Bench."],
	["upgrades", "Workshops", "Refinery, Cooking Station, Alchemy Table and Greenhouse: craft materials, food and potions that keep working while you are away."],
	["treasury", "A shared treasury", "Members put Dots in and the house is built from it. Chests hold what the fellowship shares."],
	["research", "Research", "Studies at the Arcane Research Desk make the whole house faster and unlock recipes."],
	["style", "The Pet Yard", "Members' pets live in the yard: pet them, feed them treats and send them to train."],
	["planner", "Your name, together", "The fellowship's name hangs under yours wherever you go, and fellows' names show in red."],
]

var _field: LineEdit
var _preview: Label
var _problem: Label
var _found: Button
var _waiting := false
var _was_member := false
var _typed := ""


static func open(host: Node) -> RegistrarDialog:
	for old: Node in host.get_tree().get_nodes_in_group("registrar_screen"): old.queue_free()
	var d := RegistrarDialog.new()
	GameScreen.mount(host, d, 30)
	return d


func _init() -> void:
	fellowship = true
	emblem_icon = "planner"
	reach = 6.0
	_was_member = FellowshipClient.member()
	var red := UIStyle.FELLOWSHIP
	if _was_member:
		cats = [{id = "mine", name = "Fellowship", color = red, icon = "home"}]
	else:
		cats = [
			{id = "found", name = "Found", color = red, icon = "home"},
			{id = "invites", name = "Invitations", color = Color("6cc8ff"), icon = "listings"},
			{id = "about", name = "Guide", color = Color("f2cf63"), icon = "research"},
		]


func _ready() -> void:
	add_to_group("registrar_screen")
	var player := get_tree().get_first_node_in_group("local_player") as Node3D
	if player:
		var desk := Node3D.new()  # the screen closes when you walk away from the desk
		get_tree().root.add_child(desk)
		desk.global_position = player.global_position
		tree_exited.connect(desk.queue_free)
		_anchor = desk
	super._ready()
	add_money("YOUR DOTS", DotsCounter.amount(Account.dots(), 22))
	FellowshipClient.events.changed.connect(_on_changed)
	FellowshipClient.events.failed.connect(_on_failed)


func _refresh_top() -> void:
	_title.text = "THE FELLOWSHIP REGISTRAR"
	_subtitle.text = ""


func _help(id: String) -> Array:
	var key := AppSettings.binding_text("character")
	match id:
		"mine": return [
			"Your fellowship shares a [b]house[/b] in Fellowship Valley. Travel there from any waygate, or with Travel home.",
			"The [b]level[/b] grows with everything the fellowship builds and studies.",
			"Officers and the leader invite, promote and remove members with [b]Manage[/b] on a member.",
			"Your fellowship is also in the character menu (%s), on its Fellowship tab." % key]
		"found": return [
			"Pick a name and pay once. A fellowship of [b]one[/b] is fine, invite friends later.",
			"Your first cottage in Fellowship Valley comes with it.",
			"The name hangs under yours wherever you go, and fellows' names show in [b]red[/b]."]
		"invites": return ["Fellowships that asked you to join. You can only be in one at a time."]
	return []


func _badge(id: String) -> int:
	return FellowshipClient.invites.size() if id == "invites" else 0


func _render(id: String) -> void:
	match id:
		"mine":
			var view := FellowshipView.new()
			view.dialog_host = self
			view.registrar_hint = false
			_content.add_child(view)
		"found": _found_page()
		"invites":
			var view := FellowshipView.new()
			view.dialog_host = self
			view.invites_only = true
			_content.add_child(view)
		"about": _about_page()


# --- Found --------------------------------------------------------------------------------------

func _found_page() -> void:
	var rules := FellowshipCatalog.rules()
	var red := UIStyle.FELLOWSHIP
	var quote := _line("\"A fellowship shares a house in Fellowship Valley, a treasury and its pets. Name it well: the name hangs under yours wherever you go.\"")
	quote.add_theme_font_size_override("font_size", 20)
	quote.add_theme_color_override("font_color", UIStyle.TEXT)
	_content.add_child(quote)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 26)
	_content.add_child(body)
	# Left: the form.
	var form := _plate(Vector2(560, 0))
	body.add_child(form.get_parent().get_parent())
	form.add_child(UIStyle.label("FELLOWSHIP NAME", 14, red))
	_field = LineEdit.new()
	_field.placeholder_text = "Type a name"
	_field.custom_minimum_size = Vector2(0, 54)
	_field.add_theme_font_size_override("font_size", 26)
	_field.max_length = int(rules.get("name_max", 10))
	_field.text = _typed
	_field.text_changed.connect(func(t: String) -> void:
		_typed = t
		_check())
	_field.text_submitted.connect(func(_t: String) -> void: _submit())
	FellowshipUI.bind_typing(_field)
	form.add_child(_field)
	form.add_child(UIStyle.label("%d to %d letters or digits. Spaces between words are fine." % [int(rules.get("name_min", 2)), int(rules.get("name_max", 10))], 15, UIStyle.TEXT_DIM))
	_problem = UIStyle.label("", 16, UIStyle.BAD)
	_problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.add_child(_problem)
	var price := HBoxContainer.new()
	price.add_theme_constant_override("separation", 12)
	form.add_child(price)
	var cost_label := UIStyle.label("Registration", 18, UIStyle.TEXT)
	cost_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	price.add_child(cost_label)
	price.add_child(DotsCounter.amount(int(rules.get("creation_cost", 2500)), 26))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	price.add_child(spacer)
	_found = _button("Found the fellowship", _submit, "primary")
	_found.custom_minimum_size = Vector2(260, 50)
	price.add_child(_found)
	# Right: how it will look over your head.
	var look := _plate(Vector2(0, 0))
	var look_panel := look.get_parent().get_parent() as Control
	look_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(look_panel)
	look.add_child(UIStyle.label("OVER YOUR HEAD", 14, red))
	var stage := VBoxContainer.new()
	stage.add_theme_constant_override("separation", -4)
	stage.alignment = BoxContainer.ALIGNMENT_CENTER
	stage.custom_minimum_size = Vector2(0, 150)
	look.add_child(stage)
	var me := UIStyle.heading(Account.username() if Account.username() != "" else "You", 30, SocialClient.SELF_COLOR)
	me.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stage.add_child(me)
	_preview = UIStyle.heading("[ ]", 44, red)
	_preview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stage.add_child(_preview)
	var note := _line("Your fellows' names show in red to each other, after your party's purple.")
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	look.add_child(note)
	# What comes with it.
	_content.add_child(_section("WHAT YOU GET", red))
	var flow := _flow()
	for entry: Array in ABOUT.slice(0, 3): flow.add_child(_about_card(entry))
	_check()
	_field.grab_focus.call_deferred()


func _plate(min_size: Vector2) -> VBoxContainer:
	var panel := PanelContainer.new()
	var box := UIStyle.flat(Color(UIStyle.CONTROL_SURFACE), Color.TRANSPARENT, 10, 24)
	box.border_width_left = 5
	box.border_color = UIStyle.FELLOWSHIP
	panel.add_theme_stylebox_override("panel", box)
	panel.custom_minimum_size = min_size
	var margin := MarginContainer.new()
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	return column


func _about_page() -> void:
	var flow := _flow()
	for entry: Array in ABOUT: flow.add_child(_about_card(entry))
	if not FellowshipClient.member():
		_content.add_child(_line("The Registrar asks %s Dots to register a name. Your first cottage in Fellowship Valley comes with it." % Dots.format(int(FellowshipCatalog.rules().get("creation_cost", 2500)))))


func _about_card(entry: Array) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.flat(Color(UIStyle.CONTROL_SURFACE), Color.TRANSPARENT, 10, 20))
	panel.custom_minimum_size = Vector2(380, 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	panel.add_child(row)
	var emblem := GameScreen.Emblem.new(str(entry[0]))
	emblem.color = UIStyle.FELLOWSHIP
	row.add_child(emblem)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	column.add_child(UIStyle.heading(str(entry[1]).to_upper(), 22, UIStyle.TEXT))
	var l := _line(str(entry[2]))
	l.custom_minimum_size.x = 270
	column.add_child(l)
	return panel


func _clean() -> String:
	return " ".join(_field.text.strip_edges().split(" ", false)) if is_instance_valid(_field) else ""


func _check() -> void:
	if not is_instance_valid(_field): return
	var name := _clean()
	_preview.text = "[%s]" % (name if name != "" else "  ")
	var rules := FellowshipCatalog.rules()
	var problem := ""
	if name.length() > 0 and name.length() < int(rules.get("name_min", 2)): problem = "A little longer, please."
	for c in name:
		if not (c == " " or c.is_valid_identifier() and c != "_" or c.is_valid_int()):
			problem = "Letters, digits and spaces only."
	var cost := int(rules.get("creation_cost", 2500))
	if problem == "" and Account.dots() < cost: problem = "You need %s Dots to register." % Dots.format(cost)
	if not Net.is_client(): problem = "Fellowships are founded online or in Singleplayer."
	_problem.text = problem
	_found.disabled = _waiting or name.is_empty() or problem != ""
	_found.text = "Registering..." if _waiting else "Found the fellowship"


func _submit() -> void:
	if not is_instance_valid(_found) or _found.disabled: return
	_waiting = true
	FellowshipClient.send("create", {name = _clean()})
	_check()


func _on_changed() -> void:
	if FellowshipClient.member() and not _was_member:
		# Founded or joined: celebrate, and the screen opens again as a member's.
		GameAudio.play("ui.purchase", Vector3.INF, {cooldown = 0.3})
		var host := get_parent().get_parent().get_parent()
		if _waiting:
			FellowshipCelebration.play(host, "[%s]" % FellowshipClient.name(), "Your fellowship is founded. Your cottage waits in Fellowship Valley.", UIStyle.FELLOWSHIP)
		else:
			FellowshipCelebration.play(host, "[%s]" % FellowshipClient.name(), "Welcome to the fellowship.", UIStyle.FELLOWSHIP)
		_close()
		return
	refresh()


func _on_failed(op: String, text: String) -> void:
	if op == "create":
		_waiting = false
		_check()
		if is_instance_valid(_problem): _problem.text = text
	else:
		say(text, UIStyle.BAD)
