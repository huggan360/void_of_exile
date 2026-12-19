class_name FellowshipRequest
extends Node
## Keep actions disabled until their own reply, even when a background sync
## or an inventory update arrives while the request is still on its way.

signal finished

var _op := ""
var _deadline := 0
var _buttons: Array[BaseButton] = []


func _ready() -> void:
	FellowshipClient.events.changed.connect(func() -> void:
		if busy() and FellowshipClient.last_op == _op: _finish())
	FellowshipClient.events.failed.connect(func(op: String, _text: String) -> void:
		if op == _op: _finish())
	FellowshipClient.events.fx.connect(func(ev: Array) -> void:
		if _op == "infuse" and not ev.is_empty() and str(ev[0]) == "infused": _finish())


func busy() -> bool:
	return _op != ""


func send(op: String, args := {}) -> bool:
	if busy() or not Net.is_client(): return false
	_op = op
	# Allow the account service's retries and character save to finish.
	_deadline = Time.get_ticks_msec() + 60000
	FellowshipClient.send(op, args)
	return true


func hold_buttons(root: Control) -> void:
	if not busy(): return
	for node: Node in root.find_children("*", "BaseButton", true, false):
		var button := node as BaseButton
		if not button.disabled:
			_buttons.append(button)
			button.disabled = true


func _process(_delta: float) -> void:
	if busy() and (not Net.is_client() or Time.get_ticks_msec() >= _deadline): _finish()


func _finish() -> void:
	if not busy(): return
	_op = ""
	for button: BaseButton in _buttons:
		if is_instance_valid(button): button.disabled = false
	_buttons.clear()
	finished.emit()
