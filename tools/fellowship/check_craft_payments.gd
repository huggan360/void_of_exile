extends Node
## Checks the game-server relay as well as the treasury/top-up UI decision.
## Run headlessly with res://tools/fellowship/check_craft_payments.tscn.

var _failures := 0

class RecordingRelay:
	extends FellowshipServer
	var calls: Array = []
	var errors: Array[String] = []
	func _synced(_player: Dictionary) -> bool: return true
	func _fail(_player: Dictionary, _op: String, text: String) -> void: errors.append(text)
	func _call(_player: Dictionary, op: String, args: Dictionary, data: Variant = null) -> Dictionary:
		calls.append({op = op, args = args.duplicate(true), data = data})
		# Exercise the inventory rollback without a real account service.
		return {ok = false}


func _ready() -> void:
	await get_tree().process_frame
	var stats := PlayerStats.new()
	var player := {player_id = GameServer.add_player(stats), dots = 0}
	var recipe: Dictionary = FellowshipCatalog.recipes().potion_regen
	FellowshipServer.give_items(stats, recipe.inputs)
	var relay := RecordingRelay.new()
	for payment: Dictionary in [{pay = "treasury"}, {pay = "split", max_own = 40}]:
		relay.calls.clear()
		await relay._craft(player, {slot = "i1", recipe = "potion_regen"}.merged(payment))
		_check(relay.calls.size() == 1 and relay.errors.is_empty(), "Brewing with no personal Dots reaches the account service: " + str(payment.pay))
		if not relay.calls.is_empty():
			_check(relay.calls[0].args.pay == payment.pay and relay.calls[0].args.max_own == payment.get("max_own"), "Selected payer and approved top-up are forwarded")
		for id: String in recipe.inputs:
			_check(FellowshipServer.count_of(stats, id) == int(recipe.inputs[id]), "Refused payment restores " + id)
	GameServer.remove_player(int(player.player_id))
	relay.valley.free()
	relay.storage.free()
	relay.free()
	var host := Control.new()
	get_tree().root.add_child(host)
	var choices: Array = []
	Account.data = {account = {dots = 0}}
	FellowshipClient.view = {treasury = 1000}
	FellowshipUI.pay_for(host, 60, func(payment: Dictionary) -> void: choices.append(payment))
	_check(choices == [{pay = "treasury"}] and host.get_child_count() == 0, "Enough treasury pays directly without a banner")
	choices.clear()
	Account.data.account.dots = 1000
	FellowshipClient.view.treasury = 20
	FellowshipUI.pay_for(host, 60, func(payment: Dictionary) -> void: choices.append(payment))
	_check(choices.is_empty() and host.get_child_count() == 1, "A treasury shortfall waits for the top-up banner")
	for node: Node in host.find_children("*", "Button", true, false):
		if (node as Button).text == "Pay from my Dots": (node as Button).pressed.emit()
	_check(choices == [{pay = "split", max_own = 40}], "Confirmation approves only the remaining personal Dots")
	host.free()
	get_tree().quit(1 if _failures else 0)


func _check(ok: bool, message: String) -> void:
	print("[craft-payments] %s %s" % ["PASS" if ok else "FAIL", message])
	if not ok: _failures += 1
