class_name RegistrarDialog
extends UIModal
## The Fellowship Registrar's desk (Fellowship Hall, Tavern): found a
## fellowship. A name of up to 10 letters, shown live as it will hang under
## your name, the price, and Found. The account service checks the name.

var _field := UIModal.field("Fellowship name", false, 420)
var _preview := UIStyle.heading("[ ]", 40, UIStyle.ACCENT)
var _problem := UIStyle.label("", 16, UIStyle.BAD)
var _found: Button
var _waiting := false


static func open(host: Node) -> RegistrarDialog:
	var d := RegistrarDialog.new("THE FELLOWSHIP REGISTRAR", 600)
	d.z_index = 110
	host.add_child(d)
	return d


func _ready() -> void:
	super._ready()
	var rules := FellowshipCatalog.rules()
	if FellowshipClient.member():
		var text := UIStyle.label("\"You are already sworn to [%s]. One fellowship at a time, I'm afraid.\"" % FellowshipClient.name(), 18, UIStyle.TEXT)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size.x = 540
		body.add_child(text)
		buttons([UIModal.button("Close", close)])
		return
	var intro := UIStyle.label("\"A fellowship shares a house in Fellowship Valley, a treasury and its pets. "
			+ "Even one adventurer can found one. Name it well: the name hangs under yours wherever you go.\"", 18, UIStyle.TEXT)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size.x = 540
	body.add_child(intro)
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", UIStyle.framed(18))
	_preview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plate.add_child(_preview)
	body.add_child(plate)
	_field.max_length = int(rules.get("name_max", 10))
	_field.text_changed.connect(func(_t: String) -> void: _check())
	_field.text_submitted.connect(func(_t: String) -> void: _submit())
	FellowshipUI.bind_typing(_field)
	body.add_child(_field)
	body.add_child(UIStyle.label("%d to %d letters or digits. Spaces between words are fine." % [int(rules.get("name_min", 2)), int(rules.get("name_max", 10))], 15, UIStyle.TEXT_DIM))
	_problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_problem.custom_minimum_size.x = 540
	body.add_child(_problem)
	var price := HBoxContainer.new()
	price.add_theme_constant_override("separation", 10)
	price.add_child(UIStyle.label("Registration", 18, UIStyle.TEXT))
	price.add_child(DotsCounter.amount(int(rules.get("creation_cost", 2500)), 22))
	body.add_child(price)
	_found = UIModal.button("Found the fellowship", _submit, 260)
	UIStyle.button_styles(_found, "green")
	buttons([UIModal.button("Not now", close), _found])
	FellowshipClient.events.changed.connect(_on_changed)
	FellowshipClient.events.failed.connect(_on_failed)
	_check()
	_field.grab_focus.call_deferred()


func _clean() -> String:
	var parts := _field.text.strip_edges().split(" ", false)
	return " ".join(parts)


func _check() -> void:
	var name := _clean()
	_preview.text = "[%s]" % (name if name != "" else "  ")
	var rules := FellowshipCatalog.rules()
	var problem := ""
	if name.length() > 0 and name.length() < int(rules.get("name_min", 2)): problem = "A little longer, please."
	for c in name:
		if not (c == " " or c.is_valid_identifier() and c != "_" or c.is_valid_int()):
			problem = "Letters, digits and spaces only."
	_problem.text = problem
	var cost := int(rules.get("creation_cost", 2500))
	_found.disabled = _waiting or name.is_empty() or problem != "" or Account.dots() < cost or not Net.is_client()
	if Account.dots() < cost and problem == "": _problem.text = "You need %s Dots to register." % Dots.format(cost)
	if not Net.is_client(): _problem.text = "Fellowships are founded online or in Singleplayer."
	_found.text = "Registering..." if _waiting else "Found the fellowship"


func _submit() -> void:
	if _found.disabled: return
	_waiting = true
	FellowshipClient.send("create", {name = _clean()})
	_check()


func _on_changed() -> void:
	if FellowshipClient.member() and _waiting:
		GameAudio.play("ui.purchase", Vector3.INF, {cooldown = 0.3})
		FellowshipCelebration.play(get_parent(), "[%s]" % FellowshipClient.name(), "Your fellowship is founded. Your cottage waits in Fellowship Valley.")
		close()


func _on_failed(op: String, text: String) -> void:
	if op != "create": return
	_waiting = false
	_problem.text = text
	_check()
	_problem.text = text


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
