class_name FundDialog
extends UIModal
## Contribute to a fellowship project: what it still needs, what you carry,
## how much of each to give, and Dots (yours or, with the right rank, the
## treasury's). Every member's share is remembered for the account XP the
## finished project pays out.

var key := ""
var _rows := {}  # item id -> SpinBox
var _dots := SpinBox.new()
var _treasury := CheckBox.new()
var _give: Button
var _stats: PlayerStats


static func open(host: Node, p_key: String, stats: PlayerStats) -> FundDialog:
	var d := FundDialog.new("CONTRIBUTE", 640)
	d.key = p_key
	d._stats = stats
	d.z_index = 125
	host.add_child(d)
	return d


func _ready() -> void:
	super._ready()
	var project := FellowshipServer.project_of(FellowshipClient.data(), key)
	if project.is_empty():
		close.call_deferred()
		return
	body.add_child(UIStyle.label(FellowshipUI.project_title(key, project), 22, UIStyle.TEXT))
	var bar := FellowshipUI.Bar.new(10.0)
	bar.set_value(FellowshipClient.paid_fraction(project), UIStyle.ACCENT)
	body.add_child(bar)
	var carried := FellowshipUI.carried(_stats)
	var needs: Dictionary = project.get("needs", {})
	var paid: Dictionary = project.get("paid", {})
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 8)
	body.add_child(grid)
	for h: String in ["", "Still needed", "You carry", "Give"]:
		grid.add_child(UIStyle.label(h, 15, UIStyle.TEXT_DIM))
	var left_dots := maxi(0, int(needs.get("dots", 0)) - int(paid.get("dots", 0)))
	for id: String in needs.get("items", {}):
		var left := maxi(0, int(needs.items[id]) - int(paid.get("items", {}).get(id, 0)))
		if left <= 0: continue
		var item := Items.make(id) if Items.exists(id) else null
		var name_row := HBoxContainer.new()
		name_row.add_theme_constant_override("separation", 8)
		var icon := TextureRect.new()
		icon.texture = FellowshipUI.icon_of(id)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.custom_minimum_size = Vector2(30, 30)
		name_row.add_child(icon)
		name_row.add_child(UIStyle.label(item.item_name if item else id, 18, UIStyle.TEXT))
		grid.add_child(name_row)
		grid.add_child(UIStyle.label(str(left), 18, UIStyle.TEXT))
		var have := int(carried.get(id, 0))
		grid.add_child(UIStyle.label(str(have), 18, UIStyle.TEXT if have > 0 else UIStyle.TEXT_DIM))
		var spin := SpinBox.new()
		spin.min_value = 0
		spin.max_value = mini(left, have)
		spin.value = mini(left, have)
		spin.editable = have > 0
		spin.custom_minimum_size.x = 110
		FellowshipUI.bind_typing(spin.get_line_edit())
		grid.add_child(spin)
		_rows[id] = spin
	if left_dots > 0:
		var dots_row := HBoxContainer.new()
		dots_row.add_theme_constant_override("separation", 8)
		dots_row.add_child(DotsCounter.amount(0, 18))
		(dots_row.get_child(0).get_node("Amount") as Label).text = "Dots"
		grid.add_child(dots_row)
		grid.add_child(UIStyle.label(Dots.format(left_dots), 18, UIStyle.TEXT))
		grid.add_child(UIStyle.label(Dots.format(Account.dots()), 18, UIStyle.TEXT))
		_dots.min_value = 0
		_dots.max_value = left_dots
		_dots.step = 1
		_dots.value = mini(left_dots, Account.dots())
		_dots.custom_minimum_size.x = 140
		FellowshipUI.bind_typing(_dots.get_line_edit())
		grid.add_child(_dots)
		if FellowshipClient.can("bank_withdraw"):
			_treasury.text = "Pay the Dots from the treasury (%s)" % Dots.format(int(FellowshipClient.view.get("treasury", 0)))
			_treasury.toggled.connect(func(on: bool) -> void:
				_dots.max_value = mini(left_dots, int(FellowshipClient.view.get("treasury", 0)) if on else maxi(left_dots, 0))
				_dots.value = mini(left_dots, int(FellowshipClient.view.get("treasury", 0)) if on else Account.dots()))
			body.add_child(_treasury)
	if _rows.is_empty() and left_dots <= 0:
		body.add_child(UIStyle.label("Everything is paid. The builders are on it.", 18, UIStyle.TEXT_DIM))
	var note := UIStyle.label("Everything given stays with the fellowship. You earn account XP for your share when the project is claimed.", 15, UIStyle.TEXT_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 580
	body.add_child(note)
	_give = UIModal.button("Contribute", _send, 200)
	UIStyle.button_styles(_give, "fellowship")
	buttons([UIModal.button("Cancel", close), _give])


func _send() -> void:
	var items := {}
	for id: String in _rows:
		var n := int((_rows[id] as SpinBox).value)
		if n > 0: items[id] = n
	var dots := int(_dots.value) if _dots.is_inside_tree() else 0
	if items.is_empty() and dots <= 0: return
	FellowshipClient.send("fund", {project = key, dots = dots, items = items, from_treasury = _treasury.button_pressed})
	GameAudio.play("ui.purchase", Vector3.INF, {cooldown = 0.3})
	close()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
