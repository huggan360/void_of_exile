class_name DotsAmountDialog
extends UIModal
## Asks for an amount of Dots (a treasury deposit, a contribution): a number
## field, quick picks and the most allowed.

var _field := UIModal.field("Amount", false, 300)
var _max := 0
var _done: Callable


static func ask(host: Control, title: String, text: String, maximum: int, done: Callable) -> DotsAmountDialog:
	var d := DotsAmountDialog.new(title, 520)
	d._max = maxi(0, maximum)
	d._done = done
	d.z_index = 120
	var info := UIStyle.label(text, 17, UIStyle.TEXT_DIM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = 460
	d.body.add_child(info)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(DotsCounter.amount(d._max, 20))
	row.add_child(UIStyle.label("available", 16, UIStyle.TEXT_DIM))
	d.body.add_child(row)
	d.body.add_child(d._field)
	FellowshipUI.bind_typing(d._field)
	var picks := HBoxContainer.new()
	picks.add_theme_constant_override("separation", 8)
	for n: int in [100, 1000, 10000]:
		if n < d._max: picks.add_child(UIModal.button(Dots.format(n), func() -> void: d._field.text = str(n), 90))
	picks.add_child(UIModal.button("All", func() -> void: d._field.text = str(d._max), 90))
	d.body.add_child(picks)
	d._field.text_submitted.connect(func(_t: String) -> void: d._confirm())
	d.buttons([UIModal.button("Cancel", d.close), UIModal.button("Confirm", d._confirm)])
	_layer(host).add_child(d)
	d._field.grab_focus.call_deferred()
	return d


static func _layer(host: Control) -> Node:
	var top := host
	while top.get_parent() is Control: top = top.get_parent()
	return top.get_parent() if top.get_parent() else top


func _confirm() -> void:
	var n := clampi(int(_field.text.strip_edges().replace(",", "")), 0, _max)
	if n <= 0: return
	close()
	_done.call(n)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
